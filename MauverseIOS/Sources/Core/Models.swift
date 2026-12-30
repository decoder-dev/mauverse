import Foundation

enum UserRole: Int, Codable {
    case all = -1
    case student = 0
    case teacher = 1
}

struct UserDTO: Codable, Equatable {
    var userId: Int?
    var username: String?
    var firstName: String?
    var fullName: String?
    var role: Int?
    var creditBook: String?
    var groupId: String?
    var subGroupId: String?
    var scheduleGroupUID: String?
    var groupName: String?
    var speciality: String?
    var token: String?
    var privateToken: String?
    var error: String?
    var detail: String?

    var displayName: String {
        let value = fullName ?? firstName ?? "Студент"
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Студент" : value
    }

    var greetingName: String {
        let login = username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let directName = firstName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !directName.isEmpty, directName.caseInsensitiveCompare(login) != .orderedSame {
            return directName.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "Студент"
        }

        let normalizedFullName = fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !normalizedFullName.isEmpty,
              normalizedFullName.caseInsensitiveCompare(login) != .orderedSame else {
            return "Студент"
        }
        let parts = normalizedFullName.split(whereSeparator: \.isWhitespace)
        // Russian passport-style ФИО is normally «Фамилия Имя Отчество».
        // Moodle's two-part display name is normally «Имя Фамилия».
        let index = parts.count >= 3 ? 1 : 0
        return parts.indices.contains(index) ? String(parts[index]) : "Студент"
    }

    enum CodingKeys: String, CodingKey {
        case userId = "userid"
        case username
        case firstName = "firstname"
        case fullName = "fullname"
        case role = "roleid"
        case creditBook = "credit_book"
        case groupId = "group_id"
        case subGroupId = "subgroup_id"
        case scheduleGroupUID
        case groupName = "groupname"
        case speciality
        case token
        case privateToken = "private_token"
        case error
        case detail
        case legacyUserId = "userId"
        case legacyFirstName = "firstName"
        case legacyFullName = "fullName"
        case legacyRole = "role"
        case legacyCreditBook = "creditBook"
        case legacyGroupId = "groupId"
        case apiGroupId = "groupid"
        case legacySubGroupId = "subGroupId"
        case legacyGroupName = "groupName"
        case legacyPrivateToken = "privateToken"
    }

