import AppKit
import EventKit
import SwiftUI

/// One row in the agenda, copied out of EventKit so the view stays simple.
struct AgendaItem: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let color: Color
}

/// Upcoming events (today and tomorrow) from every calendar in the Calendar app.
final class CalendarModel: ObservableObject {
    @Published private(set) var upcoming: [AgendaItem] = []
    @Published private(set) var status: String?

    private let store = EKEventStore()
    private var granted = false
    private var sampleMode = false

    func start() {
        status = "Waiting for access…"
        store.requestFullAccessToEvents { [weak self] granted, error in
            NSLog("NotchUse: calendar access granted=\(granted) error=\(String(describing: error))")
            DispatchQueue.main.async {
                guard let self else { return }
                self.granted = granted
                if granted { self.reload() } else { self.status = "No calendar access" }
            }
        }
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) {
            [weak self] _ in self?.reload()
        }
    }

    func reload() {
        guard granted, !sampleMode else { return }
        let now = Date()
        let cal = Calendar.current
        let start = cal.date(byAdding: .hour, value: -12, to: now)!
        let end = cal.date(byAdding: .day, value: 2, to: cal.startOfDay(for: now))!
        upcoming = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(6)
            .map {
                AgendaItem(id: $0.eventIdentifier ?? UUID().uuidString,
                           title: $0.title ?? "Untitled",
                           start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay,
                           color: Color(cgColor: $0.calendar.cgColor))
            }
        status = nil
    }

    /// Debug only: fake events so the layout can be checked without touching real calendars.
    func debugSample() {
        sampleMode = true
        let cal = Calendar.current
        let now = Date()
        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0,
                     of: cal.date(byAdding: .day, value: dayOffset, to: now)!)!
        }
        upcoming = [
            AgendaItem(id: "1", title: "OS lab viva", start: now.addingTimeInterval(-600),
                       end: now.addingTimeInterval(1800), isAllDay: false, color: .orange),
            AgendaItem(id: "2", title: "DSA study group", start: at(1, 10), end: at(1, 11, 30),
                       isAllDay: false, color: .blue),
            AgendaItem(id: "3", title: "Project review", start: at(1, 15), end: at(1, 16),
                       isAllDay: false, color: .purple),
            AgendaItem(id: "4", title: "Gym", start: at(1, 18), end: at(1, 19),
                       isAllDay: false, color: .green),
        ]
        status = nil
    }

    func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
    }
}

/// Compact agenda: "THU 10" header, then up to 3 events. Click to open Calendar.
struct CalendarCard: View {
    @EnvironmentObject var calendar: CalendarModel
    private let maxRows = 3

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Text(Date(), format: .dateTime.weekday(.abbreviated))
                        .textCase(.uppercase)
                        .foregroundStyle(.red)
                    Text(Date(), format: .dateTime.day())
                    Spacer(minLength: 0)
                    if calendar.upcoming.count > maxRows {
                        Text("+\(calendar.upcoming.count - maxRows)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .font(.system(size: 12, weight: .bold))

                if let status = calendar.status {
                    Text(status)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                } else if calendar.upcoming.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 16))
                        Text("No events today or tomorrow")
                            .font(.system(size: 11))
                    }
                    .foregroundStyle(.white.opacity(0.5))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(calendar.upcoming.prefix(maxRows)) { AgendaRow(item: $0) }
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
        }
        .contentShape(Rectangle())
        .onTapGesture { calendar.openCalendarApp() }
        .help("Open Calendar")
    }
}

/// ▍ OS lab viva
///   Now · until 23:29
struct AgendaRow: View {
    let item: AgendaItem

    var body: some View {
        HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(item.color)
                .frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(timeText)
                    .font(.system(size: 10))
                    .foregroundStyle(isNow ? Color.red.opacity(0.9) : .white.opacity(0.5))
                    .lineLimit(1)
            }
        }
    }

    private var isNow: Bool { !item.isAllDay && item.start <= Date() && item.end > Date() }

    private var timeText: String {
        let time = item.start.formatted(date: .omitted, time: .shortened)
        let cal = Calendar.current
        if isNow { return "Now · until \(item.end.formatted(date: .omitted, time: .shortened))" }
        let day = cal.isDateInToday(item.start) ? nil
            : cal.isDateInTomorrow(item.start) ? "Tomorrow"
            : item.start.formatted(.dateTime.weekday(.abbreviated))
        if item.isAllDay { return [day, "All day"].compactMap { $0 }.joined(separator: " · ") }
        return [day, time].compactMap { $0 }.joined(separator: " ")
    }
}
