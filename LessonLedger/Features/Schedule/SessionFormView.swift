import SwiftUI

struct SessionFormView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession?

    @State private var selectedDate: Date
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var institutionID: UUID?
    @State private var roomName: String
    @State private var studentID: UUID?
    @State private var studentName: String
    @State private var studentGrade: String
    @State private var studentPriceText: String
    @State private var showOverride: Bool
    @State private var overridePriceText: String
    @State private var didPrepare = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showDeleteSingle = false
    @State private var showDeleteBatch = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case roomName
        case studentName
        case studentGrade
        case studentPrice
        case overridePrice
    }

    init(session: CourseSession? = nil, initialDate: Date? = nil, initialPeriod: PeriodSlot? = nil) {
        self.session = session
        let baseDate = session.flatMap { ScheduleEngine.date(fromKey: $0.date) }
            ?? initialDate
            ?? Date()
        let start = session?.startMinutes ?? initialPeriod?.startMinutes ?? 19 * 60
        let end = session?.endMinutes ?? initialPeriod?.endMinutes ?? 21 * 60

        _selectedDate = State(initialValue: ScheduleEngine.startOfDay(baseDate))
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: start))
        _endTime = State(initialValue: ScheduleEngine.dateForTime(minutes: end))
        _institutionID = State(initialValue: session?.institutionID)
        _roomName = State(initialValue: session?.roomName ?? "")
        _studentID = State(initialValue: session?.studentID)
        _studentName = State(initialValue: session?.studentName ?? "")
        _studentGrade = State(initialValue: "")
        _studentPriceText = State(initialValue: "")
        _showOverride = State(initialValue: session?.customPrice != nil)
        _overridePriceText = State(initialValue: session?.customPrice.map { ScheduleEngine.plainString($0) } ?? "")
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

    private var institutionStudents: [Student] {
        guard let institutionID else { return [] }
        return store.students(for: institutionID)
    }

    private var selectedStudent: Student? {
        guard let studentID else { return nil }
        return institutionStudents.first { $0.id == studentID }
    }

    private var batchCount: Int {
        guard let batchID = session?.batchID else { return 0 }
        return store.batchCount(for: batchID)
    }

    private var screenTitle: String {
        session == nil ? "添加单节课程" : "课程详情"
    }

    private var targetTimetableID: UUID {
        session?.timetableID ?? store.data.activeTimetableID
    }

    private var targetTimetableName: String {
        store.data.timetables.first(where: { $0.id == targetTimetableID })?.name ?? store.data.activeTimetable.name
    }

    private var screenSubtitle: String {
        let weekday = ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: selectedDate))
        return "\(ScheduleEngine.dayTitle(selectedDate)) \(weekday) · \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes)) · \(targetTimetableName)"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(title: screenTitle, subtitle: screenSubtitle) {
                        dismiss()
                    }

                    if store.data.institutions.isEmpty {
                        EmptyStateView(
                            icon: "building.2",
                            title: "还没有机构",
                            message: "请先到「机构」页添加机构和发薪日，再回来排课。"
                        )
                    } else {
                        dateTimeCard
                        lessonCard
                        if session != nil {
                            manageCard
                        }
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
        .alert("无法保存", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .alert("仅删除这一节？", isPresented: $showDeleteSingle) {
            Button("删除这一节", role: .destructive) {
                deleteSingle()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后，这节课不再出现在课表中，也不会计入课时费结算。")
        }
        .alert("删除整个批次？", isPresented: $showDeleteBatch) {
            Button("删除本批次 \(batchCount) 节", role: .destructive) {
                deleteWholeBatch()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会删除和这节课一起批量添加的全部 \(batchCount) 节课程，课表与结算金额都会随之变化。")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var dateTimeCard: some View {
        FormCard(session == nil ? "上课日期与时间" : "调课 · 日期与时间") {
            Text(session == nil
                 ? "只添加到「\(targetTimetableName)」的这一周这一节，不会生成其他周的课。"
                 : "修改日期或时间只调整这一节课，不会影响同批次其他周的固定课。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.accentSoft.opacity(0.55))
                )

            HStack {
                Text("日期")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                DatePicker(
                    "上课日期",
                    selection: $selectedDate,
                    displayedComponents: .date
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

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
                Text("将排入第\(matchedPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: matchedPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: matchedPeriod.period.endMinutes))）。")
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
                    priceInput(text: $studentPriceText, focus: .studentPrice)
                    Text("修改后会同步更新这位学生的每节课单价；以后给他排课会自动按这个价格计算。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("新学生姓名")
                    TextField("如：陈一诺", text: $studentName)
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
                    priceInput(text: $studentPriceText, focus: .studentPrice)
                    if let institution = selectedInstitution {
                        Text("保存后会自动归到「\(institution.name)」名下；之后给这个学生排课可直接选择，不用重复填价。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            DashedDivider()

            if showOverride {
                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("本节单独改价（元 / 节）")
                    TextField("留空则按学生单价", text: $overridePriceText)
                        .keyboardType(.decimalPad)
                        .inputSurface()
                        .focused($focusedField, equals: .overridePrice)
                    Text("只影响这一节课；以后正常排课仍按学生单价计算。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                showOverride.toggle()
                if !showOverride {
                    overridePriceText = ""
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: showOverride ? "minus.circle" : "plus.circle")
                    Text(showOverride ? "取消本节单独改价" : "这一节要单独改价")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
            }
            .buttonStyle(.plain)
        }
    }

    private func priceInput(text: Binding<String>, focus: Field) -> some View {
        HStack(spacing: 8) {
            Text("¥")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            TextField("如：220", text: text)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: focus)
            Text("/ 节")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
        .inputSurface()
    }

    private func studentOptionTitle(_ student: Student) -> String {
        "\(student.displayName) · \(ScheduleEngine.currency(student.pricePerLesson)) / 节"
    }

    private var manageCard: some View {
        FormCard("管理课程") {
            if let batchID = session?.batchID, batchCount > 1 {
                Button {
                    showDeleteBatch = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                        Text("删除本批次全部 \(batchCount) 节")
                        Spacer()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                Text("这节课是通过批量添加生成的，同一批次共有 \(batchCount) 节。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            Button {
                showDeleteSingle = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "minus.circle")
                    Text("仅删除这一节")
                    Spacer()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            PrimaryActionButton(
                title: session == nil ? "添加课程" : "保存修改",
                action: submit
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(Theme.paper)
    }

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        if institutionID == nil {
            institutionID = store.data.institutions.first?.id
        }
        guard let institutionID else { return }
        let students = store.students(for: institutionID)

        if let studentID, let student = students.first(where: { $0.id == studentID }) {
            applyStudent(student)
            return
        }
        if let session {
            let normalized = session.studentName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            if let matched = students.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }) {
                applyStudent(matched)
                return
            }
            studentID = nil
            studentName = session.studentName
            if studentPriceText.isEmpty {
                let fallback = session.customPrice
                    ?? store.institution(for: institutionID)?.pricePerLesson
                    ?? .zero
                studentPriceText = ScheduleEngine.plainString(fallback)
            }
            return
        }

        if let first = students.first {
            applyStudent(first)
        } else {
            studentID = nil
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

    private func selectInstitution(_ newID: UUID?) {
        guard newID != institutionID else { return }
        institutionID = newID
        overridePriceText = ""
        showOverride = false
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
        overridePriceText = ""
        showOverride = false
        if let newID, let student = institutionStudents.first(where: { $0.id == newID }) {
            applyStudent(student)
        } else {
            studentName = ""
            studentGrade = ""
            studentPriceText = ""
        }
    }

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func deleteSingle() {
        guard let session else { return }
        store.deleteSession(session.id)
        dismiss()
    }

    private func deleteWholeBatch() {
        guard let batchID = session?.batchID else { return }
        store.deleteBatch(batchID)
        dismiss()
    }

    private func submit() {
        focusedField = nil
        guard let institutionID, let institution = store.institution(for: institutionID) else {
            fail("请先添加并选择机构。")
            return
        }

        let start = ScheduleEngine.minutesFromTime(startTime)
        let end = ScheduleEngine.minutesFromTime(endTime)
        guard end > start else {
            fail("结束时间要晚于开始时间。")
            return
        }

        let trimmedPrice = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let studentPrice = ScheduleEngine.parsePrice(trimmedPrice), studentPrice > 0 else {
            fail("该学生的每节课单价需要是大于 0 的数字。")
            return
        }

        let studentToSave: Student
        if let selectedStudent {
            var updated = selectedStudent
            updated.pricePerLesson = studentPrice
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
                pricePerLesson: studentPrice
            )
        }

        var customPrice: Decimal?
        if showOverride {
            let trimmedOverride = overridePriceText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedOverride.isEmpty {
                guard let parsed = ScheduleEngine.parsePrice(trimmedOverride), parsed > 0 else {
                    fail("本节单独改价需要是大于 0 的数字，或者留空按学生单价计算。")
                    return
                }
                customPrice = parsed
            }
        }

        guard let periodIndex = ScheduleEngine.periodIndex(
            forStartMinutes: start,
            in: store.data.periods
        ) else {
            fail("课表还没有可用时段。")
            return
        }
        let period = store.data.periods[periodIndex]
        let dateKey = ScheduleEngine.dateKey(from: selectedDate)

        if let conflict = store.conflictingSession(
            date: dateKey,
            periodID: period.id,
            excluding: session?.id
        ) {
            fail("\(ScheduleEngine.dayTitle(selectedDate)) 第\(periodIndex + 1)节已有「\(conflict.studentName)」，请调整日期或时间。")
            return
        }

        let trimmedRoom = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        let updated = CourseSession(
            id: session?.id ?? UUID(),
            batchID: session?.batchID,
            date: dateKey,
            periodID: period.id,
            startMinutes: start,
            endMinutes: end,
            institutionID: institution.id,
            studentName: studentToSave.name,
            roomName: trimmedRoom.isEmpty ? nil : trimmedRoom,
            customPrice: customPrice,
            studentID: studentToSave.id,
            timetableID: targetTimetableID
        )
        store.saveStudentAndSession(studentToSave, session: updated)
        dismiss()
    }
}