    init(
        userId: Int? = nil,
        username: String? = nil,
        firstName: String? = nil,
        fullName: String? = nil,
        role: Int? = nil,
        creditBook: String? = nil,
        groupId: String? = nil,
        subGroupId: String? = nil,
        scheduleGroupUID: String? = nil,
        groupName: String? = nil,
        speciality: String? = nil,
        token: String? = nil,
        privateToken: String? = nil,
        error: String? = nil,
        detail: String? = nil
    ) {
        self.userId = userId
        self.username = username
        self.firstName = firstName
        self.fullName = fullName
        self.role = role
        self.creditBook = creditBook
        self.groupId = groupId
        self.subGroupId = subGroupId
        self.scheduleGroupUID = scheduleGroupUID
        self.groupName = groupName
        self.speciality = speciality
        self.token = token
        self.privateToken = privateToken
        self.error = error
        self.detail = detail
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        userId = values.decodeLossyIntIfPresent(forKey: .userId)
            ?? values.decodeLossyIntIfPresent(forKey: .legacyUserId)
        username = try values.decodeIfPresent(String.self, forKey: .username)
        firstName = try values.decodeIfPresent(String.self, forKey: .firstName)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyFirstName)
        fullName = try values.decodeIfPresent(String.self, forKey: .fullName)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyFullName)
        role = values.decodeLossyIntIfPresent(forKey: .role)
            ?? values.decodeLossyIntIfPresent(forKey: .legacyRole)
        creditBook = values.decodeLossyStringIfPresent(forKey: .creditBook)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyCreditBook)
        groupId = values.decodeLossyStringIfPresent(forKey: .groupId)
            ?? values.decodeLossyStringIfPresent(forKey: .apiGroupId)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyGroupId)
        subGroupId = values.decodeLossyStringIfPresent(forKey: .subGroupId)
            ?? values.decodeLossyStringIfPresent(forKey: .legacySubGroupId)
        scheduleGroupUID = try values.decodeIfPresent(String.self, forKey: .scheduleGroupUID)
        groupName = try values.decodeIfPresent(String.self, forKey: .groupName)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyGroupName)
        speciality = try values.decodeIfPresent(String.self, forKey: .speciality)
        token = try values.decodeIfPresent(String.self, forKey: .token)
        privateToken = try values.decodeIfPresent(String.self, forKey: .privateToken)
            ?? values.decodeLossyStringIfPresent(forKey: .legacyPrivateToken)
        error = try values.decodeIfPresent(String.self, forKey: .error)
        detail = try values.decodeIfPresent(String.self, forKey: .detail)
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(userId, forKey: .userId)
        try values.encodeIfPresent(username, forKey: .username)
        try values.encodeIfPresent(firstName, forKey: .firstName)
        try values.encodeIfPresent(fullName, forKey: .fullName)
        try values.encodeIfPresent(role, forKey: .role)
        try values.encodeIfPresent(creditBook, forKey: .creditBook)
        try values.encodeIfPresent(groupId, forKey: .groupId)
        try values.encodeIfPresent(subGroupId, forKey: .subGroupId)
        try values.encodeIfPresent(scheduleGroupUID, forKey: .scheduleGroupUID)
        try values.encodeIfPresent(groupName, forKey: .groupName)
        try values.encodeIfPresent(speciality, forKey: .speciality)
        try values.encodeIfPresent(token, forKey: .token)
        try values.encodeIfPresent(privateToken, forKey: .privateToken)
        try values.encodeIfPresent(error, forKey: .error)
        try values.encodeIfPresent(detail, forKey: .detail)
    }
}

/// Pairs a response with the username and token that sent it. Never logged or persisted.
struct RequestSession: Equatable, Sendable {
    let username: String?
    let token: String

    init?(username: String?, token: String?) {
        guard let token, !token.isEmpty else { return nil }
        self.username = username
        self.token = token
    }
}

extension UserDTO {
    var requestSession: RequestSession? {
        RequestSession(username: username, token: token?.isEmpty == false ? token : privateToken)
    }

    /// The profile editor promises to keep the chosen group and credit book on this phone.
    /// A delayed response may fill defaults but must not undo those edits or another sign-in.
    mutating func applyProfile(_ profile: UserDTO, requestedFor snapshot: UserDTO) -> Bool {
        guard let expectedSession = snapshot.requestSession, requestSession == expectedSession else { return false }
        userId = profile.userId ?? userId
        firstName = profile.firstName ?? firstName
        fullName = profile.fullName ?? fullName
        role = profile.role ?? role
        if creditBook == nil { creditBook = profile.creditBook }
        // A selected group has an actual schedule UID. An empty name is an explicit removal.
        if scheduleGroupUID == nil, groupName != "", groupName == snapshot.groupName,
           groupId == snapshot.groupId, scheduleGroupUID == snapshot.scheduleGroupUID {
            groupId = profile.groupId ?? groupId
            groupName = profile.groupName ?? groupName
            speciality = profile.speciality ?? speciality
            if let uid = profile.scheduleGroupUID?.trimmingCharacters(in: .whitespacesAndNewlines), !uid.isEmpty, uid != groupId {
                scheduleGroupUID = uid
            }
        }
        return true
    }
}

struct ScheduleItem: Codable, Identifiable, Hashable {
    var id: Int?
    var name: String?
    var teacher: String?
    var room: String?
    var pairType: String?
    var startTime: String?
    var endTime: String?
    var date: String?
    var externalId: String?

