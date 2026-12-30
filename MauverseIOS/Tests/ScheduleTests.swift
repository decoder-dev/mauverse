import Foundation
import XCTest
@testable import MAUverseSchedule

final class ScheduleTests: XCTestCase {
    // At 22:30 UTC it is already the following calendar day at MAU.
    private let now = ISO8601DateFormatter().date(from: "2026-03-07T22:30:00Z")!

    func testCampusRangeIsFourteenInclusiveDays() {
        let days = ScheduleTimeline.days(from: now)
        XCTAssertEqual(days.count, 14)
        XCTAssertEqual(days.map(ScheduleTimeline.key).first, "2026-03-08")
        XCTAssertEqual(days.map(ScheduleTimeline.key).last, "2026-03-21")
    }

    func testAllAcceptedDateFormsAndMissingStartTimes() {
        for date in ["08.03.2026", "2026-03-08", "2026-03-08T00:00:00"] {
            let item = ScheduleItem(id: 1, startTime: "8:15", date: date)
            XCTAssertEqual(ScheduleTimeline.start(item), ISO8601DateFormatter().date(from: "2026-03-08T05:15:00Z"))
        }
        let invalid = [
            ScheduleItem(startTime: "08:00", date: "bad"),
            ScheduleItem(startTime: "24:00", date: "2026-03-08"),
            ScheduleItem(startTime: "09:61", date: "2026-03-08"),
            ScheduleItem(startTime: nil, date: "2026-03-08"),
            ScheduleItem(startTime: "09:30", date: "2026-02-31")
        ]
        XCTAssertNil(ScheduleTimeline.nextLesson(in: invalid, now: now))
    }

    func testNextLessonUsesTimeOrderAndExistingGracePeriod() {
        let past = ScheduleItem(id: 1, startTime: "01:14", date: "2026-03-08")
        let withinGrace = ScheduleItem(id: 2, startTime: "01:15", date: "08.03.2026")
        let later = ScheduleItem(id: 3, startTime: "02:30", date: "2026-03-08T00:00:00")
        XCTAssertEqual(ScheduleTimeline.nextLesson(in: [later, past, withinGrace], now: now)?.id, 2)
        XCTAssertEqual(ScheduleTimeline.nextLesson(in: [later, past], now: now)?.id, 3)
    }

    func testProfileRefreshFillsMissingDataButCannotUndoAGroupEdit() {
        let snapshot = UserDTO(username: "student", token: "fixture")
        let remote = UserDTO(fullName: "Имя", creditBook: "default", groupId: "2", groupName: "A")
        var blank = snapshot
        XCTAssertTrue(blank.applyProfile(remote, requestedFor: snapshot))
        XCTAssertEqual(blank.groupName, "A")
        XCTAssertEqual(blank.creditBook, "default")
        var edited = snapshot
        edited.groupName = "B"; edited.groupId = "8"; edited.scheduleGroupUID = "uid-b"
        edited.creditBook = "local"
        XCTAssertTrue(edited.applyProfile(remote, requestedFor: snapshot))
        XCTAssertEqual(edited.fullName, "Имя")
        XCTAssertEqual(edited.groupName, "B")
        XCTAssertEqual(edited.scheduleGroupUID, "uid-b")
        XCTAssertEqual(edited.creditBook, "local")
        edited.groupName = ""; edited.groupId = nil; edited.scheduleGroupUID = nil
        XCTAssertTrue(edited.applyProfile(remote, requestedFor: edited))
        XCTAssertEqual(edited.groupName, "")
    }

    func testLateProfileAndExpiryBelongToTheirOriginalSignIn() {
        let previous = UserDTO(username: "student", token: "old-fixture")
        var current = UserDTO(username: "student", token: "new-fixture")
        XCTAssertNotEqual(previous.requestSession, current.requestSession)
        XCTAssertFalse(current.applyProfile(UserDTO(fullName: "Old"), requestedFor: previous))
        XCTAssertNil(current.fullName)
        XCTAssertEqual(UserDTO(username: "student", token: "", privateToken: "new-fixture").requestSession,
                       current.requestSession)
        XCTAssertNil(UserDTO(username: "student").requestSession)
    }

