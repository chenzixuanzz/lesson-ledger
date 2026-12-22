import Foundation

struct SettlementLine: Identifiable {
    let id: String
    let title: String
    /// 每小时单价（单节改价时记录折算参考的小时价，明细以 perSessionAmount 为准）。
    let hourlyRate: Decimal
    let durationMinutes: Int
    /// 这一节最终计入结算的金额（元 / 节）。
    let perSessionAmount: Decimal
    let isCustomPrice: Bool
    let dateKeys: [String]

    var count: Int { dateKeys.count }
    var amount: Decimal { perSessionAmount * Decimal(count) }

    var durationText: String {
        ScheduleEngine.durationText(startMinutes: 0, endMinutes: durationMinutes)
    }

    var datesText: String {
        dateKeys.compactMap { ScheduleEngine.date(fromKey: $0) }
            .map { ScheduleEngine.slashDate($0) }
            .joined(separator: "、")
    }
}

struct InstitutionSettlement: Identifiable {
    let institution: Institution
    let settlementDate: Date
    let periodStart: Date
    let periodEndExclusive: Date
    let lines: [SettlementLine]
    /// 不挂靠机构的独立学生：按学生姓名单独生成一张结算卡片。
    let isIndependent: Bool

    var id: UUID { institution.id }
    var totalLessons: Int { lines.reduce(0) { $0 + $1.count } }
    var totalAmount: Decimal { lines.reduce(Decimal.zero) { $0 + $1.amount } }
}

struct MonthSettlement {
    let month: Date
    let items: [InstitutionSettlement]

    var totalAmount: Decimal { items.reduce(Decimal.zero) { $0 + $1.totalAmount } }
    var totalLessons: Int { items.reduce(0) { $0 + $1.totalLessons } }
    var institutionCount: Int { items.filter { !$0.isIndependent }.count }
    var independentCount: Int { items.filter { $0.isIndependent }.count }
}

