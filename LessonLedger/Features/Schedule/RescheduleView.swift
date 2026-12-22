import SwiftUI

struct RescheduleView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession
    let onMoved: (Date) -> Void

    @State private var selectedDate: Date
    @State private var startTime: Date
    @State private var showError = false
    @State private var errorMessage = ""

    init(session: CourseSession, onMoved: @escaping (Date) -> Void) {
        self.session = session
        self.onMoved = onMoved
        let baseDate = ScheduleEngine.date(fromKey: session.date) ?? Date()
        _selectedDate = State(initialValue: ScheduleEngine.startOfDay(baseDate))
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: session.startMinutes))
    }

    private var durationMinutes: Int {
        max(30, session.endMinutes - session.startMinutes)
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        min(23 * 60 + 59, startMinutes + durationMinutes)
    }

    private var newDateKey: String {
        ScheduleEngine.dateKey(from: selectedDate)
    }

    private var timetable: Timetable {
        if let timetableID = session.timetableID,
           let found = store.data.timetables.first(where: { $0.id == timetableID }) {
            return found
        }
        return store.data.activeTimetable
    }

    private var dateRange: ClosedRange<Date> {
        let start = ScheduleEngine.date(fromKey: timetable.startDate)
            ?? ScheduleEngine.startOfDay(selectedDate)
        let end = ScheduleEngine.date(fromKey: timetable.endDate)
            ?? ScheduleEngine.addDays(start, 6 * max(1, timetable.totalWeeks) - 1)
        if start <= end {
            return start...end
        }
        return start...start
    }

    private var targetPeriod: (index: Int, period: PeriodSlot)? {
        guard let index = ScheduleEngine.periodIndex(
            forStartMinutes: startMinutes,
            in: store.data.periods
        ) else { return nil }
        return (index, store.data.periods[index])
    }

    private var conflict: CourseSession? {
        guard let period = targetPeriod?.period else { return nil }
        return store.conflictingSession(
            date: newDateKey,
            periodID: period.id,
            excluding: session.id
        )
    }

    private var hasChanged: Bool {
        guard let period = targetPeriod?.period else { return false }
        return newDateKey != session.date
            || startMinutes != session.startMinutes
            || endMinutes != session.endMinutes
            || period.id != session.periodID
    }

    private var canSubmit: Bool {
        endMinutes > startMinutes && hasChanged && conflict == nil && targetPeriod != nil
    }

    private var institutionName: String {
        guard let institutionID = session.institutionID else { return "独立学生（家长直接结算）" }
        return store.institution(for: institutionID)?.name ?? "未知机构"
    }

    private var roomText: String {
        let trimmed = session.roomName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty { return trimmed }
        return session.institutionID == nil ? "私教" : institutionName
    }

    private var originalDate: Date {
        ScheduleEngine.date(fromKey: session.date) ?? selectedDate
    }

    private var originalDateTitle: String {
        "\(ScheduleEngine.dayTitle(originalDate)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: originalDate)))"
    }

    private var originalTimeText: String {
        "\(ScheduleEngine.timeText(minutes: session.startMinutes))–\(ScheduleEngine.timeText(minutes: session.endMinutes))"
    }

    private var newDateTitle: String {
        "\(ScheduleEngine.dayTitle(selectedDate)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: selectedDate)))"
    }

    private var newTimeText: String {
        "\(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "只调这一节时间",
                        subtitle: "迟到推迟 20 分钟、临时换时间补课都行：只改这一节，其他周的固定课不受影响，原时间会自动空出来。"
                    ) {
                        dismiss()
                    }

                    originalCard
                    newTimeCard
                    previewCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 112)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
        .alert("无法调课", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Sections

    private var originalCard: some View {
        FormCard("这一节原来的时间") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(session.studentName)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 6)
                Text(institutionName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            VStack(alignment: .leading, spacing: 6) {
                infoRow(label: "原时间", value: "\(originalDateTitle) \(originalTimeText)")
                infoRow(label: "教室名", value: roomText)
                infoRow(label: "当前课表", value: timetable.name)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.paper)
            )

            Text("只调这一节时，学生、机构、教室名和课时费都不变，其他周的固定课也不受影响；课时费会按调课后的日期归属到对应的发薪周期。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var newTimeCard: some View {
        FormCard("调到新时间") {
            HStack {
                FieldLabel("新日期")
                Spacer()
                DatePicker(
                    "新日期",
                    selection: $selectedDate,
                    in: dateRange,
                    displayedComponents: .date
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            Divider()
                .overlay(Theme.line)

            HStack {
                FieldLabel("开始时间")
                Spacer()
                DatePicker(
                    "开始时间",
                    selection: $startTime,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            HStack(spacing: 8) {
                quickShiftButton(title: "提前 20 分钟", delta: -20)
                quickShiftButton(title: "推迟 20 分钟", delta: 20)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                FieldLabel("结束时间（自动）")
                Spacer()
                Text(ScheduleEngine.timeText(minutes: endMinutes))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text("· \(ScheduleEngine.durationText(startMinutes: startMinutes, endMinutes: endMinutes))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            Text("结束时间默认保持原课时长（\(ScheduleEngine.durationText(startMinutes: session.startMinutes, endMinutes: session.endMinutes))），选好新的开始时间会自动计算；也可以直接点「推迟 20 分钟 / 提前 20 分钟」。如需改时长或改价，请到「编辑课程详情」。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let targetPeriod {
                Text("将排入第\(targetPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: targetPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: targetPeriod.period.endMinutes))），课表格会显示新时间 \(newTimeText)。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("当前课表还没有可用时段，请先到课表设置里配置每天的时段。")
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var previewCard: some View {
        if !hasChanged {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("还没有改动。请选择新的日期或开始时间，原时间 \(originalDateTitle) \(originalTimeText) 会自动空出来。")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
        } else if let conflict {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                VStack(alignment: .leading, spacing: 4) {
                    Text("这个时间已经有课")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(newDateTitle) 第\((targetPeriod?.index ?? 0) + 1)节已有「\(conflict.studentName)」，请换一个日期或时间。")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.dangerSoft)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.danger.opacity(0.25), lineWidth: 1)
            )
        } else if let targetPeriod {
            VStack(alignment: .leading, spacing: 9) {
                Text("调课后的新时间")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)

                Text("\(newDateTitle) · \(newTimeText)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text("「\(session.studentName)」 → 第\(targetPeriod.index + 1)节 · \(institutionName) · \(roomText)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)
                    .fixedSize(horizontal: false, vertical: true)

                Text("原时间 \(originalDateTitle) \(originalTimeText) 会空出来，可以继续排其他学生。")
                    .font(.caption)
                    .foregroundStyle(Theme.onInkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Theme.ink)
            )
        }
    }

    private func quickShiftButton(title: String, delta: Int) -> some View {
        Button {
            shiftStart(by: delta)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.paper)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Theme.line, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func shiftStart(by delta: Int) {
        let latest = max(0, 23 * 60 + 59 - durationMinutes)
        let target = max(0, min(latest, startMinutes + delta))
        startTime = ScheduleEngine.dateForTime(minutes: target)
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            PrimaryActionButton(
                title: hasChanged ? "确认只改这一节时间" : "请选择新的日期或时间",
                isEnabled: canSubmit,
                action: submit
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(Theme.paper)
    }

    // MARK: - Actions

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func submit() {
        guard let targetPeriod else {
            fail("当前课表还没有可用时段，无法调课。")
            return
        }
        guard endMinutes > startMinutes else {
            fail("结束时间要晚于开始时间。")
            return
        }
        guard hasChanged else {
            fail("还没有改动，请选择新的日期或开始时间。")
            return
        }
        if let conflict {
            fail("\(newDateTitle) 第\(targetPeriod.index + 1)节已有「\(conflict.studentName)」，请换一个日期或时间。")
            return
        }

        var updated = session
        updated.date = newDateKey
        updated.periodID = targetPeriod.period.id
        updated.startMinutes = startMinutes
        updated.endMinutes = endMinutes
        store.saveSession(updated)
        let movedDate = selectedDate
        onMoved(movedDate)
        dismiss()
    }
}