    var stableID: String {
        externalId ?? "\(id ?? 0)-\(date ?? "")-\(startTime ?? "")-\(name ?? "")"
    }
}

struct ScheduleResponse: Decodable {
    let update: String?
    let success: Bool?
    let timetable: [ScheduleAPIItem]
}

struct ScheduleAPIItem: Decodable {
    let id: Int?
    let date: String?
    let slot: String?
    let dayOfWeek: String?
    let type: String?
    let disciplines: String?
    let room: String?
    let teacher: String?

    enum CodingKeys: String, CodingKey {
        case id, date, slot, type, disciplines, room, teacher
        case dayOfWeek = "day_of_week"
    }

    var appItem: ScheduleItem {
        let times = (slot ?? "").components(separatedBy: " - ")
        return ScheduleItem(
            id: id,
            name: disciplines,
            teacher: teacher,
            room: room,
            pairType: type,
            startTime: Self.normalizedTime(times.first),
            endTime: times.count > 1 ? Self.normalizedTime(times[1]) : nil,
            date: date,
            externalId: nil
        )
    }

    private static func normalizedTime(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: ":")
        guard parts.count >= 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else {
            return trimmed
        }
        return String(format: "%02d:%02d", hour, minute)
    }
}

struct ScheduleFacultyResponse: Decodable {
    let success: Bool?
    let courses: [ScheduleFaculty]
}

struct ScheduleFaculty: Decodable, Identifiable {
    let facId: Int
    let facultee: String
    var id: Int { facId }

    enum CodingKeys: String, CodingKey {
        case facId = "fac_id"
        case facultee
    }
}

struct ScheduleGroupsResponse: Decodable {
    let success: Bool?
    let groups: [ScheduleGroup]
}

struct ScheduleGroup: Codable, Identifiable, Hashable {
    let groupId: Int
    let group: String
    let speciality: String?
    let uid: String
    var id: Int { groupId }

    enum CodingKeys: String, CodingKey {
        case groupId = "group_id"
        case group, speciality
        case uid = "UID"
    }
}

struct ScheduleTeachersResponse: Decodable {
    let success: Bool?
    let teachers: [ScheduleTeacher]
}

struct ScheduleTeacher: Decodable, Identifiable {
    let teacherId: Int
    let teacher: String
    let uid: String
    var id: Int { teacherId }

    enum CodingKeys: String, CodingKey {
        case teacherId = "teacher_id"
        case teacher
        case uid = "UID"
    }
}

struct NewsItem: Codable, Identifiable, Hashable {
    var title: String?
    var description: String?
    var image: String?
    var link: String?
    var publish: String?

    var id: String { link ?? "\(title ?? "")-\(publish ?? "")" }
}

struct GroupDTO: Codable, Identifiable, Hashable {
    var groupId: Int?
    var groupName: String?
    var name: String?
    var speciality: String?
    var id: String { "\(groupId ?? 0)-\(groupName ?? name ?? "")" }
    var title: String { groupName ?? name ?? "Группа" }
}

/// The gateway exposes 1C UIDs as strings, not numeric schedule IDs.
struct SubGroupItem: Codable, Identifiable, Hashable {
    let groupId: String
    let name: String
    var id: String { groupId }

    enum CodingKeys: String, CodingKey {
        case groupId = "groupid"
        case name
    }
}

struct SubGroupDTO: Codable {
    let groupId: String?
    let speciality: String?
    let subGroups: [SubGroupItem]?
    let error: String?

    enum CodingKeys: String, CodingKey {
        case groupId = "groupid"
        case speciality
        case subGroups = "subgroups"
        case error
    }

