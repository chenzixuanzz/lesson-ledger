import SwiftUI

struct WeekTimetableGrid: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    let weekStart: Date
    let weekNumber: Int
    let sessions: [CourseSession]
    let periods: [PeriodSlot]
    let institutions: [Institution]
    var onTapSession: (CourseSession) -> Void = { _ in }
    var onTapEmpty: (Date, PeriodSlot) -> Void = { _, _ in }

    private var isWide: Bool { sizeClass == .regular }
    private var rowHeight: CGFloat { isWide ? 88 : 78 }
    private var axisWidth: CGFloat { isWide ? 64 : 42 }
    private var dayDates: [Date] {
        (0..<7).map { ScheduleEngine.addDays(weekStart, $0) }
    }
    private let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]

    private var institutionMap: [UUID: Institution] {
        Dictionary(uniqueKeysWithValues: institutions.map { ($0.id, $0) })
    }

    var body: some View {
        VStack(spacing: 0) {
            headerRow

            ForEach(Array(periods.enumerated()), id: \.element.id) { index, period in
                Divider()
                    .background(Theme.line)

                HStack(spacing: 0) {
                    periodAxis(index: index + 1, period: period)
                        .frame(width: axisWidth)

                    ForEach(Array(dayDates.enumerated()), id: \.offset) { dayIndex, date in
                        if dayIndex > 0 {
                            Rectangle()
                                .fill(Theme.line)
                                .frame(width: 1)
                        }
                        cell(date: date, period: period)
                    }
                }
                .frame(height: rowHeight)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .shadow(color: Theme.shadow, radius: 10, x: 0, y: 4)
    }

    private var headerRow: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("第\(weekNumber)周")
                    .font(.system(size: isWide ? 12 : 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: axisWidth)

                ForEach(Array(dayDates.enumerated()), id: \.offset) { index, date in
                    dayHeader(date: date, name: weekdayNames[index])
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 8)
            .background(Theme.surfaceMuted.opacity(0.72))
        }
    }

    private func dayHeader(date: Date, name: String) -> some View {
        let isToday = ScheduleEngine.calendar.isDate(date, inSameDayAs: Date())
        return VStack(spacing: 1) {
            Text(name)
                .font(.system(size: isWide ? 13 : 11, weight: .bold))
                .foregroundStyle(isToday ? Theme.success : Theme.textPrimary)
            Text(ScheduleEngine.hyphenDate(date))
                .font(.system(size: isWide ? 11 : 9, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(isToday ? Theme.success : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
    }

    private func periodAxis(index: Int, period: PeriodSlot) -> some View {
        VStack(spacing: 2) {
            Text("\(index)")
                .font(.system(size: isWide ? 13 : 11, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Text(ScheduleEngine.timeText(minutes: period.startMinutes))
                .font(.system(size: isWide ? 10 : 8, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(ScheduleEngine.timeText(minutes: period.endMinutes))
                .font(.system(size: isWide ? 10 : 8, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
    }

    private func cell(date: Date, period: PeriodSlot) -> some View {
        let dateKey = ScheduleEngine.dateKey(from: date)
        let matches = sessions.filter { $0.date == dateKey && $0.periodID == period.id }
        return ZStack {
            Theme.surface
            if let session = matches.first {
                SessionTile(
                    session: session,
                    institution: session.institutionID.flatMap { institutionMap[$0] },
                    onTap: { onTapSession(session) }
                )
                .padding(3)
            } else {
                Button {
                    onTapEmpty(date, period)
                } label: {
                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("添加课程，\(ScheduleEngine.hyphenDate(date)) \(ScheduleEngine.timeText(minutes: period.startMinutes))")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SessionTile: View {
    let session: CourseSession
    let institution: Institution?
    let onTap: () -> Void

    private var color: Color {
        Theme.institutionColor(institution?.colorIndex ?? 0)
    }

    private var accessibilityText: String {
        var parts = [session.studentName, "\(ScheduleEngine.timeText(minutes: session.startMinutes))–\(ScheduleEngine.timeText(minutes: session.endMinutes))"]
        if let institution {
            parts.append(institution.name)
        }
        return parts.joined(separator: "，")
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 2) {
                Text(ScheduleEngine.timeText(minutes: session.startMinutes))
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
                    .opacity(0.92)
                Text(session.studentName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(color)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
    }
}
