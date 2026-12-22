import SwiftUI

struct WeekTimetableGrid: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    let weekStart: Date
    let weekNumber: Int
    let sessions: [CourseSession]
    let periods: [PeriodSlot]
    let institutions: [Institution]
    var showsPrice: Bool = false
    var priceFor: (CourseSession) -> Decimal = { _ in .zero }
    var onTapSession: (CourseSession) -> Void = { _ in }
    var onTapEmpty: (Date, PeriodSlot) -> Void = { _, _ in }
    var selectingSlots: Bool = false
    var selectedSlotKeys: Set<String> = []

    private var isWide: Bool { sizeClass == .regular }
    private var axisWidth: CGFloat { isWide ? 54 : 38 }
    private var headerHeight: CGFloat { isWide ? 46 : 40 }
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

            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)

            if periods.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Text("还没有可排课的时段")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surface)
            } else {
                ForEach(Array(periods.enumerated()), id: \.element.id) { index, period in
                    HStack(spacing: 0) {
                        periodAxis(period: period)
                            .frame(width: axisWidth)

                        ForEach(Array(dayDates.enumerated()), id: \.offset) { dayIndex, date in
                            if dayIndex > 0 {
                                Rectangle()
                                    .fill(Theme.gridColumnLine)
                                    .frame(width: 1)
                            }
                            cell(date: date, period: period)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if index < periods.count - 1 {
                        Rectangle()
                            .fill(Theme.gridLine)
                            .frame(height: 1)
                    }
                }
            }
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.06), radius: 14, x: 0, y: 6)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 0) {
            Image(systemName: "clock")
                .font(.system(size: isWide ? 12 : 10.5, weight: .semibold))
                .foregroundStyle(Theme.axisText.opacity(0.85))
                .frame(width: axisWidth, height: headerHeight)
                .background(Theme.gridHeader)

            ForEach(Array(dayDates.enumerated()), id: \.offset) { index, date in
                dayHeader(date: date, name: weekdayNames[index])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(height: headerHeight)
        .background(Theme.gridHeader)
    }

    private func dayHeader(date: Date, name: String) -> some View {
        let calendar = ScheduleEngine.calendar
        let isToday = calendar.isDate(date, inSameDayAs: Date())
        let weekday = calendar.component(.weekday, from: date)
        let isWeekend = weekday == 1 || weekday == 7
        let dayNumber = calendar.component(.day, from: date)

        return VStack(spacing: 1) {
            Text("周\(name)")
                .font(.system(size: isWide ? 11 : 9, weight: .bold))
                .foregroundStyle(isToday ? Theme.ink : (isWeekend ? Theme.accent : Theme.textSecondary))

            ZStack {
                if isToday {
                    Circle()
                        .fill(Theme.ink)
                        .frame(width: isWide ? 24 : 21, height: isWide ? 24 : 21)
                }
                Text("\(dayNumber)")
                    .font(.system(size: isWide ? 12 : 10.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isToday ? Color.white : Theme.textPrimary)
            }
            .frame(width: isWide ? 24 : 21, height: isWide ? 24 : 21)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Axis

    private func periodAxis(period: PeriodSlot) -> some View {
        VStack(spacing: 2) {
            Text(ScheduleEngine.timeText(minutes: period.startMinutes))
                .font(.system(size: isWide ? 11 : 8.8, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.axisText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(ScheduleEngine.timeText(minutes: period.endMinutes))
                .font(.system(size: isWide ? 9.5 : 7.8, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.axisText.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, isWide ? 10 : 7)
        .padding(.horizontal, 2)
        .background(Theme.gridAxis)
    }

    // MARK: - Cells

    private func cell(date: Date, period: PeriodSlot) -> some View {
        let dateKey = ScheduleEngine.dateKey(from: date)
        let slotKey = "\(dateKey)|\(period.id.uuidString)"
        let isSelectedSlot = selectedSlotKeys.contains(slotKey)
        let matches = sessions
            .filter { $0.date == dateKey && $0.periodID == period.id }
            .sorted { $0.startMinutes < $1.startMinutes }

        return ZStack {
            Theme.surface

            if let session = matches.first {
                let institution = session.institutionID.flatMap { institutionMap[$0] }
                SessionTile(
                    session: session,
                    roomName: roomText(session: session, institution: institution),
                    price: priceFor(session),
                    showsPrice: showsPrice,
                    tint: Theme.institutionTint(institution?.colorIndex ?? 0),
                    isWide: isWide,
                    onTap: { onTapSession(session) }
                )
                .padding(isWide ? 4 : 2.5)
            } else {
                Button {
                    onTapEmpty(date, period)
                } label: {
                    ZStack {
                        Rectangle()
                            .fill(isSelectedSlot ? Theme.ink.opacity(0.10) : Color.clear)

                        if selectingSlots {
                            RoundedRectangle(cornerRadius: isWide ? 12 : 9, style: .continuous)
                                .stroke(
                                    isSelectedSlot ? Theme.ink : Theme.accent.opacity(0.48),
                                    style: StrokeStyle(
                                        lineWidth: isSelectedSlot ? 2 : 1.2,
                                        dash: isSelectedSlot ? [] : [4, 3]
                                    )
                                )
                                .padding(isWide ? 5 : 3)

                            if isSelectedSlot {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: isWide ? 20 : 15, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                    .padding(isWide ? 10 : 6)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    selectingSlots
                    ? (isSelectedSlot ? "取消选择" : "选择") + "，\(ScheduleEngine.hyphenDate(date)) \(ScheduleEngine.timeText(minutes: period.startMinutes))"
                    : "添加课程，\(ScheduleEngine.hyphenDate(date)) \(ScheduleEngine.timeText(minutes: period.startMinutes))"
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func roomText(session: CourseSession, institution: Institution?) -> String {
        let raw = session.roomName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !raw.isEmpty { return raw }
        let instName = institution?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return instName.isEmpty ? "私教" : instName
    }
}

private struct SessionTile: View {
    let session: CourseSession
    let roomName: String
    let price: Decimal
    let showsPrice: Bool
    let tint: Theme.InstitutionTint
    let isWide: Bool
    let onTap: () -> Void

    private var studentLineLimit: Int {
        session.studentName.count > 4 ? 2 : 1
    }

    private var accessibilityText: String {
        var parts = [
            "\(ScheduleEngine.timeText(minutes: session.startMinutes))–\(ScheduleEngine.timeText(minutes: session.endMinutes))",
            roomName,
            session.studentName
        ]
        if showsPrice {
            parts.append(ScheduleEngine.yuanText(price))
        }
        return parts.joined(separator: "，")
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: isWide ? 2.5 : 1.5) {
                Text(ScheduleEngine.timeText(minutes: session.startMinutes))
                    .font(.system(size: isWide ? 12.5 : 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .opacity(0.74)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text(roomName)
                    .font(.system(size: isWide ? 12 : 9.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.58)

                Text(session.studentName)
                    .font(.system(size: isWide ? 14.5 : 11.3, weight: .heavy))
                    .lineLimit(studentLineLimit)
                    .minimumScaleFactor(0.65)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if showsPrice {
                    Text(ScheduleEngine.yuanText(price))
                        .font(.system(size: isWide ? 12 : 9.8, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .foregroundStyle(tint.text)
            .padding(.leading, isWide ? 9 : 6)
            .padding(.trailing, isWide ? 5 : 3)
            .padding(.vertical, isWide ? 5 : 2.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: isWide ? 11 : 8, style: .continuous)
                    .fill(tint.fill)
            )
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(tint.stroke)
                    .frame(width: isWide ? 3.5 : 2.8)
            }
            .clipShape(RoundedRectangle(cornerRadius: isWide ? 11 : 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
    }
}