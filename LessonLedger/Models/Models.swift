import Foundation

enum Payday: Int, Codable, CaseIterable, Identifiable {
    case first = 1
    case fifteenth = 15

    var id: Int { rawValue }

    var title: String {
        "每月\(rawValue)号"
    }

    var cycleDescription: String {
        switch self {
        case .first:
            return "上月1日到月末"
        case .fifteenth:
            return "上月15日到本月14日"
        }
    }
}

struct Institution: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var payday: Payday
    /// 机构兜底单价，主要用于兼容旧数据；实际结算优先使用每位学生自己的单价。
    var pricePerLesson: Decimal
    var colorIndex: Int
}

struct Student: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var institutionID: UUID
    var name: String
    var grade: String? = nil
    var pricePerLesson: Decimal

    var displayName: String {
        let trimmedGrade = grade?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmedGrade.isEmpty ? name : "\(name)（\(trimmedGrade)）"
    }
}

struct PeriodSlot: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var startMinutes: Int
    var endMinutes: Int
}

struct CourseSession: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var batchID: UUID?
    var date: String
    var periodID: UUID
    var startMinutes: Int
    var endMinutes: Int
    var institutionID: UUID
    var studentName: String
    var customPrice: Decimal?
    var studentID: UUID? = nil
}

struct AppData: Codable {
    var semesterName: String
    var semesterStart: String
    var totalWeeks: Int
    var periods: [PeriodSlot]
    var institutions: [Institution]
    var students: [Student]
    var sessions: [CourseSession]
    var isSampleData: Bool

    init(
        semesterName: String,
        semesterStart: String,
        totalWeeks: Int,
        periods: [PeriodSlot],
        institutions: [Institution],
        students: [Student] = [],
        sessions: [CourseSession],
        isSampleData: Bool
    ) {
        self.semesterName = semesterName
        self.semesterStart = semesterStart
        self.totalWeeks = totalWeeks
        self.periods = periods
        self.institutions = institutions
        self.students = students
        self.sessions = sessions
        self.isSampleData = isSampleData
    }

    private enum CodingKeys: String, CodingKey {
        case semesterName
        case semesterStart
        case totalWeeks
        case periods
        case institutions
        case students
        case sessions
        case isSampleData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        semesterName = try container.decode(String.self, forKey: .semesterName)
        semesterStart = try container.decode(String.self, forKey: .semesterStart)
        totalWeeks = try container.decode(Int.self, forKey: .totalWeeks)
        periods = try container.decode([PeriodSlot].self, forKey: .periods)
        institutions = try container.decode([Institution].self, forKey: .institutions)
        students = try container.decodeIfPresent([Student].self, forKey: .students) ?? []
        sessions = try container.decode([CourseSession].self, forKey: .sessions)
        isSampleData = try container.decodeIfPresent(Bool.self, forKey: .isSampleData) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(semesterName, forKey: .semesterName)
        try container.encode(semesterStart, forKey: .semesterStart)
        try container.encode(totalWeeks, forKey: .totalWeeks)
        try container.encode(periods, forKey: .periods)
        try container.encode(institutions, forKey: .institutions)
        try container.encode(students, forKey: .students)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(isSampleData, forKey: .isSampleData)
    }
}