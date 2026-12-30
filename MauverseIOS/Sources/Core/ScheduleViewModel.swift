import Foundation
import Observation

@MainActor
@Observable
final class ScheduleViewModel {
    var items: [ScheduleItem] = []
    var selectedDate: Date
    var selectedTeacher: String?
    var selectedRoom: String?
    var isLoading = false
    private(set) var error: String?
    private(set) var needsGroupSelection = false
    @ObservationIgnored private var activeRequest = UUID()

    private(set) var dates: [Date]
    @ObservationIgnored private var loadedSource: ScheduleSource?
    @ObservationIgnored private var requestedSource: ScheduleSource?

    private let now: () -> Date
    private let findGroup: (String) async throws -> ScheduleGroup?
    private let fetchSchedule: (String, String, String) async throws -> [ScheduleItem]

    init(now: @escaping () -> Date = Date.init,
         findGroup: @escaping (String) async throws -> ScheduleGroup?,
         fetchSchedule: @escaping (String, String, String) async throws -> [ScheduleItem]) {
        self.now = now
        self.findGroup = findGroup
        self.fetchSchedule = fetchSchedule
        let date = now()
        selectedDate = ScheduleTimeline.calendar.startOfDay(for: date)
        dates = ScheduleTimeline.days(from: date)
    }

    var availableTeachers: [String] {
        Array(Set(items.compactMap { ScheduleTimeline.text($0.teacher) })).sorted()
    }

    var availableRooms: [String] {
        Array(Set(items.compactMap { ScheduleTimeline.text($0.room) })).sorted()
    }

    func selectTeacher(_ teacher: String?) {
        selectedTeacher = teacher
        if teacher != nil { selectedRoom = nil }
    }

    func selectRoom(_ room: String?) {
        selectedRoom = room
        if room != nil { selectedTeacher = nil }
    }

    func load(user: UserDTO?, force: Bool) async -> ScheduleGroup? {
        let source = ScheduleSource(user: user)
        let days = ScheduleTimeline.days(from: now())
        if !force, loadedSource == source, dates == days { return nil }

        let request = UUID()
        activeRequest = request
        // Never keep another group's classes, filters, or empty state under the new title.
        if requestedSource != source || dates != days {
            items = []
            selectedTeacher = nil
            selectedRoom = nil
        }
        loadedSource = nil
        requestedSource = source
        dates = days
        if !dates.contains(selectedDate), let today = days.first { selectedDate = today }
        isLoading = true
        error = nil
        needsGroupSelection = false
        defer {
            if activeRequest == request { isLoading = false }
        }
        do {
            guard source != .missing else {
                needsGroupSelection = user != nil
                error = user == nil ? "Необходимо войти в аккаунт" : source.unavailableMessage
                return nil
            }
            guard let resolved = try await source.resolve(using: findGroup) else {
                guard !Task.isCancelled, activeRequest == request else { return nil }
                needsGroupSelection = true
                error = source.unavailableMessage
                return nil
            }
            guard !Task.isCancelled, activeRequest == request,
                  let first = days.first, let last = days.last else { return nil }
            let loaded = try await fetchSchedule(resolved.uid, ScheduleTimeline.key(for: first), ScheduleTimeline.key(for: last))
            guard !Task.isCancelled, activeRequest == request else { return nil }
            items = loaded
            loadedSource = .uid(resolved.uid)
            requestedSource = .uid(resolved.uid)
            if let selectedTeacher, !availableTeachers.contains(selectedTeacher) { self.selectedTeacher = nil }
            if let selectedRoom, !availableRooms.contains(selectedRoom) { self.selectedRoom = nil }
            return resolved.group
        } catch {
            guard !Task.isCancelled, activeRequest == request else { return nil }
            self.error = error.localizedDescription
            return nil
        }
    }

    func items(for date: Date) -> [ScheduleItem] {
        ScheduleTimeline.lessons(in: items, on: date, teacher: selectedTeacher, room: selectedRoom)
    }
}
