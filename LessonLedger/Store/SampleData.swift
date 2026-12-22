import Foundation

enum SampleData {
    private struct CourseTemplate {
        let weekday: Int
        let startMinutes: Int
        let endMinutes: Int
        let institutionIndex: Int
        let studentName: String
        let customPrice: Decimal?
    }

    static func make(reference: Date = Date()) -> AppData {
        let calendar = ScheduleEngine.calendar
        let currentMonday = ScheduleEngine.startOfWeek(for: reference)
        // 让当前周固定落在示例学期的第 17 周；2026-12-21 所在周对应 2026-08-31 开学。
        let termStart = ScheduleEngine.addDays(currentMonday, -16 * 7)
        let termStartKey = ScheduleEngine.dateKey(from: termStart)
        let year = calendar.component(.year, from: currentMonday)
        let semesterName = "\(year)年秋"

        let periods = [
            PeriodSlot(startMinutes: 8 * 60, endMinutes: 10 * 60),
            PeriodSlot(startMinutes: 10 * 60, endMinutes: 12 * 60),
            PeriodSlot(startMinutes: 13 * 60, endMinutes: 15 * 60),
            PeriodSlot(startMinutes: 15 * 60, endMinutes: 17 * 60),
            PeriodSlot(startMinutes: 17 * 60 + 30, endMinutes: 19 * 60 + 30),
            PeriodSlot(startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30)
        ]

        let institutions = [
            Institution(name: "启航教育", payday: .first, pricePerLesson: 220, colorIndex: 0),
            Institution(name: "明德书院", payday: .fifteenth, pricePerLesson: 180, colorIndex: 1),
            Institution(name: "青藤学习中心", payday: .fifteenth, pricePerLesson: 260, colorIndex: 2)
        ]

        let templates: [CourseTemplate] = [
            CourseTemplate(weekday: 1, startMinutes: 19 * 60, endMinutes: 21 * 60, institutionIndex: 0, studentName: "陈一诺", customPrice: nil),
            CourseTemplate(weekday: 2, startMinutes: 19 * 60 + 15, endMinutes: 21 * 60 + 15, institutionIndex: 1, studentName: "林浩宇", customPrice: nil),
            CourseTemplate(weekday: 3, startMinutes: 16 * 60 + 30, endMinutes: 18 * 60 + 30, institutionIndex: 2, studentName: "周予安", customPrice: nil),
            CourseTemplate(weekday: 3, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 1, studentName: "苏念", customPrice: nil),
            CourseTemplate(weekday: 4, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 0, studentName: "赵星野", customPrice: nil),
            CourseTemplate(weekday: 5, startMinutes: 19 * 60 + 20, endMinutes: 21 * 60 + 20, institutionIndex: 2, studentName: "许知夏", customPrice: nil),
            CourseTemplate(weekday: 6, startMinutes: 8 * 60 + 30, endMinutes: 10 * 60 + 30, institutionIndex: 0, studentName: "沈嘉木", customPrice: nil),
            CourseTemplate(weekday: 6, startMinutes: 10 * 60 + 15, endMinutes: 12 * 60 + 15, institutionIndex: 1, studentName: "一对二（小班）", customPrice: 240),
            CourseTemplate(weekday: 6, startMinutes: 17 * 60 + 10, endMinutes: 19 * 60 + 10, institutionIndex: 2, studentName: "顾清和", customPrice: nil),
            CourseTemplate(weekday: 6, startMinutes: 19 * 60, endMinutes: 21 * 60, institutionIndex: 0, studentName: "陆知远", customPrice: nil),
            CourseTemplate(weekday: 7, startMinutes: 8 * 60, endMinutes: 10 * 60, institutionIndex: 1, studentName: "白景行", customPrice: nil),
            CourseTemplate(weekday: 7, startMinutes: 10 * 60 + 15, endMinutes: 12 * 60 + 15, institutionIndex: 2, studentName: "江晚晴", customPrice: nil),
            CourseTemplate(weekday: 7, startMinutes: 14 * 60 + 50, endMinutes: 16 * 60 + 50, institutionIndex: 0, studentName: "宋予墨", customPrice: nil),
            CourseTemplate(weekday: 7, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 1, studentName: "温书瑶", customPrice: nil)
        ]

        var sessions: [CourseSession] = []
        for week in 11...17 {
            guard let weekStart = ScheduleEngine.weekStart(forWeekNumber: week, semesterStartKey: termStartKey) else { continue }
            for template in templates {
                let date = ScheduleEngine.addDays(weekStart, template.weekday - 1)
                guard let period = ScheduleEngine.period(forStartMinutes: template.startMinutes, in: periods) else { continue }
                let session = CourseSession(
                    batchID: UUID(),
                    date: ScheduleEngine.dateKey(from: date),
                    periodID: period.id,
                    startMinutes: template.startMinutes,
                    endMinutes: template.endMinutes,
                    institutionID: institutions[template.institutionIndex].id,
                    studentName: template.studentName,
                    customPrice: template.customPrice
                )
                sessions.append(session)
            }
        }

        return AppData(
            semesterName: semesterName,
            semesterStart: termStartKey,
            totalWeeks: 24,
            periods: periods,
            institutions: institutions,
            sessions: sessions,
            isSampleData: true
        )
    }
}