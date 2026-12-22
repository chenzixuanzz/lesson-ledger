import Foundation

struct SettlementLine: Identifiable {
    let id: String
    let title: String
    let unitPrice: Decimal
    let dateKeys: [String]

    var count: Int { dateKeys.count }
    var amount: Decimal { unitPrice * Decimal(count) }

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

    var id: UUID { institution.id }
    var totalLessons: Int { lines.reduce(0) { $0 + $1.count } }
    var totalAmount: Decimal { lines.reduce(Decimal.zero) { $0 + $1.amount } }
}

struct MonthSettlement {
    let month: Date
    let items: [InstitutionSettlement]

    var totalAmount: Decimal { items.reduce(Decimal.zero) { $0 + $1.totalAmount } }
    var totalLessons: Int { items.reduce(0) { $0 + $1.totalLessons } }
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

        struct Bucket {
            var title: String
            var unitPrice: Decimal
            var dateKeys: [String]
        }

        var buckets: [String: Bucket] = [:]
        for session in inCycle {
            let student = session.studentID.flatMap { studentsByID[$0] }
            let price = session.customPrice ?? student?.pricePerLesson ?? institution.pricePerLesson
            let title = student?.displayName ?? session.studentName
            let identity = student.map { $0.id.uuidString } ?? session.studentName
            let key = "\(identity)||\(ScheduleEngine.plainString(price))"
            if var existing = buckets[key] {
                existing.dateKeys.append(session.date)
                buckets[key] = existing
            } else {
                buckets[key] = Bucket(title: title, unitPrice: price, dateKeys: [session.date])
            }
        }

        let lines = buckets.map { entry -> SettlementLine in
            SettlementLine(
                id: entry.key,
                title: entry.value.title,
                unitPrice: entry.value.unitPrice,
                dateKeys: entry.value.dateKeys.sorted()
            )
        }
        .sorted { lhs, rhs in
            let titleOrder = lhs.title.localizedCompare(rhs.title)
            if titleOrder != .orderedSame {
                return titleOrder == .orderedAscending
            }
            return lhs.unitPrice < rhs.unitPrice
        }

        return InstitutionSettlement(
            institution: institution,
            settlementDate: cycle.settlement,
            periodStart: cycle.start,
            periodEndExclusive: cycle.endExclusive,
            lines: lines
        )
    }

    static func monthSettlement(
        institutions: [Institution],
        sessions: [CourseSession],
        students: [Student] = [],
        month: Date
    ) -> MonthSettlement {
        let items = institutions.map { institution in
            settlement(for: institution, sessions: sessions, students: students, paydayMonth: month)
        }
        .sorted { lhs, rhs in
            if lhs.settlementDate != rhs.settlementDate {
                return lhs.settlementDate < rhs.settlementDate
            }
            return lhs.institution.name.localizedCompare(rhs.institution.name) == .orderedAscending
        }
        return MonthSettlement(month: month, items: items)
    }
}