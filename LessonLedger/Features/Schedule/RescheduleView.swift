import SwiftUI

private struct RescheduleDurationOption: Identifiable {
    let minutes: Int
    let title: String
    var id: Int { minutes }
}

private enum RescheduleTimeEdit: String, Identifiable {
    case start, end
    var id: String { rawValue }
}

struct RescheduleView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession
    let onMoved: (Date) -> Void

    @State private var selectedDate: Date
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var shiftMinutesText: String = "20"
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var editingTime: RescheduleTimeEdit?
    @FocusState private var shiftFieldFocused: Bool

    init(
        session: CourseSession,
        initialDate: Date? = nil,
        initialPeriod: PeriodSlot? = nil,
        onMoved: @escaping (Date) -> Void
    ) {
        self.session = session
        self.onMoved = onMoved
        let baseDate = initialDate
            ?? ScheduleEngine.date(fromKey: session.date)
            ?? Date()
        let startMinutes = initialPeriod?.startMinutes ?? session.startMinutes
        let originalDuration = max(30, session.endMinutes - session.startMinutes)
        let endMinutes = initialPeriod != nil
            ? startMinutes + originalDuration
            : session.endMinutes
        _selectedDate = State(initialValue: ScheduleEngine.startOfDay(baseDate))
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: startMinutes))
        _endTime = State(initialValue: ScheduleEngine.dateForTime(minutes: endMinutes))
    }

    private var originalDurationMinutes: Int {
        max(30, session.endMinutes - session.startMinutes)
    }

    private var durationChoices: [RescheduleDurationOption] {
        var values = [60, 90, 120]
        if !values.contains(originalDurationMinutes) {
            values.append(originalDurationMinutes)
        }
        return values.sorted().map { minutes in
            let title: String
            switch minutes {
            case 60:
                title = "一小时"
            case 90:
                title = "一个半小时"
            case 120:
                title = "两小时"
            default:
                title = "原时长 \(ScheduleEngine.durationText(startMinutes: 0, endMinutes: minutes))"
            }
            return RescheduleDurationOption(minutes: minutes, title: title)
        }
    }

    private var durationColumns: [GridItem] {
        let count = durationChoices.count > 3 ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 8), count: count)
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        ScheduleEngine.minutesFromTime(endTime)
    }

    private var durationMinutes: Int {
        max(0, endMinutes - startMinutes)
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

    private var timeFitsInDay: Bool {
        endMinutes <= 23 * 60 + 59
    }

    private var durationTooShort: Bool {
        durationMinutes < 30
    }

    private var canSubmit: Bool {
        timeFitsInDay && !durationTooShort && endMinutes > startMinutes && hasChanged && conflict == nil && targetPeriod != nil
    }

    private var shiftMinutes: Int? {
        let trimmed = shiftMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed), (1...600).contains(value) else { return nil }
        return value
    }

    private var originalPrice: Decimal {
        store.price(for: session)
    }

    private var previewPrice: Decimal {
        if let customPrice = session.customPrice { return customPrice }
        return ScheduleEngine.sessionPrice(
            hourlyRate: store.hourlyRate(for: session),
            startMinutes: startMinutes,
            endMinutes: endMinutes
        )
    }

    private var priceChanged: Bool {
        previewPrice != originalPrice
    }

    private var previewPriceText: String {
        if session.customPrice != nil {
            return "固定价 \(ScheduleEngine.currency(originalPrice))（不变）"
        }
        if priceChanged {
            return "\(ScheduleEngine.currency(originalPrice)) → \(ScheduleEngine.currency(previewPrice))（按新时长折算）"
        }
        return "\(ScheduleEngine.currency(previewPrice))（不变）"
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
                        title: "调课 · 具体时间",
                        subtitle: "已按你选的格子带入日期和时间；改开始时间时结束时间会自动跟随，也可以直接改结束时间（时长和费用会按新时长折算）；只改这一节，原时间会自动空出来。"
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
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            bottomBar
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    shiftFieldFocused = false
                }
            }
        }
        .alert("无法调课", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .sheet(item: $editingTime) { kind in
            TimeEditSheet(
                title: kind == .start ? "开始时间" : "结束时间",
                initial: kind == .start ? startTime : endTime
            ) { newValue in
                if kind == .start {
                    startTime = newValue
                } else {
                    endTime = newValue
                }
            }
        }
        .onChange(of: startTime) { oldValue, newValue in
            let delta = newValue.timeIntervalSince(oldValue)
            guard delta != 0 else { return }
            var newEnd = endTime.addingTimeInterval(delta)
            let endMin = ScheduleEngine.minutesFromTime(newEnd)
            let clamped = max(0, min(23 * 60 + 59, endMin))
            if clamped != endMin {
                newEnd = ScheduleEngine.dateForTime(minutes: clamped)
            }
            endTime = newEnd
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

            Text("调课时学生、机构、教室名都不变，其他周的固定课不受影响。只改时间且时长不变时，课时费不变；如果改了时长，会按每小时单价重新折算这一节的费用（本节单独固定价除外）；课时费按新日期归属到对应发薪周期。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var newTimeCard: some View {
        FormCard("具体时间：几小时、几点到几点") {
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

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("课程时长")
                LazyVGrid(columns: durationColumns, spacing: 8) {
                    ForEach(durationChoices) { choice in
                        SelectionPill(
                            title: choice.title,
                            isSelected: durationMinutes == choice.minutes
                        ) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                endTime = ScheduleEngine.dateForTime(
                                    minutes: min(23 * 60 + 59, startMinutes + choice.minutes)
                                )
                            }
                        }
                    }
                }
                Text("默认带入原课时长（\(ScheduleEngine.durationText(startMinutes: session.startMinutes, endMinutes: session.endMinutes))）；点选会按「开始时间 + 时长」更新结束时间。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
                .overlay(Theme.line)

            shiftControlPanel

            HStack(spacing: 8) {
                timeBox(
                    label: "开始",
                    time: ScheduleEngine.timeText(minutes: startMinutes),
                    highlighted: false
                ) {
                    editingTime = .start
                }
                Image(systemName: "arrow.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accent)
                timeBox(
                    label: "结束",
                    time: ScheduleEngine.timeText(minutes: endMinutes),
                    highlighted: true
                ) {
                    editingTime = .end
                }
            }

            Text("点击下面「开始」或「结束」大按钮即可修改时间；改开始时间，结束时间会自动跟着移动、时长不变、课时费不变；直接改结束时间（比如迟到半小时但按原时间下课），时长和费用会按新时长重新折算。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            priceSummaryRow

            if !timeFitsInDay {
                Text("结束时间超过 23:59，请把开始或结束时间往前提。")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if durationTooShort {
                Text("结束时间必须比开始时间晚至少 30 分钟。")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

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

    private var shiftControlPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                FieldLabel("提前 / 推迟多久")
                Spacer()
                Text("可自由输入分钟数")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }

            HStack(spacing: 8) {
                shiftButton(title: "提前", icon: "arrow.left", delta: -(shiftMinutes ?? 0))

                HStack(spacing: 4) {
                    TextField("20", text: $shiftMinutesText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .focused($shiftFieldFocused)
                        .frame(width: 46)
                    Text("分钟")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.horizontal, 10)
                .frame(height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(shiftMinutes == nil ? Theme.danger.opacity(0.7) : Theme.line, lineWidth: 1)
                )

                shiftButton(title: "推迟", icon: "arrow.right", delta: shiftMinutes ?? 0)
            }

            HStack(spacing: 6) {
                Text("快捷")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)

                ForEach([10, 15, 20, 30], id: \.self) { value in
                    Button {
                        shiftFieldFocused = false
                        shiftMinutesText = "\(value)"
                    } label: {
                        Text("\(value)分钟")
                            .font(.caption2.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(shiftMinutes == value ? Color.white : Theme.textSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(shiftMinutes == value ? Theme.ink : Theme.surface)
                            )
                            .overlay(
                                Capsule().stroke(shiftMinutes == value ? Color.clear : Theme.line, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }

            if shiftMinutes == nil {
                Text("请输入 1–600 的整数分钟，例如 15、35、60。")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
            } else {
                Text("输入任意分钟数，再点「提前」或「推迟」；开始和结束时间会一起移动。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Theme.paper)
        )
    }

    private var priceSummaryRow: some View {
        HStack(alignment: .center, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(priceChanged ? Theme.accent.opacity(0.16) : Theme.surfaceMuted)
                Image(systemName: "banknote.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(priceChanged ? Theme.accentDeep : Theme.textSecondary)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text("课时费")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)

                if session.customPrice != nil {
                    Text("固定价 \(ScheduleEngine.currency(originalPrice)) · 调课不变")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else if priceChanged {
                    Text("\(ScheduleEngine.currency(originalPrice)) → \(ScheduleEngine.currency(previewPrice))")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.accentDeep)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("已改课程时长：\(ScheduleEngine.durationText(startMinutes: startMinutes, endMinutes: endMinutes)) × \(ScheduleEngine.currency(store.hourlyRate(for: session)))/小时")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("\(ScheduleEngine.currency(previewPrice)) · 时长不变，费用不变")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(priceChanged ? Theme.accentSoft : Theme.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(priceChanged ? Theme.accent.opacity(0.35) : Theme.line, lineWidth: 1)
        )
    }

    private func timeBox(
        label: String,
        time: String,
        highlighted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(highlighted ? Theme.accentDeep : Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Image(systemName: "pencil")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.textSecondary.opacity(0.75))
                }
                Text(time)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(highlighted ? Theme.accentSoft : Theme.paper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(highlighted ? Theme.accent.opacity(0.35) : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("修改\(label)时间")
    }

    private func shiftButton(title: String, icon: String, delta: Int) -> some View {
        let enabled = shiftMinutes != nil
        return Button {
            shiftFieldFocused = false
            shiftStart(by: delta)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.subheadline.weight(.bold))
            }
            .foregroundStyle(enabled ? Theme.ink : Theme.textSecondary.opacity(0.45))
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    @ViewBuilder
    private var previewCard: some View {
        if !hasChanged {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("还没有改动。请选择新的日期、时长、开始或结束时间，原时间 \(originalDateTitle) \(originalTimeText) 会自动空出来。")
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
        } else if !timeFitsInDay {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                Text("结束时间超过 23:59，请把开始或结束时间往前提。")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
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
        } else if durationTooShort {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                Text("结束时间必须比开始时间晚至少 30 分钟，请重新设置开始或结束时间。")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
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

                Text("课时费 \(previewPriceText)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.92))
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

    private func shiftStart(by delta: Int) {
        let latest = max(0, 23 * 60 + 59 - durationMinutes)
        let target = max(0, min(latest, startMinutes + delta))
        startTime = ScheduleEngine.dateForTime(minutes: target)
        // 结束时间由 .onChange(of: startTime) 同步移动，保持时长不变。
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
                title: hasChanged ? "确认调课到这里" : "请选择新的日期、时长或时间",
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
        guard timeFitsInDay else {
            fail("结束时间超过 23:59，请把开始或结束时间往前提。")
            return
        }
        guard endMinutes > startMinutes, !durationTooShort else {
            fail("结束时间必须比开始时间晚至少 30 分钟，请重新设置开始或结束时间。")
            return
        }
        guard hasChanged else {
            fail("还没有改动，请选择新的日期、时长、开始或结束时间。")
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

/// 点击「开始 / 结束」大按钮后弹出的滚轮时间修改页。
private struct TimeEditSheet: View {
    let title: String
    let initial: Date
    let onDone: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value: Date

    init(title: String, initial: Date, onDone: @escaping (Date) -> Void) {
        self.title = title
        self.initial = initial
        self.onDone = onDone
        _value = State(initialValue: initial)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Button("完成") {
                    onDone(value)
                    dismiss()
                }
                .font(.headline)
                .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            DatePicker(
                "时间",
                selection: $value,
                displayedComponents: .hourAndMinute
            )
            .datePickerStyle(.wheel)
            .labelsHidden()
            .environment(\.locale, Locale(identifier: "zh_CN"))
            .padding(.horizontal, 12)

            Text(title == "开始时间"
                 ? "改开始时间后，结束时间会自动跟着移动、时长不变。"
                 : "直接改结束时间，时长和课时费会按新时长重新折算。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
        }
        .background(Theme.paper)
        .presentationDetents([.height(350)])
        .presentationDragIndicator(.visible)
    }
}