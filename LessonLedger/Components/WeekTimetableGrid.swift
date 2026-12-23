import SwiftUI

struct WeekTimetableGrid: View {
    @Environment(\.horizontalSizeClass) private var sizeClass

    let weekStart: Date
    let weekNumber: Int
    let sessions: [CourseSession]
    let periods: [PeriodSlot]
    let institutions: [Institution]
    let students: [Student]
    var showsPrice: Bool = false
    var priceFor: (CourseSession) -> Decimal = { _ in .zero }
    var onTapSession: (CourseSession) -> Void = { _ in }
    var onTapEmpty: (Date, PeriodSlot) -> Void = { _, _ in }
    var selectingSlots: Bool = false
    var selectedSlotKeys: Set<String> = []
    var reschedulingSessionID: UUID? = nil
    var onSwipeWeek: (Int) -> Void = { _ in }

    /// 左右滑动时的位移守卫：手指横移超过阈值就记一次“正在滑动”，
    /// 防止快速滑动被误判成点击空格弹出添加课程菜单。
    @State private var didDrag = false

    private var isWide: Bool { sizeClass == .regular }
    private var axisWidth: CGFloat { isWide ? 58 : 40 }
    private var headerHeight: CGFloat { isWide ? 58 : 52 }
    private var cardCorner: CGFloat { isWide ? 18 : 13 }
    private var groupSpacing: CGFloat { isWide ? 12 : 8 }
    private var columnSpacing: CGFloat { isWide ? 8 : 6 }
    private var tileCorner: CGFloat { isWide ? 12 : 9 }

