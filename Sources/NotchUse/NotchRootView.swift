import SwiftUI
import UniformTypeIdentifiers

/// The black shape that grows out of the notch.
struct NotchRootView: View {
    @EnvironmentObject var state: NotchState
    @EnvironmentObject var shelf: ShelfModel
    @EnvironmentObject var pomodoro: PomodoroModel

    private var collapsedEar: CGFloat { pomodoro.isRunning ? 64 : 0 }

    private var shapeSize: CGSize {
        if state.isExpanded { return state.expandedSize }
        return CGSize(width: state.notchSize.width + collapsedEar * 2, height: state.notchSize.height)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(
                    bottomLeadingRadius: state.isExpanded ? 26 : 10,
                    bottomTrailingRadius: state.isExpanded ? 26 : 10,
                    style: .continuous)
                    .fill(Color.black)
                    .overlay(
                        UnevenRoundedRectangle(bottomLeadingRadius: 26, bottomTrailingRadius: 26, style: .continuous)
                            .stroke(Color.white.opacity(state.dropTargeted ? 0.5 : 0), lineWidth: 2)
                    )

                if state.isExpanded {
                    ExpandedView()
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else if pomodoro.isRunning {
                    CollapsedTimerView(earWidth: collapsedEar)
                        .transition(.opacity)
                }
            }
            .frame(width: shapeSize.width, height: shapeSize.height)
            .shadow(color: .black.opacity(state.isExpanded ? 0.35 : 0), radius: 12, y: 4)
            // Drops are handled by DropContainerView (AppKit) so screenshots work too.

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
    }
}

/// While a focus timer runs, the closed notch shows the time on its right "ear".
struct CollapsedTimerView: View {
    @EnvironmentObject var state: NotchState
    @EnvironmentObject var pomodoro: PomodoroModel
    let earWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: pomodoro.phase == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(pomodoro.phase.tint)
                .frame(width: earWidth)
            Spacer(minLength: state.notchSize.width)
            Text(pomodoro.remainingText)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                .frame(width: earWidth)
        }
        .frame(height: state.notchSize.height)
    }
}

struct ExpandedView: View {
    @EnvironmentObject var state: NotchState

    var body: some View {
        VStack(spacing: 10) {
            // Header sits on the "ears" either side of the camera.
            HStack(spacing: 4) {
                ForEach(NotchTab.allCases, id: \.self) { tab in
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) { state.tab = tab }
                    } label: {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 30, height: 24)
                            .background(state.tab == tab ? Color.white.opacity(0.16) : .clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(tab.rawValue.capitalized)
                }
                Spacer(minLength: state.notchSize.width + 20)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(ctx.date, format: .dateTime.weekday(.abbreviated).hour().minute())
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.5))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Quit NotchUse")
            }
            .frame(height: state.notchSize.height)

            Group {
                switch state.tab {
                case .home: HomeView()
                case .shelf: ShelfView()
                case .focus: FocusView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 14)
    }
}

struct HomeView: View {
    var body: some View {
        HStack(spacing: 10) {
            MusicCard()
            SystemCard().frame(width: 150)
            CalendarCard().frame(width: 170)
        }
    }
}

/// Shared card background.
struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