    /// Do not mistake an unknown group or malformed response for no subgroups.
    func validatedSubgroups(mainUID: String) -> [SubGroupItem]? {
        guard ScheduleTimeline.text(error) == nil,
              let groupId = ScheduleTimeline.text(groupId),
              groupId.caseInsensitiveCompare(mainUID) == .orderedSame,
              let subGroups else { return nil }
        var seen = Set<String>()
        var result: [SubGroupItem] = []
        for subgroup in subGroups {
            guard let uid = ScheduleTimeline.text(subgroup.groupId),
                  let name = ScheduleTimeline.text(subgroup.name),
                  uid.caseInsensitiveCompare(mainUID) != .orderedSame else { return nil }
            if seen.insert(uid.lowercased()).inserted {
                result.append(SubGroupItem(groupId: uid, name: name))
            }
        }
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// The authenticated gateway returns the original schedule row ID and lowercase keys.
struct GatewayScheduleResponse: Decodable {
    let schedules: [GatewayScheduleItem]?
    let error: String?
}

struct GatewayScheduleItem: Decodable {
    let item: ScheduleItem

    private enum CodingKeys: String, CodingKey {
        case name, teacher, room, date
        case pairType = "pairtype"
        case startTime = "starttime"
        case endTime = "endtime"
        case externalId = "externalid"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        item = ScheduleItem(
            name: try values.decodeIfPresent(String.self, forKey: .name),
            teacher: try values.decodeIfPresent(String.self, forKey: .teacher),
            room: try values.decodeIfPresent(String.self, forKey: .room),
            pairType: try values.decodeIfPresent(String.self, forKey: .pairType),
            startTime: try values.decodeIfPresent(String.self, forKey: .startTime),
            endTime: try values.decodeIfPresent(String.self, forKey: .endTime),
            date: try values.decodeIfPresent(String.self, forKey: .date),
            externalId: values.decodeLossyStringIfPresent(forKey: .externalId)
        )
    }
}

struct Department: Decodable, Identifiable, Hashable {
    var name: String?
    var id: Int?

    enum CodingKeys: String, CodingKey {
        case name, title, id, departmentId
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decodeIfPresent(String.self, forKey: .name)
            ?? values.decodeLossyStringIfPresent(forKey: .title)
        id = values.decodeLossyIntIfPresent(forKey: .id)
            ?? values.decodeLossyIntIfPresent(forKey: .departmentId)
    }
}

struct Telephone: Decodable, Identifiable, Hashable {
    var title: String?
    var person: String?
    var phone: String?
    var phone2: String?
    var fax: String?
    var building2: String?
    var room: String?
    var depEmail: String?
    var id: String { "\(title ?? "")-\(person ?? "")-\(phone ?? "")" }

    enum CodingKeys: String, CodingKey {
        case title, post, person, name, phone, telephone, phone2, fax, building2, building, room
        case depEmail, email
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        title = try values.decodeIfPresent(String.self, forKey: .title)
            ?? values.decodeLossyStringIfPresent(forKey: .post)
        person = try values.decodeIfPresent(String.self, forKey: .person)
            ?? values.decodeLossyStringIfPresent(forKey: .name)
        phone = try values.decodeIfPresent(String.self, forKey: .phone)
            ?? values.decodeLossyStringIfPresent(forKey: .telephone)
        phone2 = try values.decodeIfPresent(String.self, forKey: .phone2)
        fax = try values.decodeIfPresent(String.self, forKey: .fax)
        building2 = try values.decodeIfPresent(String.self, forKey: .building2)
            ?? values.decodeLossyStringIfPresent(forKey: .building)
        room = try values.decodeIfPresent(String.self, forKey: .room)
        depEmail = try values.decodeIfPresent(String.self, forKey: .depEmail)
            ?? values.decodeLossyStringIfPresent(forKey: .email)
    }
}

struct Debt: Codable, Identifiable, Hashable {
    var firstName: String?
    var surname: String?
    var lastName: String?
    var group: String?
    var discipline: String?
    var markType: String?
    var id: String { "\(discipline ?? "")-\(markType ?? "")-\(group ?? "")" }

    enum CodingKeys: String, CodingKey {
        case firstName = "firstname"
        case surname
        case lastName = "lastname"
        case group
        case discipline
        case markType = "marktype"
    }
}

struct Semester: Codable, Identifiable, Hashable {
    var semesterNumber: Int?
    var semester: String?
    var semesterSubtitle: String?
    var debts: [Debt]?
    var id: String { "\(semesterNumber ?? 0)-\(semester ?? "")" }

    enum CodingKeys: String, CodingKey {
        case semesterNumber = "semesternumber"
        case semester
        case semesterSubtitle
        case debts
    }
}

struct SemesterResponse: Codable {
    var semesters: [Semester]?
    var error: String?
    var detail: String?
}

struct DebtResponse: Codable {
    var debts: [Debt]?
    var error: String?
    var detail: String?
}

struct StudentFormField: Codable, Identifiable, Hashable {
    let title: String
    let value: String
    var id: String { title }
}

struct StudentFormRequest: Encodable {
    let sender: String
    let username: String
    let text: [StudentFormField]

    enum CodingKeys: String, CodingKey {
        case sender = "from"
        case username
        case text
    }
}

struct SuccessResponse: Codable {
    var success: Bool?
    var error: String?
    var detail: String?
}

struct MoodleNotification: Codable, Identifiable, Hashable {
    var id: Int
    var subject: String?
    var smallMessage: String?
    var contextURLName: String?
    var contextURL: String?
    var userFromFullName: String?
    var timeCreated: Int?
    var timeCreatedString: String?

    enum CodingKeys: String, CodingKey {
        case id, subject
        case smallMessage = "smallmessage"
        case contextURLName = "contexturlname"
        case contextURL = "contexturl"
        case userFromFullName = "userfromfullname"
        case timeCreated = "timecreated"
        case timeCreatedString = "timecreatedstring"
    }

    var title: String {
        [contextURLName, subject, smallMessage].compactMap { value in
            let text = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }.first ?? "Уведомление ЭИОС"
    }

    var subtitle: String {
        let text = subject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !text.isEmpty, text != title { return text }
        let sender = userFromFullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return sender.isEmpty ? "Электронная образовательная среда" : sender
    }

    var destination: URL? {
        guard let contextURL, let url = URL(string: contextURL),
              url.scheme?.lowercased() == "https",
              url.host?.lowercased().hasSuffix("mauniver.ru") == true else { return nil }
        return url
    }
}

struct NotificationRequest: Encodable {
    let token: String
    let userId: Int
}

struct Teacher: Codable, Identifiable, Hashable {
    var id: Int?
    var teacherId: Int?
    var name: String?
    var fullName: String?
    var email: String?
    var phone: String?
    var post: String?
    var extras: String?
    var stableID: String { "\(teacherId ?? id ?? 0)-\(fullName ?? name ?? "")" }
}

struct APIMessage: Codable {
    var error: String?
    var detail: String?
    var statusCode: Int?
}

enum NewsFilter: Int, CaseIterable, Identifiable {
    case all = 0
    case departments = 1
    case sport = 2
    case students = 3
    case science = 4
    case international = 5
    case events = 6
    case other = 7
    case applicant = 8
    case calendar = 9

    var id: Int { rawValue }
    var title: String {
        return switch self {
        case .all: "Все"
        case .departments: "Подразделения"
        case .sport: "Спорт"
        case .students: "Студентам"
        case .science: "Наука"
        case .international: "Международное"
        case .events: "События"
        case .other: "Другое"
        case .applicant: "Абитуриент"
        case .calendar: "Календарь"
        }
    }
}

private extension KeyedDecodingContainer {
    func decodeLossyStringIfPresent(forKey key: Key) -> String? {
        if let value = try? decode(String.self, forKey: key) {
            return value
        }
        if let value = try? decode(Int.self, forKey: key) {
            return String(value)
        }
        return nil
    }

    func decodeLossyIntIfPresent(forKey key: Key) -> Int? {
        if let value = try? decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? decode(String.self, forKey: key) {
            return Int(value)
        }
        return nil
    }
}
