import Foundation
import Observation

@MainActor
@Observable
final class ScheduleViewModel {
    var items: [ScheduleItem] = []
    var selectedDate: Date
    var selectedTeacher: String?
    var selectedRoom: String?
    private(set) var availableSubgroups: [SubGroupItem] = []
    private(set) var selectedSubgroup: String?
    private(set) var subgroupWarning: String?
    private var subgroupItems: [String: [ScheduleItem]] = [:]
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
    private let fetchSubgroups: ((String, String, UserDTO?) async throws -> [SubGroupItem])?
    private let fetchSubgroupSchedule: ((String, String, String, String, UserDTO?) async throws -> [ScheduleItem])?

    init(now: @escaping () -> Date = Date.init,
         findGroup: @escaping (String) async throws -> ScheduleGroup?,
         fetchSchedule: @escaping (String, String, String) async throws -> [ScheduleItem],
         fetchSubgroups: ((String, String, UserDTO?) async throws -> [SubGroupItem])? = nil,
         fetchSubgroupSchedule: ((String, String, String, String, UserDTO?) async throws -> [ScheduleItem])? = nil) {
        self.now = now
        self.findGroup = findGroup
        self.fetchSchedule = fetchSchedule
        self.fetchSubgroups = fetchSubgroups
        self.fetchSubgroupSchedule = fetchSubgroupSchedule
        let date = now()
        selectedDate = ScheduleTimeline.calendar.startOfDay(for: date)
        dates = ScheduleTimeline.days(from: date)
    }

    private var scopedItems: [ScheduleItem] {
        if let selectedSubgroup, let lessons = subgroupItems[selectedSubgroup] { return lessons }
        return items
    }

    var availableTeachers: [String] {
        Array(Set(scopedItems.compactMap { ScheduleTimeline.text($0.teacher) })).sorted()
    }

    var availableRooms: [String] {
        Array(Set(scopedItems.compactMap { ScheduleTimeline.text($0.room) })).sorted()
    }

    func selectTeacher(_ teacher: String?) {
        selectedTeacher = teacher
        if teacher != nil { selectedRoom = nil }
    }

    func selectRoom(_ room: String?) {
        selectedRoom = room
        if room != nil { selectedTeacher = nil }
    }

    func selectSubgroup(_ uid: String?) {
        guard uid == nil || availableSubgroups.contains(where: { $0.groupId == uid }) else { return }
        selectedSubgroup = uid
        validateFilters()
    }

    private func validateFilters() {
        if let selectedTeacher, !availableTeachers.contains(selectedTeacher) { self.selectedTeacher = nil }
        if let selectedRoom, !availableRooms.contains(selectedRoom) { self.selectedRoom = nil }
    }

    private func unique(_ rows: [ScheduleItem]) -> [ScheduleItem] {
        // A shared row is returned with every subgroup. Preserve different rows even
        // at the same time and with the same discipline (e.g. distinct teacher/room).
        var seen = Set<ScheduleItem>()
        return rows.filter { seen.insert($0).inserted }
    }

    func load(user: UserDTO?, force: Bool) async -> ScheduleGroup? {
        let source = ScheduleSource(user: user)
        let days = ScheduleTimeline.days(from: now())
        if !force, loadedSource == source, dates == days { return nil }

        let request = UUID()
        activeRequest = request
        // Never keep another group's classes, filters, or empty state under the new title.
        let sourceChanged = requestedSource != source
        if sourceChanged || dates != days {
            items = []
            subgroupItems = [:]
            availableSubgroups = []
            selectedTeacher = nil
            selectedRoom = nil
        }
        if sourceChanged { selectedSubgroup = ScheduleTimeline.text(user?.subGroupId) }
        loadedSource = nil
        requestedSource = source
        dates = days
        if !dates.contains(selectedDate), let today = days.first { selectedDate = today }
        isLoading = true
        error = nil
        needsGroupSelection = false
        subgroupWarning = nil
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
            let start = ScheduleTimeline.key(for: first)
            let end = ScheduleTimeline.key(for: last)
            var catalog: [SubGroupItem] = []
            var schedules: [String: [ScheduleItem]] = [:]
            var loaded: [ScheduleItem] = []
            var warning: String?

            if let fetchSubgroups, let fetchSubgroupSchedule {
                do {
                    guard let groupName = ScheduleTimeline.text(resolved.group?.group ?? user?.groupName) else {
                        throw SubgroupsUnavailable()
                    }
                    catalog = try await fetchSubgroups(groupName, resolved.uid, user)
                    guard !Task.isCancelled, activeRequest == request else { return nil }
                    for subgroup in catalog {
                        let rows = try await fetchSubgroupSchedule(resolved.uid, subgroup.groupId, start, end, user)
                        guard !Task.isCancelled, activeRequest == request else { return nil }
                        schedules[subgroup.groupId] = unique(rows)
                        loaded.append(contentsOf: rows)
                    }
                } catch {
                    guard !Task.isCancelled, activeRequest == request else { return nil }
                    // Do not display a partial union as the complete group. Keep the
                    // existing main-group schedule usable and make the limitation clear.
                    catalog = []
                    schedules = [:]
                    loaded = []
                    warning = "Не удалось загрузить подгруппы. Пока показаны только занятия основной группы."
                }
            }
            if catalog.isEmpty {
                loaded = try await fetchSchedule(resolved.uid, start, end)
            }
            guard !Task.isCancelled, activeRequest == request else { return nil }
            items = unique(loaded)
            subgroupItems = schedules
            availableSubgroups = catalog
            if let selectedSubgroup,
               let matched = catalog.first(where: { $0.groupId.caseInsensitiveCompare(selectedSubgroup) == .orderedSame }) {
                self.selectedSubgroup = matched.groupId
            } else if warning == nil {
                selectedSubgroup = nil
            }
            subgroupWarning = warning
            if warning == nil { loadedSource = .uid(resolved.uid) }
            requestedSource = .uid(resolved.uid)
            validateFilters()
            return resolved.group
        } catch {
            guard !Task.isCancelled, activeRequest == request else { return nil }
            self.error = error.localizedDescription
            return nil
        }
    }

    func items(for date: Date) -> [ScheduleItem] {
        ScheduleTimeline.lessons(in: scopedItems, on: date, teacher: selectedTeacher, room: selectedRoom)
    }
}

private struct SubgroupsUnavailable: Error {}
