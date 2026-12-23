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
    /// 挂靠机构；为空表示独立学生（家长直接结算），结算时按学生本人姓名单独列出。
    var institutionID: UUID? = nil
    var name: String
    var grade: String? = nil
    var pricePerLesson: Decimal
    /// 独立学生自己的发薪日；挂靠机构的学生使用机构的发薪日。
    var privatePayday: Payday? = nil
    /// 学生专属课表颜色；为空时挂靠学生跟随机构颜色，独立学生按姓名自动分配。
    var colorIndex: Int? = nil

    var isIndependent: Bool {
        institutionID == nil
    }

    var effectivePayday: Payday {
        privatePayday ?? .first
    }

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

/// 一份独立的课表，例如「2026年秋」「2027年暑假」。
/// 每个课表有自己的起止日期（开始日期自动对齐周一、结束日期自动对齐周日），
/// 机构、学生与时段在各课表之间共用。
struct Timetable: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    /// 第 1 周周一的日期，格式 yyyy-MM-dd。
    var startDate: String
    /// 最后一周周日的日期，格式 yyyy-MM-dd。
    var endDate: String

    init(id: UUID = UUID(), name: String, startDate: String, endDate: String) {
        self.id = id
        self.name = name
        self.startDate = startDate
        self.endDate = endDate
    }

    /// 用开始日期 + 周数创建课表，自动折算结束周日并做对齐规范化。
    static func withWeeks(id: UUID = UUID(), name: String, startDate: String, weeks: Int) -> Timetable {
        let startBase = ScheduleEngine.date(fromKey: startDate) ?? Date()
        let safeWeeks = max(1, min(60, weeks))
        let provisionalEnd = ScheduleEngine.addDays(ScheduleEngine.startOfWeek(for: startBase), safeWeeks * 7 - 1)
        let range = ScheduleEngine.timetableRange(start: startBase, end: provisionalEnd)
        return Timetable(
            id: id,
            name: name,
            startDate: ScheduleEngine.dateKey(from: range.startMonday),
            endDate: ScheduleEngine.dateKey(from: range.endSunday)
        )
    }

    var totalWeeks: Int {
        guard let start = ScheduleEngine.date(fromKey: startDate),
              let end = ScheduleEngine.date(fromKey: endDate) else {
            return 1
        }
        let range = ScheduleEngine.timetableRange(start: start, end: end)
        return range.weeks
    }

    var totalDays: Int {
        totalWeeks * 7
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case startDate
        case endDate
        /// 兼容旧版本地数据 / 旧备份里的字段。
        case totalWeeks
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        let decodedName = try container.decodeIfPresent(String.self, forKey: .name) ?? "我的课表"
        self.name = decodedName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "我的课表" : decodedName

        let rawStart = try container.decodeIfPresent(String.self, forKey: .startDate) ?? AppData.fallbackStartKey
        let startBase = ScheduleEngine.date(fromKey: rawStart) ?? Date()
        let startMonday = ScheduleEngine.startOfWeek(for: startBase)

        if let rawEnd = try container.decodeIfPresent(String.self, forKey: .endDate),
           let endBase = ScheduleEngine.date(fromKey: rawEnd) {
            let range = ScheduleEngine.timetableRange(start: startMonday, end: endBase)
            self.startDate = ScheduleEngine.dateKey(from: range.startMonday)
            self.endDate = ScheduleEngine.dateKey(from: range.endSunday)
        } else {
            let legacyWeeksRaw = try container.decodeIfPresent(Int.self, forKey: .totalWeeks) ?? 20
            let legacyWeeks = max(1, min(60, legacyWeeksRaw))
            self.startDate = ScheduleEngine.dateKey(from: startMonday)
            self.endDate = ScheduleEngine.dateKey(from: ScheduleEngine.addDays(startMonday, legacyWeeks * 7 - 1))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(startDate, forKey: .startDate)
        try container.encode(endDate, forKey: .endDate)
        // 兼容旧版 App 的读取逻辑。
        try container.encode(totalWeeks, forKey: .totalWeeks)
    }
}

