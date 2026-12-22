import SwiftUI

struct WeekTimetableGrid: View {
    let weekStart: Date
    let weekNumber: Int
    let sessions: [CourseSession]
    let periods: [PeriodSlot]
    let institutions: [Institution]
    let students: [Student]
    let showsPrices: Bool
    let isWide: Bool
    let onTapSession: (CourseSession) -> Void
    let onTapEmpty: (Date, PeriodSlot) -> Void

    private var weekDays: [Date] {
        ScheduleEngine.weekDays(forWeekStart: weekStart)
    }

    private var institutionLookup: [UUID: Institution] {
        var lookup: [UUID: Institution] = [:]
        for institution in institutions {
            lookup[institution.id] = institution
        }
        return lookup
    }

    private var sessionLookup: [String: CourseSession] {
        var lookup: [String: CourseSession] = [:]
        for session in sessions {
            lookup[cellKey(dateKey: session.date, periodID: session.periodID)] = session
        }
        return lookup
    }

    private var columnGap: CGFloat { isWide ? 6 : 4 }
    private var leftWidth: CGFloat { isWide ? 54 : 38 }
    private var rowHeight: CGFloat { isWide ? 112 : 82 }
    private var tileCorner: CGFloat { isWide ? 12 : 10 }

    private var studentLookup: [UUID: Student] {
        var lookup: [UUID: Student] = [:]
        for student in students {
            lookup[student.id] = student
        }
        return lookup
    }

    private func cellKey(dateKey: String, periodID: UUID) -> String {
        "\(dateKey)|\(periodID.uuidString)"
    }

    private func price(for session: CourseSession) -> Decimal {
        if let customPrice = session.customPrice {
            return customPrice
        }
        if let studentID = session.studentID, let student = studentLookup[studentID] {
            return student.pricePerLesson
        }
        return institutionLookup[session.institutionID]?.pricePerLesson ?? .zero
    }

    var body: some View {
        let todayKey = ScheduleEngine.dateKey(from: Date())
        let lookup = sessionLookup
        let instLookup = institutionLookup
        let days = weekDays

        return VStack(spacing: 0) {
            headerRow(days: days, todayKey: todayKey)

            ForEach(Array(periods.enumerated()), id: \.element.id) { index, period in
                HStack(alignment: .top, spacing: columnGap) {
                    periodAxis(index: index, period: period)

                    ForEach(0..<7, id: \.self) { dayIndex in
                        let day = days[dayIndex]
                        let key = ScheduleEngine.dateKey(from: day)
                        let session = lookup[cellKey(dateKey: key, periodID: period.id)]

                        Button {
                            if let session {
                                onTapSession(session)
                            } else {
                                onTapEmpty(day, period)
                            }
                        } label: {
                            ZStack(alignment: .topLeading) {
                                RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                                    .fill(Theme.paper)

                                if let session,
                                   let institution = instLookup[session.institutionID] {
                                    SessionTile(
                                        session: session,
                                        institution: institution,
                                        price: price(for: session),
                                        showsPrice: showsPrices,
                                        isWide: isWide
                                    )
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: rowHeight)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(accessibilityLabel(for: session, day: day, period: period))
                    }
                }
                .padding(.top, index == 0 ? 4 : 3)
            }
        }
        .padding(isWide ? 12 : 8)
        .cardSurface(cornerRadius: 24)
    }

    private func headerRow(days: [Date], todayKey: String) -> some View {
        HStack(spacing: columnGap) {
            VStack(spacing: 0) {
                Text("第")
                    .font(.system(size: 9, weight: .medium))
                Text("\(weekNumber)")
                    .font(.system(size: isWide ? 22 : 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("周")
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(Theme.ink)
            .frame(width: leftWidth)
            .padding(.bottom, isWide ? 8 : 6)

            ForEach(0..<7, id: \.self) { index in
                let day = days[index]
                let key = ScheduleEngine.dateKey(from: day)
                let isToday = key == todayKey
                VStack(spacing: 3) {
                    Text(ScheduleEngine.weekdayName(index + 1))
                        .font(.system(size: isWide ? 13 : 11, weight: .semibold))
                        .foregroundStyle(isToday ? Theme.accent : Theme.textPrimary)
                    Text(isToday ? "今天" : ScheduleEngine.hyphenDate(day))
                        .font(.system(size: isWide ? 12 : 10, weight: isToday ? .bold : .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isToday ? Theme.accent : Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, isWide ? 8 : 6)
            }
        }
    }

    private func periodAxis(index: Int, period: PeriodSlot) -> some View {
        VStack(spacing: 2) {
            Text("\(index + 1)")
                .font(.system(size: isWide ? 12 : 10, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(ScheduleEngine.timeText(minutes: period.startMinutes))
                .font(.system(size: isWide ? 11 : 9, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            Text(ScheduleEngine.timeText(minutes: period.endMinutes))
                .font(.system(size: isWide ? 11 : 9, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(width: leftWidth)
        .padding(.top, isWide ? 18 : 12)
    }

    private func accessibilityLabel(for session: CourseSession?, day: Date, period: PeriodSlot) -> String {
        let dayText = "\(ScheduleEngine.dayTitle(day)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: day)))"
        if let session {
            let institutionName = institutionLookup[session.institutionID]?.name ?? "未设置机构"
            let priceText = showsPrices ? "，\(ScheduleEngine.currency(price(for: session)))" : ""
            return "\(dayText) \(ScheduleEngine.timeText(minutes: session.startMinutes)) \(session.studentName)，\(institutionName)\(priceText)"
        }
        return "\(dayText) 第\(ScheduleEngine.timeText(minutes: period.startMinutes))时段，暂无课程，点击添加"
    }
}

struct SessionTile: View {
    let session: CourseSession
    let institution: Institution
    let price: Decimal
    let showsPrice: Bool
    let isWide: Bool

    var body: some View {
        let color = Theme.institutionColor(institution.colorIndex)
        let corner: CGFloat = isWide ? 12 : 10

        return VStack(spacing: 0) {
            Text(ScheduleEngine.timeText(minutes: session.startMinutes))
                .font(.system(size: isWide ? 12 : 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, isWide ? 6 : 4)
                .background(Color.black.opacity(0.15))

            Spacer(minLength: 2)

            Text(session.studentName)
                .font(.system(size: isWide ? 16 : 12, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.66)
                .padding(.horizontal, 3)

            Spacer(minLength: 2)

            if showsPrice {
                Text(ScheduleEngine.currency(price))
                    .font(.system(size: isWide ? 11 : 9, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.86))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .padding(.horizontal, 2)
                    .padding(.bottom, isWide ? 8 : 5)
            } else {
                Color.clear
                    .frame(height: isWide ? 8 : 5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(color)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}