    @MainActor
    func testFiltersUseSameTrimmedValuesAsChips() async {
        let first = ScheduleItem(id: 1, teacher: " Петров\n", room: " 220 ", startTime: "09:00", date: "08.03.2026")
        let second = ScheduleItem(id: 2, teacher: "Петров", room: "100", startTime: "08:00", date: "2026-03-08T00:00:00")
        let later = ScheduleItem(id: 3, teacher: "Петров", room: "220", date: "2026-03-09")
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in [first, second, later] })
        _ = await model.load(user: UserDTO(scheduleGroupUID: "A"), force: false)
        XCTAssertEqual(model.availableTeachers, ["Петров"])
        model.selectTeacher("Петров")
        XCTAssertEqual(model.items(for: model.selectedDate).compactMap(\.id), [2, 1])
        model.selectRoom("220")
        XCTAssertNil(model.selectedTeacher)
        XCTAssertEqual(model.items(for: model.selectedDate).compactMap(\.id), [1])
    }

    @MainActor
    func testPersistingResolvedUIDDoesNotTriggerDuplicateRequest() async {
        var requests: [String] = []
        let group = ScheduleGroup(groupId: 7, group: "Ф-1", speciality: nil, uid: "A")
        let model = ScheduleViewModel(now: { self.now }, findGroup: { name in
            XCTAssertEqual(name, "Ф-1"); return group
        }, fetchSchedule: { uid, _, _ in requests.append(uid); return [] })
        let resolved = await model.load(user: UserDTO(groupName: " Ф-1 "), force: false)
        XCTAssertEqual(resolved, group)
        _ = await model.load(user: UserDTO(scheduleGroupUID: "A", groupName: "Ф-1"), force: false)
        XCTAssertEqual(requests, ["A"]) // including a successful empty timetable
        _ = await model.load(user: UserDTO(scheduleGroupUID: "A"), force: true)
        XCTAssertEqual(requests, ["A", "A"])
    }

    @MainActor
    func testLateOldGroupCannotReplaceNewGroupOrItsFilters() async {
        let gate = ScheduleGate()
        let old = ScheduleItem(id: 1, teacher: "A")
        let new = ScheduleItem(id: 2, teacher: "B")
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { uid, _, _ in
            if uid == "A" { await gate.wait(); return [old] }
            return [new]
        })
        let first = Task { await model.load(user: UserDTO(scheduleGroupUID: "A"), force: false) }
        await gate.waitUntilStarted()
        _ = await model.load(user: UserDTO(scheduleGroupUID: "B"), force: false)
        model.selectTeacher("B")
        gate.resume()
        _ = await first.value
        XCTAssertEqual(model.items, [new])
        XCTAssertEqual(model.selectedTeacher, "B")
        XCTAssertFalse(model.isLoading)
    }

    @MainActor
    func testMissingGroupClearsPreviousResultsAndFilters() async {
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in [ScheduleItem(id: 1, room: "220")] })
        _ = await model.load(user: UserDTO(scheduleGroupUID: "A"), force: false)
        model.selectRoom("220")
        _ = await model.load(user: UserDTO(groupName: "Не существует"), force: false)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertNil(model.selectedRoom)
        XCTAssertFalse(model.isLoading)
        XCTAssertTrue(model.needsGroupSelection)
        XCTAssertNotNil(model.error)
    }

    @MainActor
    func testCancelledLoadDoesNotPublishAnOldResultOrAnError() async {
        let gate = ScheduleGate()
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in
            await gate.wait()
            return [ScheduleItem(id: 1)]
        })
        let task = Task { await model.load(user: UserDTO(scheduleGroupUID: "A"), force: false) }
        await gate.waitUntilStarted()
        task.cancel()
        gate.resume()
        _ = await task.value
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertNil(model.error)
        XCTAssertFalse(model.isLoading)
    }

    @MainActor
    func testReturningAfterMidnightAdvancesTheRange() async {
        var date = now
        var starts: [String] = []
        let model = ScheduleViewModel(now: { date }, findGroup: { _ in nil }, fetchSchedule: { _, first, _ in starts.append(first); return [] })
        let user = UserDTO(scheduleGroupUID: "A")
        _ = await model.load(user: user, force: false)
        date = date.addingTimeInterval(86_400)
        _ = await model.load(user: user, force: false)
        XCTAssertEqual(starts, ["2026-03-08", "2026-03-09"])
        XCTAssertEqual(ScheduleTimeline.key(for: model.selectedDate), "2026-03-09")
    }

    func testGatewaySubgroupUIDsAndScheduleRowsDecode() throws {
        let data = Data(#"{"groupid":"uid-main","subgroups":[{"groupid":"uid-sub","name":"ИС-21-1"},{"groupid":"uid-sub","name":"ИС-21-1"}]}"#.utf8)
        let catalog = try JSONDecoder().decode(SubGroupDTO.self, from: data)
        XCTAssertEqual(catalog.validatedSubgroups(mainUID: "uid-main"), [SubGroupItem(groupId: "uid-sub", name: "ИС-21-1")])
        XCTAssertNil(catalog.validatedSubgroups(mainUID: "wrong-group"))
        let missing = try JSONDecoder().decode(SubGroupDTO.self, from: Data(#"{"subgroups":[]}"#.utf8))
        XCTAssertNil(missing.validatedSubgroups(mainUID: "uid-main"))
        let leaf = try JSONDecoder().decode(SubGroupDTO.self, from: Data(#"{"groupid":"uid-main","subgroups":[]}"#.utf8))
        XCTAssertEqual(leaf.validatedSubgroups(mainUID: "uid-main"), [])

        let schedule = Data(#"{"schedules":[{"name":"Физика","teacher":"Иванов","room":"100","pairtype":"лаб.","starttime":"09:00","endtime":"10:35","date":"2026-03-08","externalid":123},{"externalid":"124"}]}"#.utf8)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase // match APIClient's decoder
        let rows = try XCTUnwrap(decoder.decode(GatewayScheduleResponse.self, from: schedule).schedules)
        XCTAssertEqual(rows.map(\.item.externalId), ["123", "124"])
        XCTAssertEqual(rows[0].item.startTime, "09:00")
        XCTAssertEqual(rows[0].item.pairType, "лаб.")
    }

    @MainActor
    func testWholeGroupIsUnionAndSubgroupsRetainSharedLessons() async {
        let common = ScheduleItem(id: 1, name: "Лекция", teacher: "Иванов", room: "100", startTime: "09:00", date: "2026-03-08")
        let first = ScheduleItem(id: 2, name: "Лабораторная", teacher: "Петров", room: "200", startTime: "10:45", date: "2026-03-08")
        // Same slot and discipline, different teachers and rooms: never collapse these.
        let second = ScheduleItem(id: 3, name: "Лабораторная", teacher: "Сидоров", room: "300", startTime: "10:45", date: "2026-03-08")
        var calls: [String] = []
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in
            XCTFail("A catalog with subgroups must use the complete gateway schedules")
            return []
        }, fetchSubgroups: { name, uid, user in
            XCTAssertEqual(name, "ИС-21"); XCTAssertEqual(uid, "main"); XCTAssertEqual(user?.username, "student")
            return [SubGroupItem(groupId: "sub1", name: "ИС-21-1"), SubGroupItem(groupId: "sub2", name: "ИС-21-2")]
        }, fetchSubgroupSchedule: { main, sub, start, end, _ in
            XCTAssertEqual(main, "main"); XCTAssertEqual(start, "2026-03-08"); XCTAssertEqual(end, "2026-03-21")
            calls.append(sub)
            return sub == "sub1" ? [common, common, first] : [common, second]
        })
        let user = UserDTO(username: "student", scheduleGroupUID: "main", groupName: "ИС-21")
        _ = await model.load(user: user, force: false)
        XCTAssertEqual(calls, ["sub1", "sub2"])
        XCTAssertNil(model.selectedSubgroup)
        XCTAssertNil(model.subgroupWarning)
        XCTAssertEqual(model.items(for: model.selectedDate), [common, first, second])
        XCTAssertEqual(model.availableRooms, ["100", "200", "300"])
        model.selectRoom("300")
        model.selectSubgroup("sub1")
        XCTAssertNil(model.selectedRoom)
        XCTAssertEqual(model.items(for: model.selectedDate), [common, first])
        XCTAssertEqual(model.availableTeachers, ["Иванов", "Петров"])
        model.selectTeacher("Петров")
        model.selectSubgroup(nil)
        XCTAssertEqual(model.items(for: model.selectedDate), [first])
        model.selectTeacher(nil)
        XCTAssertEqual(model.items(for: model.selectedDate), [common, first, second])
        model.selectSubgroup("missing")
        XCTAssertNil(model.selectedSubgroup)
        XCTAssertEqual(calls, ["sub1", "sub2"], "Scope toggles must not cause network requests")
    }

    @MainActor
    func testProfileSubgroupIsInitialSelectionButRefreshKeepsExplicitWholeGroup() async {
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in [] }, fetchSubgroups: { _, _, _ in
            [SubGroupItem(groupId: "s1", name: "1"), SubGroupItem(groupId: "s2", name: "2")]
        }, fetchSubgroupSchedule: { _, sub, _, _, _ in [ScheduleItem(id: sub == "s1" ? 1 : 2, date: "2026-03-08")] })
        let user = UserDTO(subGroupId: "S2", scheduleGroupUID: "main", groupName: "ИС-21")
        _ = await model.load(user: user, force: false)
        XCTAssertEqual(model.selectedSubgroup, "s2")
        XCTAssertEqual(model.items(for: model.selectedDate).compactMap(\.id), [2])
        model.selectSubgroup(nil)
        _ = await model.load(user: user, force: true)
        XCTAssertNil(model.selectedSubgroup)
        XCTAssertEqual(model.items(for: model.selectedDate).compactMap(\.id), [1, 2])
    }

    @MainActor
    func testPartialSubgroupFailureDoesNotMasqueradeAsWholeGroup() async {
        let parent = ScheduleItem(id: 1, date: "2026-03-08")
        var fail = true
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in [parent] }, fetchSubgroups: { _, _, _ in
            [SubGroupItem(groupId: "s1", name: "1"), SubGroupItem(groupId: "s2", name: "2")]
        }, fetchSubgroupSchedule: { _, sub, _, _, _ in
            if sub == "s2", fail { throw ExpectedFailure() }
            return [parent, ScheduleItem(id: sub == "s1" ? 2 : 3, date: "2026-03-08")]
        })
        let user = UserDTO(scheduleGroupUID: "main", groupName: "ИС-21")
        _ = await model.load(user: user, force: false)
        XCTAssertEqual(model.items, [parent])
        XCTAssertTrue(model.availableSubgroups.isEmpty)
        XCTAssertNotNil(model.subgroupWarning)
        XCTAssertNil(model.error)
        fail = false
        _ = await model.load(user: user, force: true)
        XCTAssertNil(model.subgroupWarning)
        XCTAssertEqual(model.items.compactMap(\.id), [1, 2, 3])
    }

    @MainActor
    func testLateSubgroupCatalogCannotOverwriteNewGroup() async {
        let gate = ScheduleGate()
        let model = ScheduleViewModel(now: { self.now }, findGroup: { _ in nil }, fetchSchedule: { _, _, _ in [] }, fetchSubgroups: { _, uid, _ in
            if uid == "old" { await gate.wait() }
            return [SubGroupItem(groupId: "\(uid)-sub", name: uid)]
        }, fetchSubgroupSchedule: { main, _, _, _, _ in [ScheduleItem(name: main)] })
        let old = Task { await model.load(user: UserDTO(scheduleGroupUID: "old", groupName: "Old"), force: false) }
        await gate.waitUntilStarted()
        _ = await model.load(user: UserDTO(scheduleGroupUID: "new", groupName: "New"), force: false)
        gate.resume()
        _ = await old.value
        XCTAssertEqual(model.availableSubgroups.map(\.groupId), ["new-sub"])
        XCTAssertEqual(model.items.compactMap(\.name), ["new"])
    }

}

private struct ExpectedFailure: Error {}

// Deterministically hold one response until its replacement has completed; no sleeps.
@MainActor private final class ScheduleGate {
    private var response: CheckedContinuation<Void, Never>?
    private var started: CheckedContinuation<Void, Never>?
    func wait() async {
        await withCheckedContinuation { continuation in
            response = continuation
            started?.resume(); started = nil
        }
    }
    func waitUntilStarted() async {
        if response == nil { await withCheckedContinuation { started = $0 } }
    }
    func resume() { response?.resume(); response = nil }
}
