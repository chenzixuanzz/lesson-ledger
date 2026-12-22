import Foundation

enum ScheduleEngine {
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.timeZone = .current
        calendar.firstWeekday = 2
        return calendar
    }

    private static let weekdayNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    private static let weekdayShortNames = ["一", "二", "三", "四", "五", "六", "日"]

    // MARK: - Date keys

    static func dateKey(from date: Date) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    static func date(fromKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func addDays(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func addMonths(_ date: Date, _ months: Int) -> Date {
        calendar.date(byAdding: .month, value: months, to: date) ?? date
    }

    static func monthStart(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: DateComponents(year: comps.year, month: comps.month, day: 1)) ?? startOfDay(date)
    }

    /// 以周一为一周的开始。
    static func startOfWeek(for date: Date) -> Date {
        let day = startOfDay(date)
        let weekday = calendar.component(.weekday, from: day)
        let mondayOffset = (weekday + 5) % 7
        return addDays(day, -mondayOffset)
    }

    static func weekDays(forWeekStart weekStart: Date) -> [Date] {
        (0..<7).map { addDays(weekStart, $0) }
    }

    /// 周一 = 1 ... 周日 = 7
    static func weekdayIndex(for date: Date) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return ((weekday + 5) % 7) + 1
    }

    static func weekNumber(for date: Date, semesterStartKey: String) -> Int {
        guard let termStart = Self.date(fromKey: semesterStartKey) else { return 1 }
        let termMonday = startOfWeek(for: termStart)
        let targetMonday = startOfWeek(for: date)
        let days = calendar.dateComponents([.day], from: termMonday, to: targetMonday).day ?? 0
        return Int(floor(Double(days) / 7.0)) + 1
    }

    static func weekStart(forWeekNumber number: Int, semesterStartKey: String) -> Date? {
        guard let termStart = Self.date(fromKey: semesterStartKey) else { return nil }
        return addDays(startOfWeek(for: termStart), (number - 1) * 7)
    }

    struct TimetableRange {
        let startMonday: Date
        let endSunday: Date
        let weeks: Int
        let days: Int
    }

    /// 把任意起止日期规范成「周一开始、周日结束」的整周范围，最多 60 周。
    static func timetableRange(start: Date, end: Date) -> TimetableRange {
        let startMonday = startOfWeek(for: start)
        var endSunday = addDays(startOfWeek(for: end), 6)
        if endSunday < startMonday {
            endSunday = addDays(startMonday, 6)
        }
        let rawDays = (calendar.dateComponents([.day], from: startMonday, to: endSunday).day ?? 6) + 1
        let clampedWeeks = max(1, min(60, rawDays / 7))
        let clampedEnd = addDays(startMonday, clampedWeeks * 7 - 1)
        return TimetableRange(
            startMonday: startMonday,
            endSunday: clampedEnd,
            weeks: clampedWeeks,
            days: clampedWeeks * 7
        )
    }

    static func daysInclusive(from start: Date, to end: Date) -> Int {
        let a = startOfDay(start)
        let b = startOfDay(end)
        return max(1, (calendar.dateComponents([.day], from: a, to: b).day ?? 0) + 1)
    }

    /// 课表格子里使用的紧凑金额，例如 ¥220。
    static func yuanText(_ amount: Decimal) -> String {
        let number = NSDecimalNumber(decimal: amount)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        let text = formatter.string(from: number) ?? plainString(amount)
        return "¥\(text)"
    }

    // MARK: - Periods and time

    static func periodIndex(forStartMinutes minutes: Int, in periods: [PeriodSlot]) -> Int? {
        guard !periods.isEmpty else { return nil }
        var bestIndex = 0
        var bestDistance = abs(periods[0].startMinutes - minutes)
        for index in periods.indices.dropFirst() {
            let distance = abs(periods[index].startMinutes - minutes)
            if distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        return bestIndex
    }

    static func period(forStartMinutes minutes: Int, in periods: [PeriodSlot]) -> PeriodSlot? {
        guard let index = periodIndex(forStartMinutes: minutes, in: periods) else { return nil }
        return periods[index]
    }

    static func timeText(minutes: Int) -> String {
        let normalized = ((minutes % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", normalized / 60, normalized % 60)
    }

    static func dateForTime(minutes: Int) -> Date {
        let hour = max(0, min(23, minutes / 60))
        let minute = max(0, min(59, minutes % 60))
        return calendar.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: hour, minute: minute)) ?? Date()
    }

    static func minutesFromTime(_ date: Date) -> Int {
        let comps = calendar.dateComponents([.hour, .minute], from: date)
        return (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
    }

    static func durationText(startMinutes: Int, endMinutes: Int) -> String {
        let minutes = max(0, endMinutes - startMinutes)
        let hours = Double(minutes) / 60.0
        if minutes % 60 == 0 {
            return String(format: "%.0f 小时", hours)
        }
        return String(format: "%.1f 小时", hours)
    }

    // MARK: - Labels

    static func weekdayName(_ index: Int) -> String {
        guard (1...7).contains(index) else { return "" }
        return weekdayNames[index - 1]
    }

    static func weekdayShortName(_ index: Int) -> String {
        guard (1...7).contains(index) else { return "" }
        return weekdayShortNames[index - 1]
    }

    static func monthTitle(_ date: Date) -> String {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return "\(comps.year ?? 0)年\(comps.month ?? 0)月"
    }

    static func dayTitle(_ date: Date) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return "\(comps.month ?? 0)月\(comps.day ?? 0)日"
    }

    static func shortMonthDay(_ date: Date) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d.%02d", comps.month ?? 0, comps.day ?? 0)
    }

    static func slashDate(_ date: Date) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d/%02d", comps.month ?? 0, comps.day ?? 0)
    }

    static func hyphenDate(_ date: Date) -> String {
        let comps = calendar.dateComponents([.month, .day], from: date)
        return String(format: "%02d-%02d", comps.month ?? 0, comps.day ?? 0)
    }

    static func weekRangeTitle(weekStart: Date) -> String {
        let end = addDays(weekStart, 6)
        return "\(dayTitle(weekStart)) – \(dayTitle(end))"
    }

    static func cycleRangeTitle(start: Date, endExclusive: Date) -> String {
        let endInclusive = addDays(endExclusive, -1)
        return "\(dayTitle(start)) – \(dayTitle(endInclusive))"
    }

    // MARK: - Money

    static func currency(_ amount: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.currencyCode = "CNY"
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSDecimalNumber(decimal: amount)) ?? "¥\(plainString(amount))"
    }

    static func plainString(_ amount: Decimal) -> String {
        NSDecimalNumber(decimal: amount).stringValue
    }

    // MARK: - Pricing

    /// 金额统一保留两位小数，避免 1.5 小时等折算出现分以下的浮点尾数。
    static func roundedMoney(_ amount: Decimal) -> Decimal {
        var input = amount
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, 2, .plain)
        return rounded
    }

    /// 按每小时单价和本节课实际时长计算这一节的费用。
    static func sessionPrice(hourlyRate: Decimal, startMinutes: Int, endMinutes: Int) -> Decimal {
        let minutes = max(0, endMinutes - startMinutes)
        guard minutes > 0, hourlyRate > 0 else { return .zero }
        let raw = hourlyRate * Decimal(minutes) / Decimal(60)
        return roundedMoney(raw)
    }

    static func parsePrice(_ text: String) -> Decimal? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "，", with: "")
            .replacingOccurrences(of: "¥", with: "")
        guard !cleaned.isEmpty else { return nil }
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }
}