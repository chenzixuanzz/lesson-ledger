import SwiftUI

struct BatchTimeEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession
    let onSaved: (Date) -> Void

    @State private var startTime: Date
    @State private var selectedWeekday: Int
    @State private var selectedWeeks: Set<Int> = []
    @State private var didPrepare = false
    @State private var showError = false
    @State private var errorMessage = ""

    private struct WeekOption: Identifiable {
        let number: Int
        let start: Date
        let end: Date
        var id: Int { number }
    }

    init(session: CourseSession, onSaved: @escaping (Date) -> Void) {
        self.session = session
        self.onSaved = onSaved
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: session.startMinutes))
        let weekday = ScheduleEngine.date(fromKey: session.date)
            .map { ScheduleEngine.weekdayIndex(for: $0) } ?? 1
        _selectedWeekday = State(initialValue: weekday)
    }

    // MARK: - Batch data

    private var batchSessions: [CourseSession] {
        guard let batchID = session.batchID else { return [session] }
        let matches = store.data.sessions.filter { $0.batchID == batchID }
        let source = matches.isEmpty ? [session] : matches
        return source.sorted { lhs, rhs in
            if lhs.date == rhs.date { return lhs.startMinutes < rhs.startMinutes }
            return lhs.date < rhs.date
        }
    }

    private var batchIDs: Set<UUID> {
        Set(batchSessions.map { $0.id })
    }

    private var timetable: Timetable {
        if let timetableID = session.timetableID,
           let found = store.data.timetables.first(where: { $0.id == timetableID }) {
            return found
        }
        return store.data.activeTimetable
    }

    private func durationMinutes(of item: CourseSession) -> Int {
        max(30, item.endMinutes - item.startMinutes)
    }

    private var maxDurationMinutes: Int {
        batchSessions.map { durationMinutes(of: $0) }.max() ?? 120
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private func endMinutes(for item: CourseSession) -> Int {
        min(23 * 60 + 59, startMinutes + durationMinutes(of: item))
    }

    private var previewEndMinutes: Int {
        endMinutes(for: session)
    }

    private var newTimeText: String {
        "\(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: previewEndMinutes))"
    }

    private var targetPeriod: (index: Int, period: PeriodSlot)? {
        guard let index = ScheduleEngine.periodIndex(
            forStartMinutes: startMinutes,
            in: store.data.periods
        ) else { return nil }
        return (index, store.data.periods[index])
    }

    // MARK: - Weekday & weeks

    private var originalTappedWeekday: Int {
        ScheduleEngine.date(fromKey: session.date)
            .map { ScheduleEngine.weekdayIndex(for: $0) } ?? 1
    }

    private var originalWeekNumbers: Set<Int> {
        let startKey = timetable.startDate
        return Set(batchSessions.compactMap { item in
            guard let date = ScheduleEngine.date(fromKey: item.date) else { return nil }
            return ScheduleEngine.weekNumber(for: date, semesterStartKey: startKey)
        })
    }

    private var weekdayChanged: Bool {
        selectedWeekday != originalTappedWeekday
    }

    private var weeksChanged: Bool {
        didPrepare && selectedWeeks != originalWeekNumbers
    }

    /// 只要周几或周次变了，就需要按新规则重新生成整批课程。
    private var rebuildNeeded: Bool {
        weekdayChanged || weeksChanged
    }

    private var plannedDates: [Date] {
        let startKey = timetable.startDate
        return selectedWeeks.sorted().compactMap { week in
            guard let weekStart = ScheduleEngine.weekStart(
                forWeekNumber: week,
                semesterStartKey: startKey
            ) else { return nil }
            return ScheduleEngine.addDays(weekStart, selectedWeekday - 1)
        }
    }

    private var weekOptions: [WeekOption] {
        let maxWeek = max(1, timetable.totalWeeks)
        return (1...maxWeek).compactMap { number in
            guard let start = ScheduleEngine.weekStart(
                forWeekNumber: number,
                semesterStartKey: timetable.startDate
            ) else { return nil }
            return WeekOption(number: number, start: start, end: ScheduleEngine.addDays(start, 6))
        }
    }

    private var weekColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 96), spacing: 8)]
    }

    private var weekdayColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    }

    // MARK: - Validation

    private var conflicts: [(date: String, student: String)] {
        guard let period = targetPeriod?.period else { return [] }
        let excluded = batchIDs
        let keys = rebuildNeeded
            ? plannedDates.map { ScheduleEngine.dateKey(from: $0) }
            : batchSessions.map { $0.date }
        var result: [(String, String)] = []
        for key in keys {
            if let other = store.data.sessions.first(where: { candidate in
                !excluded.contains(candidate.id)
                    && candidate.date == key
                    && candidate.periodID == period.id
            }) {
                result.append((key, other.studentName))
            }
        }
        return result
    }

    private var timeChanged: Bool {
        let targetPeriodID = targetPeriod?.period.id
        return batchSessions.contains { item in
            item.startMinutes != startMinutes
                || item.endMinutes != endMinutes(for: item)
                || (targetPeriodID != nil && item.periodID != targetPeriodID)
        }
    }

    private var hasChanged: Bool {
        timeChanged || rebuildNeeded
    }

    private var timeFitsInDay: Bool {
        if rebuildNeeded {
            return startMinutes + durationMinutes(of: session) <= 23 * 60 + 59
        }
        return batchSessions.allSatisfy { startMinutes + durationMinutes(of: $0) <= 23 * 60 + 59 }
    }

    private var canSubmit: Bool {
        targetPeriod != nil
            && timeFitsInDay
            && hasChanged
            && conflicts.isEmpty
            && (!rebuildNeeded || !selectedWeeks.isEmpty)
    }

    private var batchWeekdayText: String {
        let weekdays = Set(batchSessions.compactMap { item -> Int? in
            guard let date = ScheduleEngine.date(fromKey: item.date) else { return nil }
            return ScheduleEngine.weekdayIndex(for: date)
        }).sorted()
        if weekdays.isEmpty { return "—" }
        return weekdays.map { ScheduleEngine.weekdayName($0) }.joined(separator: "、")
    }

    private var originalTimeSummary: String {
        let texts = Set(batchSessions.map { item in
            "\(ScheduleEngine.timeText(minutes: item.startMinutes))–\(ScheduleEngine.timeText(minutes: item.endMinutes))"
        }).sorted()
        return texts.isEmpty ? "—" : texts.joined(separator: " / ")
    }

    private var originalWeeksText: String {
        let weeks = originalWeekNumbers.sorted()
        guard !weeks.isEmpty else { return "—" }
        var parts: [String] = []
        var rangeStart = weeks[0]
        var previous = weeks[0]
        for week in weeks.dropFirst() {
            if week == previous + 1 {
                previous = week
            } else {
                parts.append(rangeStart == previous ? "第\(rangeStart)周" : "第\(rangeStart)–\(previous)周")
                rangeStart = week
                previous = week
            }
        }
        parts.append(rangeStart == previous ? "第\(rangeStart)周" : "第\(rangeStart)–\(previous)周")
        return parts.joined(separator: "、")
    }

    private var mixedTimeNote: String? {
        let starts = Set(batchSessions.map { $0.startMinutes })
        guard starts.count > 1 else { return nil }
        return "这个批次原本有 \(starts.count) 种不同的开始时间，确认后会全部统一成 \(ScheduleEngine.timeText(minutes: startMinutes))；每节课的时长保持各自原样。"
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

    // MARK: - Body

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "整体调整每周时间",
                        subtitle: "先选每周几上课，再调时间段，最后勾选覆盖哪几周（放假那周不勾即可）。只改这个固定课程批次，学生和课时费不变。"
                    ) {
                        dismiss()
                    }

                    currentCard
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
        .onAppear(perform: prepareIfNeeded)
        .alert("无法整体调整", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        selectedWeeks = originalWeekNumbers
    }

    // MARK: - Cards

    private var currentCard: some View {
        FormCard("要整体调整的固定课") {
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
                infoRow(label: "本批次", value: "\(batchSessions.count) 节课")
                infoRow(label: "每周", value: batchWeekdayText)
                infoRow(label: "覆盖周次", value: originalWeeksText)
                infoRow(label: "原时间", value: originalTimeSummary)
                infoRow(label: "教室名", value: roomText)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.paper)
            )

            Text("不改周几和周次、只改开始时间时，每节课时长保持各自原样；一旦改了周几或周次，会删除本批次并按要求重新生成新课，每节时长统一为你点击的这一节（\(ScheduleEngine.durationText(startMinutes: session.startMinutes, endMinutes: session.endMinutes))）。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var newTimeCard: some View {
        FormCard("新的每周时间") {
            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("每周几上课")
                LazyVGrid(columns: weekdayColumns, spacing: 6) {
                    ForEach(1...7, id: \.self) { weekday in
                        SelectionPill(
                            title: ScheduleEngine.weekdayShortName(weekday),
                            isSelected: selectedWeekday == weekday
                        ) {
                            selectedWeekday = weekday
                        }
                        .accessibilityLabel(ScheduleEngine.weekdayName(weekday))
                    }
                }
                Text("当前：每周\(batchWeekdayText)；点选新星期后，整批课程会改到「每周\(ScheduleEngine.weekdayName(selectedWeekday))」。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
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
                Text(ScheduleEngine.timeText(minutes: previewEndMinutes))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Text("· \(ScheduleEngine.durationText(startMinutes: startMinutes, endMinutes: previewEndMinutes))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            Text("结束时间按课程时长自动计算：\(ScheduleEngine.timeText(minutes: startMinutes)) 开始，预计 \(newTimeText) 结束。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let mixedTimeNote {
                Text(mixedTimeNote)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
                .overlay(Theme.line)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("当前课表：\(timetable.name)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button("全选") {
                        selectedWeeks = Set(weekOptions.map { $0.number })
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .buttonStyle(.plain)

                    Button("清空") {
                        selectedWeeks.removeAll()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .buttonStyle(.plain)
                }

                LazyVGrid(columns: weekColumns, spacing: 8) {
                    ForEach(weekOptions) { option in
                        let isSelected = selectedWeeks.contains(option.number)
                        Button {
                            toggleWeek(option.number)
                        } label: {
                            VStack(spacing: 3) {
                                Text("第\(option.number)周")
                                    .font(.subheadline.weight(.semibold))
                                Text("\(ScheduleEngine.slashDate(option.start))–\(ScheduleEngine.slashDate(option.end))")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            .foregroundStyle(isSelected ? Color.white : Theme.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(isSelected ? Theme.ink : Theme.paper)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(isSelected ? Color.clear : Theme.line, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text("已选 \(selectedWeeks.count) 周，可勾选连续或不连续的周次；中间放假的那一周不勾即可。共 \(weekOptions.count) 周。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let targetPeriod {
                Text("将排入第\(targetPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: targetPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: targetPeriod.period.endMinutes))），课表格会显示新的实际上课时间 \(newTimeText)。")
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
                Image(systemName: "clock.arrow.2.circlepath")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("还没有改动。可以改每周几上课、开始时间，以及勾选覆盖哪几周；确认后这个批次的 \(batchSessions.count) 节课会一起更新。")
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
                Text("开始时间太晚了，结束时间会超过 23:59。请把开始时间往前提，确保每节课都能在当天上完。")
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
        } else if rebuildNeeded && selectedWeeks.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                Text("还没有勾选任何一周。请在「勾选哪几周」里至少选一周（放假不上课的周不勾即可）。")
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
        } else if !conflicts.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                VStack(alignment: .leading, spacing: 4) {
                    Text("有 \(conflicts.count) 节课会撞课")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(0..<min(3, conflicts.count), id: \.self) { index in
                        let item = conflicts[index]
                        Text("\(ScheduleEngine.dayTitle(ScheduleEngine.date(fromKey: item.date) ?? Date()))已有「\(item.student)」")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if conflicts.count > 3 {
                        Text("等 \(conflicts.count) 处冲突，请换一个开始时间或周次。")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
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
                Text(rebuildNeeded ? "重新生成后的每周时间" : "整体调整后的每周时间")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)

                Text(rebuildNeeded
                     ? "每周\(ScheduleEngine.weekdayName(selectedWeekday)) · \(newTimeText)"
                     : "每周\(batchWeekdayText) · \(newTimeText)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                if rebuildNeeded {
                    Text("「\(session.studentName)」\(selectedWeeks.count) 周 × 每周 1 节 = \(plannedDates.count) 节新课 · 第\(targetPeriod.index + 1)节 · \(institutionName)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.onInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("原批次 \(batchSessions.count) 节会被替换；每节时长统一为 \(ScheduleEngine.durationText(startMinutes: session.startMinutes, endMinutes: session.endMinutes))。单独改过价的节恢复按每小时单价计算。")
                        .font(.caption)
                        .foregroundStyle(Theme.onInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("「\(session.studentName)」本批次 \(batchSessions.count) 节课全部生效 · 第\(targetPeriod.index + 1)节 · \(institutionName)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.onInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("日期、星期、覆盖周次、教室名和每节课时费保持不变。")
                        .font(.caption)
                        .foregroundStyle(Theme.onInkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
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
                title: hasChanged
                    ? (rebuildNeeded ? "确认重新生成 \(plannedDates.count) 节课" : "确认整体调整 \(batchSessions.count) 节课")
                    : "请选择周几、时间或周次",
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

    private func toggleWeek(_ number: Int) {
        if selectedWeeks.contains(number) {
            selectedWeeks.remove(number)
        } else {
            selectedWeeks.insert(number)
        }
    }

    private func shiftStart(by delta: Int) {
        let latest = max(0, 23 * 60 + 59 - maxDurationMinutes)
        let target = max(0, min(latest, startMinutes + delta))
        startTime = ScheduleEngine.dateForTime(minutes: target)
    }

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func submit() {
        guard let targetPeriod else {
            fail("当前课表还没有可用时段，无法整体调整。")
            return
        }
        guard timeFitsInDay else {
            fail("开始时间太晚了，结束时间会超过 23:59，请提前开始时间。")
            return
        }
        guard hasChanged else {
            fail("还没有改动，请选择周几、开始时间或周次。")
            return
        }
        if rebuildNeeded, selectedWeeks.isEmpty {
            fail("还没有勾选任何一周，请在「勾选哪几周」里至少选一周。")
            return
        }
        if let firstConflict = conflicts.first {
            let dateTitle = ScheduleEngine.dayTitle(ScheduleEngine.date(fromKey: firstConflict.date) ?? Date())
            fail("\(dateTitle)已经有「\(firstConflict.student)」的课，请换一个开始时间或周次。")
            return
        }

        let period = targetPeriod.period
        if rebuildNeeded {
            if let batchID = session.batchID {
                store.deleteBatch(batchID)
            } else {
                store.deleteSession(session.id)
            }
            let duration = durationMinutes(of: session)
            var created: [CourseSession] = []
            for date in plannedDates {
                var item = session
                item.id = UUID()
                item.date = ScheduleEngine.dateKey(from: date)
                item.periodID = period.id
                item.startMinutes = startMinutes
                item.endMinutes = min(23 * 60 + 59, startMinutes + duration)
                item.customPrice = nil
                created.append(item)
            }
            store.addSessions(created)
        } else {
            let updated: [CourseSession] = batchSessions.map { item in
                var next = item
                next.periodID = period.id
                next.startMinutes = startMinutes
                next.endMinutes = endMinutes(for: item)
                return next
            }
            store.saveSessions(updated)
        }
        let originalDate = ScheduleEngine.date(fromKey: session.date) ?? Date()
        onSaved(originalDate)
        dismiss()
    }
}
