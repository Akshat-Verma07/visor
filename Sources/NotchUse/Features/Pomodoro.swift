import AppKit
import SwiftUI

/// Pomodoro / focus timer: focus → short break, every 4th break is a long break.
final class PomodoroModel: ObservableObject {
    enum Phase: String {
        case focus = "Focus"
        case shortBreak = "Short break"
        case longBreak = "Long break"

        var tint: Color {
            switch self {
            case .focus: return .orange
            case .shortBreak: return .green
            case .longBreak: return .teal
            }
        }
    }

    @Published private(set) var phase: Phase = .focus
    @Published private(set) var remaining: TimeInterval = 25 * 60
    @Published private(set) var isRunning = false
    @Published private(set) var completedFocus = 0

    @Published var focusMinutes: Int = UserDefaults.standard.object(forKey: "focusMinutes") as? Int ?? 25 {
        didSet {
            UserDefaults.standard.set(focusMinutes, forKey: "focusMinutes")
            if !isRunning && phase == .focus { remaining = duration(.focus) }
        }
    }

    var onPhaseEnd: ((Phase) -> Void)?

    private var endDate: Date?
    private var timer: Timer?

    init() { remaining = duration(.focus) }

    func duration(_ phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: return TimeInterval(focusMinutes * 60)
        case .shortBreak: return 5 * 60
        case .longBreak: return 15 * 60
        }
    }

    var total: TimeInterval { duration(phase) }
    var progress: Double { total > 0 ? 1 - remaining / total : 0 }

    var remainingText: String {
        let s = Int(remaining.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    func toggle() { isRunning ? pause() : start() }

    func start() {
        endDate = Date().addingTimeInterval(remaining)
        isRunning = true
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func pause() {
        timer?.invalidate()
        isRunning = false
    }

    func reset() {
        pause()
        remaining = duration(phase)
    }

    func skip() { advance(playSound: false) }

    /// Used by the debug hook to test the end-of-phase flow quickly.
    func debugSetRemaining(_ seconds: TimeInterval) {
        pause()
        remaining = seconds
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining == 0 { advance(playSound: true) }
    }

    private func advance(playSound: Bool) {
        pause()
        let finished = phase
        if phase == .focus {
            completedFocus += 1
            phase = completedFocus % 4 == 0 ? .longBreak : .shortBreak
        } else {
            phase = .focus
        }
        remaining = duration(phase)
        if playSound {
            NSSound(named: "Glass")?.play()
            onPhaseEnd?(finished)
        }
    }
}

struct FocusView: View {
    @EnvironmentObject var pomodoro: PomodoroModel

    var body: some View {
        Card {
            HStack(spacing: 24) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                    Circle()
                        .trim(from: 0, to: pomodoro.progress)
                        .stroke(pomodoro.phase.tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.25), value: pomodoro.progress)
                    VStack(spacing: 0) {
                        Text(pomodoro.remainingText)
                            .font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                        Text(pomodoro.phase.rawValue)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(pomodoro.phase.tint)
                    }
                }
                .frame(width: 120, height: 120)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        Button { pomodoro.toggle() } label: {
                            Label(pomodoro.isRunning ? "Pause" : "Start",
                                  systemImage: pomodoro.isRunning ? "pause.fill" : "play.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 14).padding(.vertical, 7)
                                .background(pomodoro.phase.tint.opacity(0.85), in: Capsule())
                        }
                        .buttonStyle(.plain)

                        iconButton("arrow.counterclockwise", help: "Reset") { pomodoro.reset() }
                        iconButton("forward.end.fill", help: "Skip") { pomodoro.skip() }
                    }

                    HStack(spacing: 8) {
                        Text("Focus length")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                        iconButton("minus", help: "Shorter") { pomodoro.focusMinutes = max(5, pomodoro.focusMinutes - 5) }
                        Text("\(pomodoro.focusMinutes) min")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .frame(width: 50)
                        iconButton("plus", help: "Longer") { pomodoro.focusMinutes = min(90, pomodoro.focusMinutes + 5) }
                    }
                    .disabled(pomodoro.isRunning)
                    .opacity(pomodoro.isRunning ? 0.4 : 1)

                    HStack(spacing: 5) {
                        Text("Sessions")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                        ForEach(0..<4, id: \.self) { i in
                            Circle()
                                .fill(i < pomodoro.completedFocus % 4 ? Color.orange : Color.white.opacity(0.15))
                                .frame(width: 8, height: 8)
                        }
                        Text("· \(pomodoro.completedFocus) today")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func iconButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 26, height: 26)
                .background(Color.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
