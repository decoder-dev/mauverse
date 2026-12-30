import Foundation

/// The API publishes campus wall-clock time, not the phone's time zone.
/// Both screens must agree on what day a class belongs to and when it starts.
enum ScheduleTimeline {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Moscow") ?? TimeZone(secondsFromGMT: 3 * 3_600)!
        return calendar
    }()

    static let russianDate = Date.FormatStyle(
        locale: Locale(identifier: "ru_RU"), calendar: calendar, timeZone: calendar.timeZone
    )

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        formatter.isLenient = false
        return formatter
    }

    private static let apiDate = formatter("yyyy-MM-dd")
    private static let dayFormats = [apiDate, formatter("dd.MM.yyyy"), formatter("yyyy-MM-dd'T'HH:mm:ss")]

    static func days(from now: Date) -> [Date] {
        let first = calendar.startOfDay(for: now)
        return (0..<14).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    static func key(for date: Date) -> String { apiDate.string(from: date) }

    static func day(_ item: ScheduleItem) -> Date? {
        guard let value = item.date else { return nil }
        for parser in dayFormats {
            if let date = parser.date(from: value) { return calendar.startOfDay(for: date) }
        }
        return nil
    }

    static func start(_ item: ScheduleItem) -> Date? {
        guard let day = day(item), let time = text(item.startTime) else { return nil }
        let parts = time.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, (1...2).contains(parts[0].count), parts[1].count == 2,
              let hour = Int(parts[0]), (0..<24).contains(hour),
              let minute = Int(parts[1]), (0..<60).contains(minute) else { return nil }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    static func nextLesson(in items: [ScheduleItem], now: Date) -> ScheduleItem? {
        let cutoff = now.addingTimeInterval(-15 * 60) // Preserve the existing grace period.
        return items.compactMap { item -> (ScheduleItem, Date)? in
            guard let start = start(item), start >= cutoff else { return nil }
            return (item, start)
        }.min { $0.1 < $1.1 }?.0
    }

    static func text(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    static func lessons(in items: [ScheduleItem], on date: Date, teacher: String?, room: String?) -> [ScheduleItem] {
        let targetDay = calendar.startOfDay(for: date)
        return items.filter { item in
            day(item) == targetDay && (teacher == nil || text(item.teacher) == teacher)
                && (room == nil || text(item.room) == room)
        }.sorted { ($0.startTime ?? "") < ($1.startTime ?? "") }
    }
}

/// Avoid reloading for an unrelated profile edit (e.g. the student's credit-book number).
enum ScheduleSource: Equatable {
    case uid(String), name(String), missing

    init(user: UserDTO?) {
        if let uid = ScheduleTimeline.text(user?.scheduleGroupUID) { self = .uid(uid) }
        else if let name = ScheduleTimeline.text(user?.groupName) { self = .name(name) }
        else { self = .missing }
    }

    var unavailableMessage: String {
        self == .missing ? "Выберите учебную группу в профиле" : "Группа не найдена. Проверьте учебные данные в профиле"
    }

    func resolve(using find: (String) async throws -> ScheduleGroup?) async throws -> (uid: String, group: ScheduleGroup?)? {
        switch self {
        case .uid(let uid): return (uid, nil)
        case .name(let name):
            guard let group = try await find(name), let uid = ScheduleTimeline.text(group.uid) else { return nil }
            return (uid, group)
        case .missing: return nil
        }
    }
}
