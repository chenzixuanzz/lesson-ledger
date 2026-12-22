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
    var pricePerLesson: Decimal
    var colorIndex: Int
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
}

struct AppData: Codable {
    var semesterName: String
    var semesterStart: String
    var totalWeeks: Int
    var periods: [PeriodSlot]
    var institutions: [Institution]
    var sessions: [CourseSession]
    var isSampleData: Bool
}