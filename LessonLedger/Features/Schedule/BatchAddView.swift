import SwiftUI

private struct WeekOption: Identifiable {
    let number: Int
    let start: Date
    let end: Date
    var id: Int { number }
}

private struct DurationChoice: Identifiable {
    let minutes: Int
    let title: String
    var id: Int { minutes }
}

struct BatchAddView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let defaultDate: Date?
    let defaultWeekStart: Date
    let defaultWeekday: Int
    var defaultStartMinutes: Int? = nil
    var defaultDurationMinutes: Int? = nil
    let onSaved: (Date) -> Void

    @State private var selectedWeeks: Set<Int> = []
    @State private var selectedWeekdays: Set<Int> = []
    @State private var startTime: Date = ScheduleEngine.dateForTime(minutes: 19 * 60)
    @State private var durationMinutes: Int = 120
    @State private var institutionID: UUID?
    @State private var roomName: String = ""
    @State private var studentID: UUID?
    @State private var studentName: String = ""
    @State private var studentGrade: String = ""
    @State private var studentPriceText: String = ""
    @State private var privatePayday: Payday = .first
    @State private var didPrepare = false
    @State private var showError = false
    @State private var errorMessage = ""
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case roomName
        case studentName
        case studentGrade
        case studentPrice
    }

    private var weekColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 96), spacing: 8)]
    }

    private var weekdayColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
    }

    private var weekOptions: [WeekOption] {
        let timetable = store.data.activeTimetable
        let maxWeek = max(1, timetable.totalWeeks)
        return (1...maxWeek).compactMap { number in
            guard let start = ScheduleEngine.weekStart(
                forWeekNumber: number,
                semesterStartKey: timetable.startDate
            ) else { return nil }
            return WeekOption(number: number, start: start, end: ScheduleEngine.addDays(start, 6))
        }
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        min(23 * 60 + 59, startMinutes + durationMinutes)
    }

    private var durationChoices: [DurationChoice] {
        [
            DurationChoice(minutes: 60, title: "一小时"),
            DurationChoice(minutes: 90, title: "一个半小时"),
            DurationChoice(minutes: 120, title: "两小时")
        ]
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

    private var institutionStudents: [Student] {
        store.students(forAffiliation: institutionID)
    }

    private var affiliationName: String {
        selectedInstitution?.name ?? "独立学生"
    }

    private var selectedStudent: Student? {
        guard let studentID else { return nil }
        return institutionStudents.first { $0.id == studentID }
    }

    private var generatedCount: Int {
        selectedWeeks.count * selectedWeekdays.count
    }

    private var canSubmit: Bool {
        !selectedWeeks.isEmpty
            && !selectedWeekdays.isEmpty
            && generatedCount > 0
    }

    private var defaultDateTitle: String? {
        guard let defaultDate else { return nil }
        let weekday = ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: defaultDate))
        return "\(ScheduleEngine.dayTitle(defaultDate)) \(weekday)"
    }

    private var sheetSubtitle: String {
        if let defaultDateTitle {
            return "已带入你点击的 \(defaultDateTitle)。先确认学生，再核对周几、时间段和要排的周次。"
        }
        return "先确认学生与每小时单价，再选周几、时间段和要排的周次"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "批量添加固定课",
                        subtitle: sheetSubtitle
                    ) {
                        dismiss()
                    }

                    lessonCard
                    weekdaysCard
                    timeCard
                    weeksCard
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
        FormCard("勾选哪几周") {
            HStack(spacing: 8) {
                Text("当前课表：\(store.data.activeTimetable.name)")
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

            Text("已选 \(selectedWeeks.count) 周，可同时勾选连续或不连续的周次；中间放假的那一周不勾即可。共 \(weekOptions.count) 周。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var weekdaysCard: some View {
        FormCard("每周哪几天上课") {
            if let defaultDateTitle {
                Text("已按你点的 \(defaultDateTitle) 自动选好对应的星期和那一周；不需要改就不用动，想改再点选。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Theme.accentSoft.opacity(0.55))
                    )
            }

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
        FormCard("时间段：时长与开始时间") {
            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("课程时长")
                HStack(spacing: 8) {
                    ForEach(durationChoices) { choice in
                        SelectionPill(
                            title: choice.title,
                            isSelected: durationMinutes == choice.minutes
                        ) {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                durationMinutes = choice.minutes
                            }
                        }
                    }
                }
            }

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

            Text("选好课程时长和开始时间后，结束时间会自动计算，例如两小时、08:30 开始 → 10:30 结束。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let matchedPeriod {
                Text("将排入第\(matchedPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: matchedPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: matchedPeriod.period.endMinutes))），课程格会显示实际上课时间 \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var lessonCard: some View {
        FormCard("学生与课时费") {
            HStack {
                Text("学生")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Picker("学生", selection: Binding<UUID?>(
                    get: { studentID },
                    set: { newID in selectStudent(newID) }
                )) {
                    ForEach(store.allStudents) { student in
                        Text(studentOptionTitle(student)).tag(Optional(student.id))
                    }
                    Text("＋ 新增学生").tag(Optional<UUID>.none)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.textPrimary)
            }

            if let selectedStudent {
                Text(affiliationSummary(for: selectedStudent))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("每小时单价")
                    priceInput
                    Text("修改后会同步更新这位学生的每小时单价；这一批课程会按本节时长自动折算成每节费用（1 小时 / 1.5 小时 / 2 小时金额不同）。要更换归属机构，请到「学生与机构」页编辑这位学生。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("新学生姓名")
                    TextField("如：陈一诺 / 一对二（小班）", text: $studentName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .inputSurface()
                        .focused($focusedField, equals: .studentName)
                }

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("年级 / 备注（可选）")
                    TextField("如：初二", text: $studentGrade)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .inputSurface()
                        .focused($focusedField, equals: .studentGrade)
                }

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("每小时单价")
                    priceInput
                }

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("挂靠机构（可选）")
                    HStack {
                        Text("归属")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Picker("归属机构", selection: Binding<UUID?>(
                            get: { institutionID },
                            set: { newID in selectAffiliation(newID) }
                        )) {
                            Text("独立学生（不挂靠机构）").tag(Optional<UUID>.none)
                            ForEach(store.data.institutions) { institution in
                                Text(institution.name).tag(Optional(institution.id))
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .tint(Theme.textPrimary)
                    }
                    .inputSurface()

                    if let institution = selectedInstitution {
                        Text("保存后归到「\(institution.name)」名下，跟随机构的\(institution.payday.title)发薪日统一结算。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        HStack {
                            Text("独立学生结算日")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Picker("独立学生结算日", selection: $privatePayday) {
                                ForEach(Payday.allCases) { option in
                                    Text(option.title).tag(option)
                                }
                            }
                            .pickerStyle(.menu)
                            .labelsHidden()
                            .tint(Theme.textPrimary)
                        }
                        .inputSurface()

                        Text("不挂靠机构：由家长直接结算，结算页会直接以「\(studentName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "学生姓名" : studentName)」单独列一张卡片，按所选发薪日自动汇总。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("教室名（可选）")
                TextField(selectedInstitution == nil ? "如：上门 / 学生家" : "如：A302、顺义校区", text: $roomName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .roomName)
                Text(selectedInstitution == nil
                     ? "会显示在课表格子的第二行；独立学生不填时默认显示「私教」。"
                     : "会显示在课表格子的第二行；不填时自动显示机构名。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("要给另一位学生排课，保存后再点一次批量添加，直接在上方选择学生，或点「＋ 新增学生」即可。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var priceInput: some View {
        HStack(spacing: 8) {
            Text("¥")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            TextField("如：200", text: $studentPriceText)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: .studentPrice)
            Text("/ 小时")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .inputSurface()
    }

    private func affiliationSummary(for student: Student) -> String {
        if let institutionID = student.institutionID,
           let institution = store.institution(for: institutionID) {
            return "挂靠「\(institution.name)」 · \(institution.payday.title)发薪 · 机构统一结算"
        }
        return "独立学生（不挂靠机构） · 家长直接结算 · \(student.effectivePayday.title)发薪"
    }

    private func studentOptionTitle(_ student: Student) -> String {
        let scope = student.institutionID.flatMap { store.institution(for: $0)?.name } ?? "独立"
        return "\(student.displayName) · \(ScheduleEngine.currency(student.pricePerLesson))/小时 · \(scope)"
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
                Text(selectedInstitution?.name ?? "独立学生")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.12)))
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

    private var previewSubtitle: String {
        var text = "已选 \(selectedWeeks.count) 周 · \(selectedWeekdays.count) 个星期 · 每节 \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
        let who = selectedStudent?.displayName ?? studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !who.isEmpty {
            text += " · \(who)"
        }
        return text
    }

    private var estimateText: String? {
        guard generatedCount > 0, endMinutes > startMinutes else { return nil }
        let trimmed = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let hourlyRate = ScheduleEngine.parsePrice(trimmed), hourlyRate > 0 else { return nil }
        let perSession = ScheduleEngine.sessionPrice(
            hourlyRate: hourlyRate,
            startMinutes: startMinutes,
            endMinutes: endMinutes
        )
        let total = perSession * Decimal(generatedCount)
        let duration = ScheduleEngine.durationText(startMinutes: startMinutes, endMinutes: endMinutes)
        return "\(ScheduleEngine.currency(hourlyRate))/小时 × \(duration) = 每节 \(ScheduleEngine.currency(perSession)) · 共 \(generatedCount) 节 = \(ScheduleEngine.currency(total))"
    }

    // MARK: - Actions

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true

        let timetable = store.data.activeTimetable
        let anchorDate = defaultDate ?? defaultWeekStart
        let weekNumber = ScheduleEngine.weekNumber(
            for: anchorDate,
            semesterStartKey: timetable.startDate
        )
        let firstWeek = weekOptions.first?.number ?? 1
        if weekNumber >= 1 && weekOptions.contains(where: { $0.number == weekNumber }) {
            selectedWeeks = [weekNumber]
        } else {
            selectedWeeks = [firstWeek]
        }

        let resolvedWeekday = defaultDate.map { ScheduleEngine.weekdayIndex(for: $0) } ?? defaultWeekday
        if (1...7).contains(resolvedWeekday) {
            selectedWeekdays = [resolvedWeekday]
        } else {
            selectedWeekdays = [1]
        }

        if let firstStudent = store.allStudents.first {
            applyStudent(firstStudent)
        }

        if let defaultStartMinutes {
            let clampedStart = max(0, min(23 * 60 + 59, defaultStartMinutes))
            startTime = ScheduleEngine.dateForTime(minutes: clampedStart)
        }
        if let defaultDurationMinutes {
            durationMinutes = nearestDuration(to: defaultDurationMinutes)
        }
    }

    private func nearestDuration(to minutes: Int) -> Int {
        durationChoices
            .map(\.minutes)
            .min(by: { abs($0 - minutes) < abs($1 - minutes) }) ?? 120
    }

    private func selectAffiliation(_ newID: UUID?) {
        institutionID = newID
    }

    private func selectStudent(_ newID: UUID?) {
        guard newID != studentID else { return }
        studentID = newID
        if let newID, let student = store.student(for: newID) {
            applyStudent(student)
        } else {
            studentName = ""
            studentGrade = ""
            studentPriceText = ""
            institutionID = nil
            privatePayday = .first
        }
    }

    private func applyStudent(_ student: Student) {
        studentID = student.id
        institutionID = student.institutionID
        studentName = student.name
        studentGrade = student.grade ?? ""
        studentPriceText = ScheduleEngine.plainString(student.pricePerLesson)
        if student.institutionID == nil {
            privatePayday = student.effectivePayday
        }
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
        guard !selectedWeeks.isEmpty else {
            fail("至少要选择一周。")
            return
        }
        guard !selectedWeekdays.isEmpty else {
            fail("至少要选择一周中的一天。")
            return
        }

        let start = startMinutes
        let end = endMinutes
        guard end > start else {
            fail("课程时间无效，请重新选择开始时间。")
            return
        }

        let trimmedPrice = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let unitPrice = ScheduleEngine.parsePrice(trimmedPrice), unitPrice > 0 else {
            fail("该学生的每小时单价需要是大于 0 的数字。")
            return
        }

        let studentToSave: Student
        if let selectedStudent {
            var updated = selectedStudent
            updated.pricePerLesson = unitPrice
            studentToSave = updated
        } else {
            let name = studentName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else {
                fail("请填写新学生姓名。")
                return
            }
            let normalized = name.lowercased()
            let peers = store.students(forAffiliation: institutionID)
            if peers.contains(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }) {
                fail("\(affiliationName)里已经有学生「\(name)」，请直接在上方选择；要改价，选中后修改单价即可。")
                return
            }
            let grade = studentGrade.trimmingCharacters(in: .whitespacesAndNewlines)
            studentToSave = Student(
                institutionID: institutionID,
                name: name,
                grade: grade.isEmpty ? nil : grade,
                pricePerLesson: unitPrice,
                privatePayday: institutionID == nil ? privatePayday : nil
            )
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
        let timetableID = store.data.activeTimetableID
        let trimmedRoom = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        let sessionRoom: String? = trimmedRoom.isEmpty ? nil : trimmedRoom
        let sessions = dates.map { date in
            CourseSession(
                batchID: batchID,
                date: ScheduleEngine.dateKey(from: date),
                periodID: period.id,
                startMinutes: start,
                endMinutes: end,
                institutionID: studentToSave.institutionID,
                studentName: studentToSave.name,
                roomName: sessionRoom,
                customPrice: nil,
                studentID: studentToSave.id,
                timetableID: timetableID
            )
        }

        store.saveStudentAndAddSessions(studentToSave, sessions: sessions)
        if let firstDate = dates.first {
            onSaved(firstDate)
        }
        dismiss()
    }
}