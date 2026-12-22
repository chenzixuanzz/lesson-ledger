import SwiftUI

private struct WeekOption: Identifiable {
    let number: Int
    let start: Date
    let end: Date
    var id: Int { number }
}

struct BatchAddView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let defaultWeekStart: Date
    let defaultWeekday: Int
    let onSaved: (Date) -> Void

    @State private var selectedWeeks: Set<Int> = []
    @State private var selectedWeekdays: Set<Int> = []
    @State private var startTime: Date = ScheduleEngine.dateForTime(minutes: 19 * 60)
    @State private var endTime: Date = ScheduleEngine.dateForTime(minutes: 21 * 60)
    @State private var institutionID: UUID?
    @State private var studentName: String = ""
    @State private var priceText: String = ""
    @State private var didPrepare = false
    @State private var showError = false
    @State private var errorMessage = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case student
        case price
    }

    private var weekColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 96), spacing: 8)]
    }

    private var weekdayColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    }

    private var weekOptions: [WeekOption] {
        let currentNumber = ScheduleEngine.weekNumber(
            for: defaultWeekStart,
            semesterStartKey: store.data.semesterStart
        )
        let maxWeek = max(store.data.totalWeeks, currentNumber, 1)
        return (1...maxWeek).compactMap { number in
            guard let start = ScheduleEngine.weekStart(
                forWeekNumber: number,
                semesterStartKey: store.data.semesterStart
            ) else { return nil }
            return WeekOption(number: number, start: start, end: ScheduleEngine.addDays(start, 6))
        }
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        ScheduleEngine.minutesFromTime(endTime)
    }

    private var matchedPeriod: (index: Int, period: PeriodSlot)? {
        guard let index = ScheduleEngine.periodIndex(
            forStartMinutes: startMinutes,
            in: store.data.periods
        ) else { return nil }
        return (index, store.data.periods[index])
    }

    private var selectedInstitution: Institution? {
        guard let institutionID else { return nil }
        return store.institution(for: institutionID)
    }

    private var generatedCount: Int {
        selectedWeeks.count * selectedWeekdays.count
    }

    private var canSubmit: Bool {
        !selectedWeeks.isEmpty
            && !selectedWeekdays.isEmpty
            && institutionID != nil
            && generatedCount > 0
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "批量添加课程",
                        subtitle: "勾选周次和星期，一次生成多节固定课程"
                    ) {
                        dismiss()
                    }

                    if store.data.institutions.isEmpty {
                        EmptyStateView(
                            icon: "building.2",
                            title: "还没有机构",
                            message: "请先到「机构」页添加机构和课时单价，再回来批量排课。"
                        )
                    } else {
                        weeksCard
                        weekdaysCard
                        timeCard
                        lessonCard
                        previewCard
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 112)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            if !store.data.institutions.isEmpty {
                bottomBar
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
            }
        }
        .onAppear(perform: prepareIfNeeded)
        .alert("无法添加", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Sections

    private var weeksCard: some View {
        FormCard("选择周次") {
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

            Text("已选 \(selectedWeeks.count) 周，可同时勾选连续或不连续的周次。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var weekdaysCard: some View {
        FormCard("每周哪几天上课") {
            LazyVGrid(columns: weekdayColumns, spacing: 6) {
                ForEach(1...7, id: \.self) { weekday in
                    SelectionPill(
                        title: ScheduleEngine.weekdayShortName(weekday),
                        isSelected: selectedWeekdays.contains(weekday)
                    ) {
                        toggleWeekday(weekday)
                    }
                    .accessibilityLabel(ScheduleEngine.weekdayName(weekday))
                }
            }
            Text("已选 \(weekdaySummary)，每周的这些天各生成一节。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private var timeCard: some View {
        FormCard("上课时间") {
            HStack {
                FieldLabel("开始")
                Spacer()
                DatePicker(
                    "开始时间",
                    selection: $startTime,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            HStack {
                FieldLabel("结束")
                Spacer()
                DatePicker(
                    "结束时间",
                    selection: $endTime,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            if let matchedPeriod {
                Text("将排入第\(matchedPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: matchedPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: matchedPeriod.period.endMinutes))），课程格会显示实际上课时间 \(ScheduleEngine.timeText(minutes: startMinutes))。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var lessonCard: some View {
        FormCard("机构与学生") {
            HStack {
                Text("机构")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Picker("机构", selection: $institutionID) {
                    ForEach(store.data.institutions) { institution in
                        Text(institution.name).tag(Optional(institution.id))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.textPrimary)
            }

            if let institution = selectedInstitution {
                Text("机构默认课时费 \(ScheduleEngine.currency(institution.pricePerLesson)) / 节 · \(institution.payday.title)发薪")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("学生 / 课程名称")
                TextField("如：陈一诺 / 一对二", text: $studentName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .student)
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("本节单价（可选）")
                TextField(pricePlaceholder, text: $priceText)
                    .keyboardType(.decimalPad)
                    .inputSurface()
                    .focused($focusedField, equals: .price)
                Text("不填就按机构单价计算；填写后，这一批课程都按该单价结算。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本次将生成")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.onInkMuted)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(generatedCount)")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                Text("节课")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)
                Spacer(minLength: 8)
                if let institution = selectedInstitution {
                    Text(institution.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                }
            }

            Text(previewSubtitle)
                .font(.caption)
                .foregroundStyle(Theme.onInkMuted)
                .fixedSize(horizontal: false, vertical: true)

            if let estimateText {
                Text(estimateText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.ink)
        )
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            PrimaryActionButton(
                title: generatedCount > 0 ? "添加 \(generatedCount) 节课" : "添加课程",
                isEnabled: canSubmit,
                action: submit
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(Theme.paper)
    }

    // MARK: - Derived text

    private var weekdaySummary: String {
        let sorted = selectedWeekdays.sorted()
        if sorted.isEmpty { return "未选择星期" }
        return sorted.map { ScheduleEngine.weekdayName($0) }.joined(separator: "、")
    }

    private var pricePlaceholder: String {
        if let institution = selectedInstitution {
            return "默认 \(ScheduleEngine.currency(institution.pricePerLesson)) / 节"
        }
        return "按机构默认单价"
    }

    private var previewSubtitle: String {
        "已选 \(selectedWeeks.count) 周 · \(selectedWeekdays.count) 个星期 · 每节 \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
    }

    private var estimateText: String? {
        guard generatedCount > 0, let institution = selectedInstitution else { return nil }
        let trimmed = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        let unitPrice: Decimal
        if trimmed.isEmpty {
            unitPrice = institution.pricePerLesson
        } else if let parsed = ScheduleEngine.parsePrice(trimmed), parsed > 0 {
            unitPrice = parsed
        } else {
            return nil
        }
        let total = unitPrice * Decimal(generatedCount)
        return "预计课时费 \(ScheduleEngine.currency(unitPrice)) × \(generatedCount) = \(ScheduleEngine.currency(total))"
    }

    // MARK: - Actions

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true

        let weekNumber = ScheduleEngine.weekNumber(
            for: defaultWeekStart,
            semesterStartKey: store.data.semesterStart
        )
        let firstWeek = weekOptions.first?.number ?? 1
        if weekNumber >= 1 && weekOptions.contains(where: { $0.number == weekNumber }) {
            selectedWeeks = [weekNumber]
        } else {
            selectedWeeks = [firstWeek]
        }

        if (1...7).contains(defaultWeekday) {
            selectedWeekdays = [defaultWeekday]
        } else {
            selectedWeekdays = [1]
        }

        institutionID = store.data.institutions.first?.id
    }

    private func toggleWeek(_ number: Int) {
        if selectedWeeks.contains(number) {
            selectedWeeks.remove(number)
        } else {
            selectedWeeks.insert(number)
        }
    }

    private func toggleWeekday(_ weekday: Int) {
        if selectedWeekdays.contains(weekday) {
            selectedWeekdays.remove(weekday)
        } else {
            selectedWeekdays.insert(weekday)
        }
    }

    private func generatedDates() -> [Date] {
        var dates: [Date] = []
        for option in weekOptions where selectedWeeks.contains(option.number) {
            for weekday in selectedWeekdays.sorted() {
                dates.append(ScheduleEngine.addDays(option.start, weekday - 1))
            }
        }
        return dates.sorted()
    }

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func submit() {
        focusedField = nil
        guard let institutionID, let institution = store.institution(for: institutionID) else {
            fail("请先添加并选择机构。")
            return
        }
        guard !selectedWeeks.isEmpty else {
            fail("至少要选择一周。")
            return
        }
        guard !selectedWeekdays.isEmpty else {
            fail("至少要选择一周中的一天。")
            return
        }

        let name = studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            fail("请填写学生或课程名称。")
            return
        }

        let start = ScheduleEngine.minutesFromTime(startTime)
        let end = ScheduleEngine.minutesFromTime(endTime)
        guard end > start else {
            fail("结束时间要晚于开始时间。")
            return
        }

        var customPrice: Decimal?
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPrice.isEmpty {
            guard let parsed = ScheduleEngine.parsePrice(trimmedPrice), parsed > 0 else {
                fail("本节单价需要是大于 0 的数字，或者留空按机构单价计算。")
                return
            }
            customPrice = parsed
        }

        guard let periodIndex = ScheduleEngine.periodIndex(
            forStartMinutes: start,
            in: store.data.periods
        ) else {
            fail("课表还没有可用时段。")
            return
        }
        let period = store.data.periods[periodIndex]

        let dates = generatedDates()
        var conflicts: [String] = []
        for date in dates {
            let key = ScheduleEngine.dateKey(from: date)
            if let existing = store.conflictingSession(date: key, periodID: period.id) {
                conflicts.append("\(ScheduleEngine.dayTitle(date))第\(periodIndex + 1)节已有「\(existing.studentName)」")
            }
        }
        if !conflicts.isEmpty {
            let shown = conflicts.prefix(4).joined(separator: "；")
            let suffix = conflicts.count > 4 ? " 等 \(conflicts.count) 处冲突" : ""
            fail("以下时间已经排课：\(shown)\(suffix)。请调整时间或取消对应周次。")
            return
        }

        let batchID = UUID()
        let sessions = dates.map { date in
            CourseSession(
                batchID: batchID,
                date: ScheduleEngine.dateKey(from: date),
                periodID: period.id,
                startMinutes: start,
                endMinutes: end,
                institutionID: institution.id,
                studentName: name,
                customPrice: customPrice
            )
        }

        store.addSessions(sessions)
        if let firstDate = dates.first {
            onSaved(firstDate)
        }
        dismiss()
    }
}