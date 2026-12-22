import Foundation

enum SampleData {
    private struct StudentSeed {
        let institutionIndex: Int
        let name: String
        let grade: String?
        let price: Decimal
    }

    private struct CourseTemplate {
        let weekday: Int
        let startMinutes: Int
        let endMinutes: Int
        let institutionIndex: Int
        let studentName: String
    }

    static func make(reference: Date = Date()) -> AppData {
        let calendar = ScheduleEngine.calendar
        let currentMonday = ScheduleEngine.startOfWeek(for: reference)
        // 让当前周固定落在示例学期的第 17 周；2026-12-21 所在周对应 2026-08-31 开学。
        let termStart = ScheduleEngine.addDays(currentMonday, -16 * 7)
        let termStartKey = ScheduleEngine.dateKey(from: termStart)
        let year = calendar.component(.year, from: currentMonday)
        let semesterName = "\(year)年秋"
        let timetable = Timetable.withWeeks(name: semesterName, startDate: termStartKey, weeks: 24)

        let periods = [
            PeriodSlot(startMinutes: 8 * 60, endMinutes: 10 * 60),
            PeriodSlot(startMinutes: 10 * 60, endMinutes: 12 * 60),
            PeriodSlot(startMinutes: 13 * 60, endMinutes: 15 * 60),
            PeriodSlot(startMinutes: 15 * 60, endMinutes: 17 * 60),
            PeriodSlot(startMinutes: 17 * 60 + 30, endMinutes: 19 * 60 + 30),
            PeriodSlot(startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30)
        ]

        let institutions = [
            // 示例课程都是 2 小时一节，这里按每小时单价填写（110 × 2 = 220 元/节）。
            Institution(name: "启航教育", payday: .first, pricePerLesson: 110, colorIndex: 0),
            Institution(name: "明德书院", payday: .fifteenth, pricePerLesson: 90, colorIndex: 1),
            Institution(name: "青藤学习中心", payday: .fifteenth, pricePerLesson: 130, colorIndex: 2)
        ]

        let studentSeeds: [StudentSeed] = [
            StudentSeed(institutionIndex: 0, name: "陈一诺", grade: "初二", price: 110),
            StudentSeed(institutionIndex: 0, name: "赵星野", grade: "初三", price: 120),
            StudentSeed(institutionIndex: 0, name: "沈嘉木", grade: "初一", price: 100),
            StudentSeed(institutionIndex: 0, name: "陆知远", grade: "初三", price: 130),
            StudentSeed(institutionIndex: 0, name: "宋予墨", grade: "初二", price: 115),
            StudentSeed(institutionIndex: 1, name: "林浩宇", grade: "初二", price: 90),
            StudentSeed(institutionIndex: 1, name: "苏念", grade: "初三", price: 100),
            StudentSeed(institutionIndex: 1, name: "白景行", grade: "初一", price: 95),
            StudentSeed(institutionIndex: 1, name: "温书瑶", grade: "初三", price: 105),
            StudentSeed(institutionIndex: 1, name: "一对二（小班）", grade: nil, price: 120),
            StudentSeed(institutionIndex: 2, name: "周予安", grade: "初三", price: 130),
            StudentSeed(institutionIndex: 2, name: "许知夏", grade: "初二", price: 140),
            StudentSeed(institutionIndex: 2, name: "顾清和", grade: "初三", price: 125),
            StudentSeed(institutionIndex: 2, name: "江晚晴", grade: "初一", price: 135)
        ]

        let students = studentSeeds.map { seed in
            Student(
                institutionID: institutions[seed.institutionIndex].id,
                name: seed.name,
                grade: seed.grade,
                pricePerLesson: seed.price
            )
        }
        let studentByName = Dictionary(uniqueKeysWithValues: students.map { ($0.name, $0) })

        let templates: [CourseTemplate] = [
            CourseTemplate(weekday: 1, startMinutes: 19 * 60, endMinutes: 21 * 60, institutionIndex: 0, studentName: "陈一诺"),
            CourseTemplate(weekday: 2, startMinutes: 19 * 60 + 15, endMinutes: 21 * 60 + 15, institutionIndex: 1, studentName: "林浩宇"),
            CourseTemplate(weekday: 3, startMinutes: 16 * 60 + 30, endMinutes: 18 * 60 + 30, institutionIndex: 2, studentName: "周予安"),
            CourseTemplate(weekday: 3, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 1, studentName: "苏念"),
            CourseTemplate(weekday: 4, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 0, studentName: "赵星野"),
            CourseTemplate(weekday: 5, startMinutes: 19 * 60 + 20, endMinutes: 21 * 60 + 20, institutionIndex: 2, studentName: "许知夏"),
            CourseTemplate(weekday: 6, startMinutes: 8 * 60 + 30, endMinutes: 10 * 60 + 30, institutionIndex: 0, studentName: "沈嘉木"),
            CourseTemplate(weekday: 6, startMinutes: 10 * 60 + 15, endMinutes: 12 * 60 + 15, institutionIndex: 1, studentName: "一对二（小班）"),
            CourseTemplate(weekday: 6, startMinutes: 17 * 60 + 10, endMinutes: 19 * 60 + 10, institutionIndex: 2, studentName: "顾清和"),
            CourseTemplate(weekday: 6, startMinutes: 19 * 60, endMinutes: 21 * 60, institutionIndex: 0, studentName: "陆知远"),
            CourseTemplate(weekday: 7, startMinutes: 8 * 60, endMinutes: 10 * 60, institutionIndex: 1, studentName: "白景行"),
            CourseTemplate(weekday: 7, startMinutes: 10 * 60 + 15, endMinutes: 12 * 60 + 15, institutionIndex: 2, studentName: "江晚晴"),
            CourseTemplate(weekday: 7, startMinutes: 14 * 60 + 50, endMinutes: 16 * 60 + 50, institutionIndex: 0, studentName: "宋予墨"),
            CourseTemplate(weekday: 7, startMinutes: 19 * 60 + 30, endMinutes: 21 * 60 + 30, institutionIndex: 1, studentName: "温书瑶")
        ]

        var sessions: [CourseSession] = []
        for week in 11...17 {
            guard let weekStart = ScheduleEngine.weekStart(forWeekNumber: week, semesterStartKey: termStartKey) else { continue }
            for template in templates {
                let date = ScheduleEngine.addDays(weekStart, template.weekday - 1)
                guard let period = ScheduleEngine.period(forStartMinutes: template.startMinutes, in: periods),
                      let student = studentByName[template.studentName] else { continue }
                let sampleRooms = ["A102", "B203", "C305"]
                let session = CourseSession(
                    batchID: UUID(),
                    date: ScheduleEngine.dateKey(from: date),
                    periodID: period.id,
                    startMinutes: template.startMinutes,
                    endMinutes: template.endMinutes,
                    institutionID: institutions[template.institutionIndex].id,
                    studentName: student.name,
                    roomName: sampleRooms[template.institutionIndex],
                    customPrice: nil,
                    studentID: student.id,
                    timetableID: timetable.id
                )
                sessions.append(session)
            }
        }

        return AppData(
            timetables: [timetable],
            activeTimetableID: timetable.id,
            periods: periods,
            institutions: institutions,
            students: students,
            sessions: sessions,
            isSampleData: true
        )
    }
}