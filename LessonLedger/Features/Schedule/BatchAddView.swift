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
        guard let institutionID else { return [] }
        return store.students(for: institutionID)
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
            && institutionID != nil
            && generatedCount > 0
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "批量添加固定课",
                        subtitle: "先选周几，再选时长和开始时间，最后勾选要排的周次"
                    ) {
                        dismiss()
                    }

                    if store.data.institutions.isEmpty {
                        EmptyStateView(
                            icon: "building.2",
                            title: "还没有机构",
                            message: "请先到「机构」页添加机构和发薪日，再回来批量排课。"
                        )
                    } else {
                        weekdaysCard
                        timeCard
                        weeksCard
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
        FormCard("机构、学生与课时费") {
            HStack {
                Text("机构")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Picker("机构", selection: Binding<UUID?>(
                    get: { institutionID },
                    set: { newID in selectInstitution(newID) }
                )) {
                    ForEach(store.data.institutions) { institution in
                        Text(institution.name).tag(Optional(institution.id))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.textPrimary)
            }

            if let institution = selectedInstitution {
                Text("\(institution.payday.title)发薪 · 已有 \(institutionStudents.count) 位学生")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("教室名（可选）")
                TextField("如：A302、顺义校区", text: $roomName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .roomName)
                Text("会显示在课表格子的第二行；不填时自动显示机构名。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("学生")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Picker("学生", selection: Binding<UUID?>(
                    get: { studentID },
                    set: { newID in selectStudent(newID) }
                )) {
                    ForEach(institutionStudents) { student in
                        Text(studentOptionTitle(student)).tag(Optional(student.id))
                    }
                    Text("＋ 新增学生").tag(Optional<UUID>.none)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.textPrimary)
            }

            if selectedStudent != nil {
                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("该学生单价")
                    priceInput
                    Text("修改后会同步更新这位学生的每节课单价；这一批课程都按该单价结算。")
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
                    FieldLabel("该学生单价")
                    priceInput
                    if let institution = selectedInstitution {
                        Text("保存后会自动归到「\(institution.name)」名下，并记为该学生的每节课单价；之后给这个学生排课可直接选择。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            Text("要给同一机构的另一位学生排课，保存后再点一次批量添加，选择同一个机构并点「＋ 新增学生」即可。")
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
            TextField("如：220", text: $studentPriceText)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: .studentPrice)
            Text("/ 节")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .inputSurface()
    }

    private func studentOptionTitle(_ student: Student) -> String {
        "\(student.displayName) · \(ScheduleEngine.currency(student.pricePerLesson)) / 节"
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

    private var previewSubtitle: String {
        var text = "已选 \(selectedWeeks.count) 周 · \(selectedWeekdays.count) 个星期 · 每节 \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
        let who = selectedStudent?.displayName ?? studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !who.isEmpty {
            text += " · \(who)"
        }
        return text
    }

    private var estimateText: String? {
        guard generatedCount > 0 else { return nil }
        let trimmed = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let unitPrice = ScheduleEngine.parsePrice(trimmed), unitPrice > 0 else { return nil }
        let total = unitPrice * Decimal(generatedCount)
        return "按 \(ScheduleEngine.currency(unitPrice)) / 节 × \(generatedCount) 节 = \(ScheduleEngine.currency(total))"
    }

    // MARK: - Actions

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true

        let timetable = store.data.activeTimetable
        let weekNumber = ScheduleEngine.weekNumber(
            for: defaultWeekStart,
            semesterStartKey: timetable.startDate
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

        if let firstInstitution = store.data.institutions.first?.id {
            selectInstitution(firstInstitution)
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

    private func selectInstitution(_ newID: UUID?) {
        guard newID != institutionID else { return }
        institutionID = newID
        guard let newID else {
            studentID = nil
            return
        }
        let students = store.students(for: newID)
        if let first = students.first {
            applyStudent(first)
        } else {
            studentID = nil
            studentName = ""
            studentGrade = ""
            studentPriceText = ""
        }
    }

    private func selectStudent(_ newID: UUID?) {
        guard newID != studentID else { return }
        studentID = newID
        if let newID, let student = institutionStudents.first(where: { $0.id == newID }) {
            applyStudent(student)
        } else {
            studentName = ""
            studentGrade = ""
            studentPriceText = ""
        }
    }

    private func applyStudent(_ student: Student) {
        studentID = student.id
        studentName = student.name
        studentGrade = student.grade ?? ""
        studentPriceText = ScheduleEngine.plainString(student.pricePerLesson)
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

        let start = startMinutes
        let end = endMinutes
        guard end > start else {
            fail("课程时间无效，请重新选择开始时间。")
            return
        }

        let trimmedPrice = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let unitPrice = ScheduleEngine.parsePrice(trimmedPrice), unitPrice > 0 else {
            fail("该学生的每节课单价需要是大于 0 的数字。")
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
            if institutionStudents.contains(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }) {
                fail("「\(institution.name)」下已经有学生「\(name)」，请直接在上方选择；要改价，选中后修改单价即可。")
                return
            }
            let grade = studentGrade.trimmingCharacters(in: .whitespacesAndNewlines)
            studentToSave = Student(
                institutionID: institution.id,
                name: name,
                grade: grade.isEmpty ? nil : grade,
                pricePerLesson: unitPrice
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
                institutionID: institution.id,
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