struct CourseSession: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var batchID: UUID?
    var date: String
    var periodID: UUID
    var startMinutes: Int
    var endMinutes: Int
    /// 挂靠机构；为空表示独立学生（家长直接结算）。
    var institutionID: UUID?
    var studentName: String
    /// 教室名（可选）。为空时课表格子会显示所属机构名。
    var roomName: String? = nil
    var customPrice: Decimal?
    var studentID: UUID? = nil
    /// 所属课表；旧数据打开时会自动归到迁移生成的第一份课表。
    var timetableID: UUID? = nil
}

struct AppData: Codable {
    var timetables: [Timetable]
    var activeTimetableID: UUID
    var periods: [PeriodSlot]
    var institutions: [Institution]
    var students: [Student]
    var sessions: [CourseSession]
    var isSampleData: Bool
    /// 是否在课表格子里显示每节课的费用。默认关闭，避免课表截图发给家长时露出价格。
    var scheduleShowsPrice: Bool
    /// 计费口径版本：1 = 旧版按「元 / 节」填写；2 = 按「元 / 小时」填写，再按每节实际时长折算节价。
    var pricingVersion: Int
    /// 最近一次重新签名（Sideloadly 安装）的时间。免费开发者签名 7 天到期，
    /// 「更多」页的签名倒计时以它为起点；由用户在每次续签完成后点“我已重新签名”重置。
    var lastSignedAt: Date?
    /// 是否把课程自动同步到系统日历（配合桌面系统「日历」小组件使用）。
    var calendarSyncEnabled: Bool

    static let currentPricingVersion = 2

    /// 旧版单课表数据迁移时使用的固定 ID，保证本机与 iCloud 对同一份旧数据生成相同结构。
    static let legacyTimetableID = UUID(uuidString: "00000000-0000-0000-0000-000000000001") ?? UUID()
    static let fallbackStartKey = "2026-08-31"

    var activeTimetable: Timetable {
        if let found = timetables.first(where: { $0.id == activeTimetableID }) {
            return found
        }
        if let first = timetables.first {
            return first
        }
        return Timetable.withWeeks(
            id: Self.legacyTimetableID,
            name: "我的课表",
            startDate: Self.fallbackStartKey,
            weeks: 20
        )
    }