    private var dayDates: [Date] {
        (0..<7).map { ScheduleEngine.addDays(weekStart, $0) }
    }
    private let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]

    private var institutionMap: [UUID: Institution] {
        Dictionary(uniqueKeysWithValues: institutions.map { ($0.id, $0) })
    }

    private var studentMap: [UUID: Student] {
        Dictionary(uniqueKeysWithValues: students.map { ($0.id, $0) })
    }

    private var periodGroups: [[PeriodSlot]] {
        guard !periods.isEmpty else { return [] }
        var result: [[PeriodSlot]] = []
        var index = 0
        while index < periods.count {
            let end = min(index + 2, periods.count)
            result.append(Array(periods[index..<end]))
            index += 2
        }
        return result
    }

    private var dayKeys: [String] {
        dayDates.map { ScheduleEngine.dateKey(from: $0) }
    }

    private var dailyTotals: [Decimal] {
        let keys = dayKeys
        var totals = Array(repeating: Decimal.zero, count: 7)
        for session in sessions {
            if let index = keys.firstIndex(of: session.date) {
                totals[index] += priceFor(session)
            }
        }
        return totals
    }

    private var dailyLessonCounts: [Int] {
        let keys = dayKeys
        var counts = Array(repeating: 0, count: 7)
        for session in sessions {
            if let index = keys.firstIndex(of: session.date) {
                counts[index] += 1
            }
        }
        return counts
    }

    private var weekTotalAmount: Decimal {
        dailyTotals.reduce(Decimal.zero) { $0 + $1 }
    }

    var body: some View {
        VStack(spacing: groupSpacing) {
            headerRow

            if periods.isEmpty {
                emptyPeriodsCard
            } else {
                ForEach(periodGroups.indices, id: \.self) { groupIndex in
                    periodGroupView(periodGroups[groupIndex])
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            if showsPrice {
                dailyTotalsStrip
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(weekSwipeGesture)
    }

    /// 左右滑动切换周：横移超过阈值先置“正在滑动”，结束后再按方向回调。
    private var weekSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                if abs(value.translation.width) > 16 {
                    didDrag = true
                }
            }
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                let isSwipe = abs(horizontal) > 55 && abs(horizontal) > abs(vertical) * 1.4
                if isSwipe {
                    onSwipeWeek(horizontal < 0 ? 1 : -1)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    didDrag = false
                }
            }
    }

    // MARK: - Daily & Weekly Totals

    private var dailyTotalsStrip: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text("本周合计")
                    .font(.system(size: isWide ? 10.5 : 8.8, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(ScheduleEngine.yuanText(weekTotalAmount))
                    .font(.system(size: isWide ? 13.5 : 11.2, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }
            .padding(.horizontal, isWide ? 10 : 6)
            .frame(width: isWide ? 78 : 62, alignment: .leading)
            .frame(maxHeight: .infinity)

            Rectangle()
                .fill(Theme.gridColumnLine)
                .frame(width: 1)

            ForEach(0..<7, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(Theme.gridColumnLine.opacity(0.55))
                        .frame(width: 1)
                        .padding(.vertical, 7)
                }
                dayTotalCell(index: index)
            }
        }
        .frame(height: isWide ? 48 : 40)
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.04), radius: 7, x: 0, y: 3)
    }

    private func dayTotalCell(index: Int) -> some View {
        let hasLessons = dailyLessonCounts[index] > 0
        let isToday = ScheduleEngine.calendar.isDate(dayDates[index], inSameDayAs: Date())
        return VStack(spacing: 1) {
            Text("周\(weekdayNames[index])")
                .font(.system(size: isWide ? 9.8 : 8, weight: .semibold))
                .foregroundStyle(isToday ? Theme.today : Theme.textSecondary)
                .lineLimit(1)

            if hasLessons {
                Text(ScheduleEngine.yuanText(dailyTotals[index]))
                    .font(.system(size: isWide ? 11.8 : 9.6, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.52)
                    .padding(.horizontal, 1)
            } else {
                Text("—")
                    .font(.system(size: isWide ? 11.8 : 9.6, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary.opacity(0.5))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: columnSpacing) {
            weekBadgeCard
                .frame(width: axisWidth, height: headerHeight)

            dayHeaderCard
                .frame(maxWidth: .infinity)
                .frame(height: headerHeight)
        }
    }

    private var weekBadgeCard: some View {
        VStack(spacing: 0) {
            Text("第")
                .font(.system(size: isWide ? 10 : 9, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text("\(weekNumber)")
                .font(.system(size: isWide ? 22 : 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("周")
                .font(.system(size: isWide ? 10 : 9, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.04), radius: 7, x: 0, y: 3)
    }

    private var dayHeaderCard: some View {
        HStack(spacing: 0) {
            ForEach(Array(dayDates.enumerated()), id: \.offset) { index, date in
                dayHeader(date: date, name: weekdayNames[index])
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.04), radius: 7, x: 0, y: 3)
    }

    private func dayHeader(date: Date, name: String) -> some View {
        let calendar = ScheduleEngine.calendar
        let isToday = calendar.isDate(date, inSameDayAs: Date())
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)

        return VStack(spacing: 1) {
            Text("周\(name)")
                .font(.system(size: isWide ? 12.5 : 11, weight: .bold))
                .foregroundStyle(isToday ? Theme.today : Theme.textSecondary)
                .lineLimit(1)

            Text(String(format: "%02d-%02d", month, day))
                .font(.system(size: isWide ? 12.5 : 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isToday ? Theme.today : Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Text(isToday ? "今天" : " ")
                .font(.system(size: isWide ? 9.5 : 8.5, weight: .bold))
                .foregroundStyle(Theme.today)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Period Groups

    private var emptyPeriodsCard: some View {
        VStack(spacing: 6) {
            Image(systemName: "clock")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            Text("还没有可排课的时段")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("请到课表设置里添加每天的时段")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
    }

    private func periodGroupView(_ group: [PeriodSlot]) -> some View {
        let startIndex = groupStartIndex(group)
        return HStack(spacing: columnSpacing) {
            axisCard(for: group, startIndex: startIndex)
                .frame(width: axisWidth)
                .frame(maxHeight: .infinity)

            cellsCard(for: group)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func groupStartIndex(_ group: [PeriodSlot]) -> Int {
        guard let first = group.first,
              let index = periods.firstIndex(where: { $0.id == first.id }) else { return 0 }
        return index
    }

    private func axisCard(for group: [PeriodSlot], startIndex: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(group.enumerated()), id: \.element.id) { offset, period in
                periodAxis(period: period, number: startIndex + offset + 1)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.04), radius: 7, x: 0, y: 3)
    }

    private func cellsCard(for group: [PeriodSlot]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(group.enumerated()), id: \.element.id) { offset, period in
                HStack(spacing: 0) {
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

                if offset < group.count - 1 {
                    Rectangle()
                        .fill(Theme.gridRowLine)
                        .frame(height: 1)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .fill(Theme.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: cardCorner, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cardCorner, style: .continuous)
                .stroke(Theme.line.opacity(0.6), lineWidth: 1)
        )
        .shadow(color: Theme.ink.opacity(0.04), radius: 7, x: 0, y: 3)
    }

    private func periodAxis(period: PeriodSlot, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(number)")
                .font(.system(size: isWide ? 11 : 9, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.axisText)
                .monospacedDigit()

            Text(ScheduleEngine.timeText(minutes: period.startMinutes))
                .font(.system(size: isWide ? 12 : 10.5, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.68)

            Text(ScheduleEngine.timeText(minutes: period.endMinutes))
                .font(.system(size: isWide ? 11 : 9.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary.opacity(0.72))
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.leading, isWide ? 11 : 6)
        .padding(.vertical, 4)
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
                let isRescheduleOrigin = selectingSlots && session.id == reschedulingSessionID
                SessionTile(
                    session: session,
                    roomName: roomText(session: session, institution: institution),
                    price: priceFor(session),
                    showsPrice: showsPrice,
                    tint: tileTint(for: session, institution: institution),
                    isWide: isWide,
                    onTap: {
                        guard !didDrag else { return }
                        onTapSession(session)
                    }
                )
                .padding(.horizontal, isWide ? 4 : 2)
                .padding(.vertical, isWide ? 4 : 3)
                .overlay {
                    if isRescheduleOrigin {
                        RoundedRectangle(cornerRadius: tileCorner, style: .continuous)
                            .stroke(
                                Theme.accent,
                                style: StrokeStyle(lineWidth: 2, dash: [5, 3])
                            )
                            .padding(2)
                            .allowsHitTesting(false)
                    }
                }
            } else {
                Button {
                    guard !didDrag else { return }
                    onTapEmpty(date, period)
                } label: {
                    ZStack {
                        Rectangle()
                            .fill(isSelectedSlot ? Theme.ink.opacity(0.10) : Color.clear)

                        if selectingSlots {
                            RoundedRectangle(cornerRadius: isWide ? 12 : 9, style: .continuous)
                                .stroke(
                                    isSelectedSlot ? Theme.ink : Theme.accent.opacity(0.55),
                                    style: StrokeStyle(
                                        lineWidth: isSelectedSlot ? 2 : 1.3,
                                        dash: isSelectedSlot ? [] : [4, 3]
                                    )
                                )
                                .padding(isWide ? 5 : 3.5)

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

    private func tileTint(for session: CourseSession, institution: Institution?) -> Theme.InstitutionTint {
        if let studentID = session.studentID,
           let student = studentMap[studentID],
           let colorIndex = student.colorIndex {
            return Theme.institutionTint(colorIndex)
        }
        if let institution {
            return Theme.institutionTint(institution.colorIndex)
        }
        let trimmedName = session.studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmedName.isEmpty ? session.id.uuidString : trimmedName
        return Theme.institutionTint(Theme.stableColorIndex(for: key))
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

    private var timeText: String {
        "\(ScheduleEngine.timeText(minutes: session.startMinutes))–\(ScheduleEngine.timeText(minutes: session.endMinutes))"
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
            VStack(spacing: 0) {
                Text(timeText)
                    .font(.system(size: isWide ? 11 : 8.4, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .padding(.top, isWide ? 5 : 3.4)
                    .padding(.bottom, isWide ? 3.4 : 2.2)
                    .background(Theme.tileTimeHeader)

                VStack(spacing: isWide ? 2.5 : 1.2) {
                    Text(roomName)
                        .font(.system(size: isWide ? 11.5 : 8.3, weight: .semibold))
                        .foregroundStyle(tint.text.opacity(0.90))
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)

                    Text(session.studentName)
                        .font(.system(size: isWide ? 14.5 : 11.8, weight: .heavy))
                        .foregroundStyle(tint.text)
                        .lineLimit(studentLineLimit)
                        .minimumScaleFactor(0.60)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if showsPrice {
                        Text(ScheduleEngine.yuanText(price))
                            .font(.system(size: isWide ? 11.5 : 9.2, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(tint.text.opacity(0.95))
                            .lineLimit(1)
                            .minimumScaleFactor(0.60)
                    }
                }
                .padding(.horizontal, isWide ? 5 : 2.2)
                .padding(.vertical, isWide ? 5 : 3.2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: isWide ? 12 : 9, style: .continuous)
                    .fill(tint.fill)
            )
            .clipShape(RoundedRectangle(cornerRadius: isWide ? 12 : 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: isWide ? 12 : 9, style: .continuous)
                    .stroke(Color.white.opacity(0.16), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText)
    }
}