enum SettlementEngine {
    /// 发薪月内的一个结算周期：
    /// 1号发薪 -> 上月1日（含）到本月1日（不含）
    /// 15号发薪 -> 上月15日（含）到本月15日（不含）
    static func cycle(payday: Payday, paydayMonth: Date) -> (settlement: Date, start: Date, endExclusive: Date) {
        let calendar = ScheduleEngine.calendar
        let comps = calendar.dateComponents([.year, .month], from: paydayMonth)
        let settlement = calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: payday.rawValue))
            ?? ScheduleEngine.monthStart(paydayMonth)
        let start = calendar.date(byAdding: .month, value: -1, to: settlement) ?? settlement
        return (settlement, start, settlement)
    }

    static func settlement(
        for institution: Institution,
        sessions: [CourseSession],
        students: [Student] = [],
        paydayMonth: Date
    ) -> InstitutionSettlement {
        let cycle = cycle(payday: institution.payday, paydayMonth: paydayMonth)
        let startKey = ScheduleEngine.dateKey(from: cycle.start)
        let endKey = ScheduleEngine.dateKey(from: cycle.endExclusive)

        let inCycle = sessions.filter {
            $0.institutionID == institution.id && $0.date >= startKey && $0.date < endKey
        }
        let studentsByID = Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0) })
        let lines = makeLines(inCycle: inCycle, studentsByID: studentsByID, fallbackHourlyRate: institution.pricePerLesson)

        return InstitutionSettlement(
            institution: institution,
            settlementDate: cycle.settlement,
            periodStart: cycle.start,
            periodEndExclusive: cycle.endExclusive,
            lines: lines,
            isIndependent: false
        )
    }

    /// 独立学生（不挂靠机构，家长直接结算）：把学生本人当成一个单独的结算单位。
    static func settlement(
        forIndependent student: Student,
        sessions: [CourseSession],
        students: [Student] = [],
        paydayMonth: Date,
        colorIndex: Int = 2
    ) -> InstitutionSettlement {
        let payday = student.effectivePayday
        let cycle = cycle(payday: payday, paydayMonth: paydayMonth)
        let startKey = ScheduleEngine.dateKey(from: cycle.start)
        let endKey = ScheduleEngine.dateKey(from: cycle.endExclusive)

        let inCycle = sessions.filter {
            $0.institutionID == nil
                && $0.studentID == student.id
                && $0.date >= startKey
                && $0.date < endKey
        }
        let studentsByID = Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0) })
        let lines = makeLines(inCycle: inCycle, studentsByID: studentsByID, fallbackHourlyRate: student.pricePerLesson)

        let synthetic = Institution(
            id: student.id,
            name: student.name,
            payday: payday,
            pricePerLesson: student.pricePerLesson,
            colorIndex: colorIndex
        )

        return InstitutionSettlement(
            institution: synthetic,
            settlementDate: cycle.settlement,
            periodStart: cycle.start,
            periodEndExclusive: cycle.endExclusive,
            lines: lines,
            isIndependent: true
        )
    }

    static func monthSettlement(
        institutions: [Institution],
        sessions: [CourseSession],
        students: [Student] = [],
        month: Date
    ) -> MonthSettlement {
        var items: [InstitutionSettlement] = institutions.map { institution in
            settlement(for: institution, sessions: sessions, students: students, paydayMonth: month)
        }

        let independents = students
            .filter { $0.institutionID == nil }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
        for (index, student) in independents.enumerated() {
            items.append(
                settlement(
                    forIndependent: student,
                    sessions: sessions,
                    students: students,
                    paydayMonth: month,
                    colorIndex: independentColorIndex(offset: index)
                )
            )
        }

        // 兜底：没有对应学生档案的独立课程（例如删除学生后保留的历史课程），按学生姓名归组结算。
        let validStudentIDs = Set(students.map { $0.id })
        let orphanSessions = sessions.filter { session in
            guard session.institutionID == nil else { return false }
            guard let studentID = session.studentID else { return true }
            return !validStudentIDs.contains(studentID)
        }
        if !orphanSessions.isEmpty {
            let studentsByID = Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0) })
            let grouped = Dictionary(grouping: orphanSessions) { session -> String in
                let trimmed = session.studentName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return trimmed.isEmpty ? "未填学生" : trimmed
            }
            let sortedKeys = grouped.keys.sorted()
            for (offset, key) in sortedKeys.enumerated() {
                guard let group = grouped[key], let first = group.first else { continue }
                let trimmedName = first.studentName.trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = trimmedName.isEmpty ? "未填学生" : trimmedName
                let payday: Payday = .first
                let cycle = cycle(payday: payday, paydayMonth: month)
                let startKey = ScheduleEngine.dateKey(from: cycle.start)
                let endKey = ScheduleEngine.dateKey(from: cycle.endExclusive)
                let inCycle = group.filter { $0.date >= startKey && $0.date < endKey }
                let fallbackHourlyRate = mostFrequentHourlyRate(in: group)
                let lines = makeLines(inCycle: inCycle, studentsByID: studentsByID, fallbackHourlyRate: fallbackHourlyRate)
                let synthetic = Institution(
                    id: UUID(),
                    name: displayName,
                    payday: payday,
                    pricePerLesson: fallbackHourlyRate,
                    colorIndex: independentColorIndex(offset: independents.count + offset)
                )
                items.append(
                    InstitutionSettlement(
                        institution: synthetic,
                        settlementDate: cycle.settlement,
                        periodStart: cycle.start,
                        periodEndExclusive: cycle.endExclusive,
                        lines: lines,
                        isIndependent: true
                    )
                )
            }
        }

        items.sort { lhs, rhs in
            if lhs.settlementDate != rhs.settlementDate {
                return lhs.settlementDate < rhs.settlementDate
            }
            return lhs.institution.name.localizedCompare(rhs.institution.name) == .orderedAscending
        }
        return MonthSettlement(month: month, items: items)
    }

    // MARK: - Helpers

    private static func makeLines(
        inCycle: [CourseSession],
        studentsByID: [UUID: Student],
        fallbackHourlyRate: Decimal
    ) -> [SettlementLine] {
        struct Bucket {
            var title: String
            var hourlyRate: Decimal
            var durationMinutes: Int
            var perSessionAmount: Decimal
            var isCustomPrice: Bool
            var dateKeys: [String]
        }

        var buckets: [String: Bucket] = [:]
        for session in inCycle {
            let student = session.studentID.flatMap { studentsByID[$0] }
            let hourlyRate = student?.pricePerLesson ?? fallbackHourlyRate
            let durationMinutes = max(0, session.endMinutes - session.startMinutes)
            let isCustomPrice = session.customPrice != nil
            let perSessionAmount = session.customPrice ?? ScheduleEngine.sessionPrice(
                hourlyRate: hourlyRate,
                startMinutes: session.startMinutes,
                endMinutes: session.endMinutes
            )
            let title = student?.displayName ?? session.studentName
            let identity = student.map { $0.id.uuidString } ?? session.studentName
            let priceMode = isCustomPrice ? "custom" : "hourly"
            let key = "\(identity)||\(ScheduleEngine.plainString(hourlyRate))||\(durationMinutes)||\(ScheduleEngine.plainString(perSessionAmount))||\(priceMode)"
            if var existing = buckets[key] {
                existing.dateKeys.append(session.date)
                buckets[key] = existing
            } else {
                buckets[key] = Bucket(
                    title: title,
                    hourlyRate: hourlyRate,
                    durationMinutes: durationMinutes,
                    perSessionAmount: perSessionAmount,
                    isCustomPrice: isCustomPrice,
                    dateKeys: [session.date]
                )
            }
        }

        return buckets.map { entry -> SettlementLine in
            SettlementLine(
                id: entry.key,
                title: entry.value.title,
                hourlyRate: entry.value.hourlyRate,
                durationMinutes: entry.value.durationMinutes,
                perSessionAmount: entry.value.perSessionAmount,
                isCustomPrice: entry.value.isCustomPrice,
                dateKeys: entry.value.dateKeys.sorted()
            )
        }
        .sorted { lhs, rhs in
            let titleOrder = lhs.title.localizedCompare(rhs.title)
            if titleOrder != .orderedSame {
                return titleOrder == .orderedAscending
            }
            if lhs.durationMinutes != rhs.durationMinutes {
                return lhs.durationMinutes < rhs.durationMinutes
            }
            return lhs.perSessionAmount < rhs.perSessionAmount
        }
    }

    private static func independentColorIndex(offset: Int) -> Int {
        (offset + 2) % 7
    }

    /// 兜底：从历史单节改价里反推最常见的每小时单价。
    private static func mostFrequentHourlyRate(in sessions: [CourseSession]) -> Decimal {
        var counts: [String: (rate: Decimal, count: Int)] = [:]
        for session in sessions {
            guard let price = session.customPrice, price > 0 else { continue }
            let minutes = max(1, session.endMinutes - session.startMinutes)
            let rate = ScheduleEngine.roundedMoney(price * Decimal(60) / Decimal(minutes))
            let key = ScheduleEngine.plainString(rate)
            var entry = counts[key] ?? (rate: rate, count: 0)
            entry.count += 1
            counts[key] = entry
        }
        return counts.values.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            return lhs.rate > rhs.rate
        }.first?.rate ?? .zero
    }
}