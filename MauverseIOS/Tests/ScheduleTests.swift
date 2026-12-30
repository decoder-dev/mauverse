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
}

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
