import SwiftUI

struct BatchTimeEditView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession
    let onSaved: (Date) -> Void

    @State private var startTime: Date
    @State private var showError = false
    @State private var errorMessage = ""

    init(session: CourseSession, onSaved: @escaping (Date) -> Void) {
        self.session = session
        self.onSaved = onSaved
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: session.startMinutes))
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

    private var conflicts: [(date: String, student: String)] {
        guard let period = targetPeriod?.period else { return [] }
        let excluded = batchIDs
        let allSessions = store.data.sessions
        var result: [(date: String, student: String)] = []
        for target in batchSessions {
            if let other = allSessions.first(where: { candidate in
                !excluded.contains(candidate.id)
                    && candidate.date == target.date
                    && candidate.periodID == period.id
            }) {
                result.append((target.date, other.studentName))
            }
        }
        return result
    }

    private var hasChanged: Bool {
        let targetPeriodID = targetPeriod?.period.id
        return batchSessions.contains { item in
            item.startMinutes != startMinutes
                || item.endMinutes != endMinutes(for: item)
                || (targetPeriodID != nil && item.periodID != targetPeriodID)
        }
    }

    private var timeFitsInDay: Bool {
        batchSessions.allSatisfy { startMinutes + durationMinutes(of: $0) <= 23 * 60 + 59 }
    }

    private var canSubmit: Bool {
        targetPeriod != nil && timeFitsInDay && hasChanged && conflicts.isEmpty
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
                        subtitle: "只改这个固定课程批次的每周开始时间（迟到顺延、整体提前或推后都行），日期、星期、学生和课时费都不变。"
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
        .alert("无法整体调整", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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
                infoRow(label: "原时间", value: originalTimeSummary)
                infoRow(label: "教室名", value: roomText)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.paper)
            )

            Text("确认后，这个批次里的 \(batchSessions.count) 节课都会改到新的开始时间；日期和星期保持不变，每节时长保持各自原样。如果只想改这一节，请关闭本页改用「只调这一节时间」。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var newTimeCard: some View {
        FormCard("新的每周时间") {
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

            Text("结束时间按原课时长自动计算：\(ScheduleEngine.timeText(minutes: startMinutes)) 开始，本节原时长 \(ScheduleEngine.durationText(startMinutes: session.startMinutes, endMinutes: session.endMinutes))，预计 \(newTimeText) 结束。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let mixedTimeNote {
                Text(mixedTimeNote)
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
                Text("还没有改动。请选择新的开始时间，或直接点「推迟 20 分钟 / 提前 20 分钟」。改完后这个批次的 \(batchSessions.count) 节课会一起更新。")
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
        } else if !conflicts.isEmpty {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.danger)
                VStack(alignment: .leading, spacing: 4) {
                    Text("有 \(conflicts.count) 节课会撞课")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    ForEach(Array(conflicts.prefix(3)), id: \.date) { item in
                        Text("\(ScheduleEngine.dayTitle(ScheduleEngine.date(fromKey: item.date) ?? Date()))已有「\(item.student)」")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if conflicts.count > 3 {
                        Text("等 \(conflicts.count) 处冲突，请换一个开始时间。")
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
                Text("整体调整后的每周时间")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)

                Text("每周\(batchWeekdayText) · \(newTimeText)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)

                Text("「\(session.studentName)」本批次 \(batchSessions.count) 节课全部生效 · 第\(targetPeriod.index + 1)节 · \(institutionName)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)
                    .fixedSize(horizontal: false, vertical: true)

                Text("日期、星期、教室名和每节课时费保持不变。")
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
                title: hasChanged ? "确认整体调整 \(batchSessions.count) 节课" : "请选择新的开始时间",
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
        guard timeFitsInDay, endMinutes(for: session) > startMinutes else {
            fail("开始时间太晚了，结束时间会超过 23:59，请提前开始时间。")
            return
        }
        guard hasChanged else {
            fail("还没有改动，请选择新的开始时间。")
            return
        }
        if let firstConflict = conflicts.first {
            let dateTitle = ScheduleEngine.dayTitle(ScheduleEngine.date(fromKey: firstConflict.date) ?? Date())
            fail("\(dateTitle)已经有「\(firstConflict.student)」的课，请换一个开始时间。")
            return
        }

        let period = targetPeriod.period
        let updated: [CourseSession] = batchSessions.map { item in
            var next = item
            next.periodID = period.id
            next.startMinutes = startMinutes
            next.endMinutes = endMinutes(for: item)
            return next
        }
        store.saveSessions(updated)
        let originalDate = ScheduleEngine.date(fromKey: session.date) ?? Date()
        onSaved(originalDate)
        dismiss()
    }
}