    init(
        timetables: [Timetable],
        activeTimetableID: UUID? = nil,
        periods: [PeriodSlot],
        institutions: [Institution],
        students: [Student] = [],
        sessions: [CourseSession],
        isSampleData: Bool,
        scheduleShowsPrice: Bool = false,
        pricingVersion: Int = AppData.currentPricingVersion,
        lastSignedAt: Date? = nil,
        calendarSyncEnabled: Bool = false
    ) {
        let resolvedTimetables: [Timetable]
        if timetables.isEmpty {
            resolvedTimetables = [
                Timetable.withWeeks(
                    id: Self.legacyTimetableID,
                    name: "我的课表",
                    startDate: Self.fallbackStartKey,
                    weeks: 20
                )
            ]
        } else {
            resolvedTimetables = timetables
        }
        self.timetables = resolvedTimetables
        if let activeTimetableID, resolvedTimetables.contains(where: { $0.id == activeTimetableID }) {
            self.activeTimetableID = activeTimetableID
        } else {
            self.activeTimetableID = resolvedTimetables[0].id
        }
        self.periods = periods
        self.institutions = institutions
        self.students = students
        self.sessions = sessions
        self.isSampleData = isSampleData
        self.scheduleShowsPrice = scheduleShowsPrice
        self.pricingVersion = pricingVersion
        self.lastSignedAt = lastSignedAt
        self.calendarSyncEnabled = calendarSyncEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case timetables
        case activeTimetableID
        case periods
        case institutions
        case students
        case sessions
        case isSampleData
        case scheduleShowsPrice
        case pricingVersion
        // 旧版字段：只用于读取旧备份/旧本机数据，以及写出时兼容旧版 App。
        case semesterName
        case semesterStart
        case totalWeeks
        case lastSignedAt
        case calendarSyncEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedPeriods = try container.decode([PeriodSlot].self, forKey: .periods)
        let decodedInstitutions = try container.decode([Institution].self, forKey: .institutions)
        let decodedStudents = try container.decodeIfPresent([Student].self, forKey: .students) ?? []
        var decodedSessions = try container.decode([CourseSession].self, forKey: .sessions)
        let decodedSample = try container.decodeIfPresent(Bool.self, forKey: .isSampleData) ?? false

        var decodedTimetables = try container.decodeIfPresent([Timetable].self, forKey: .timetables) ?? []
        if decodedTimetables.isEmpty {
            let rawLegacyName = try container.decodeIfPresent(String.self, forKey: .semesterName)
            let legacyName = rawLegacyName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let legacyStartRaw = try container.decodeIfPresent(String.self, forKey: .semesterStart)
            let legacyStart: String
            if let legacyStartRaw, let parsed = ScheduleEngine.date(fromKey: legacyStartRaw) {
                legacyStart = ScheduleEngine.dateKey(from: ScheduleEngine.startOfWeek(for: parsed))
            } else {
                legacyStart = Self.fallbackStartKey
            }
            let legacyWeeksRaw = try container.decodeIfPresent(Int.self, forKey: .totalWeeks) ?? 20
            let legacyWeeks = max(1, legacyWeeksRaw)
            decodedTimetables = [
                Timetable.withWeeks(
                    id: Self.legacyTimetableID,
                    name: (legacyName?.isEmpty == false ? legacyName : nil) ?? "我的课表",
                    startDate: legacyStart,
                    weeks: legacyWeeks
                )
            ]
        }

        var resolvedActiveID: UUID
        if let decodedActive = try container.decodeIfPresent(UUID.self, forKey: .activeTimetableID),
           decodedTimetables.contains(where: { $0.id == decodedActive }) {
            resolvedActiveID = decodedActive
        } else {
            resolvedActiveID = decodedTimetables[0].id
        }

        let validTimetableIDs = Set(decodedTimetables.map { $0.id })
        for index in decodedSessions.indices {
            if let sessionTimetableID = decodedSessions[index].timetableID,
               validTimetableIDs.contains(sessionTimetableID) {
                continue
            }
            decodedSessions[index].timetableID = resolvedActiveID
        }

        self.timetables = decodedTimetables
        self.activeTimetableID = resolvedActiveID
        self.periods = decodedPeriods
        self.institutions = decodedInstitutions
        self.students = decodedStudents
        self.sessions = decodedSessions
        self.isSampleData = decodedSample
        self.scheduleShowsPrice = try container.decodeIfPresent(Bool.self, forKey: .scheduleShowsPrice) ?? false
        self.pricingVersion = try container.decodeIfPresent(Int.self, forKey: .pricingVersion) ?? 1
        self.lastSignedAt = try container.decodeIfPresent(Date.self, forKey: .lastSignedAt)
        self.calendarSyncEnabled = try container.decodeIfPresent(Bool.self, forKey: .calendarSyncEnabled) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        let active = activeTimetable
        try container.encode(timetables, forKey: .timetables)
        try container.encode(activeTimetableID, forKey: .activeTimetableID)
        try container.encode(periods, forKey: .periods)
        try container.encode(institutions, forKey: .institutions)
        try container.encode(students, forKey: .students)
        try container.encode(sessions, forKey: .sessions)
        try container.encode(isSampleData, forKey: .isSampleData)
        try container.encode(scheduleShowsPrice, forKey: .scheduleShowsPrice)
        try container.encode(pricingVersion, forKey: .pricingVersion)
        try container.encodeIfPresent(lastSignedAt, forKey: .lastSignedAt)
        try container.encode(calendarSyncEnabled, forKey: .calendarSyncEnabled)
        // 兼容旧版 App 的读取逻辑。
        try container.encode(active.name, forKey: .semesterName)
        try container.encode(active.startDate, forKey: .semesterStart)
        try container.encode(active.totalWeeks, forKey: .totalWeeks)
    }
}