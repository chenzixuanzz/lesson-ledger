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
    @State private var privatePayday: Payday = .first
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

    private var sessionDurationMinutes: Int {
        max(0, endMinutes - startMinutes)
    }

    private var hasActiveOverride: Bool {
        guard showOverride else { return false }
        return !overridePriceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var computedSessionPrice: Decimal? {
        guard sessionDurationMinutes > 0 else { return nil }
        if hasActiveOverride {
            guard let parsed = ScheduleEngine.parsePrice(overridePriceText), parsed > 0 else { return nil }
            return parsed
        }
        let trimmed = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let hourlyRate = ScheduleEngine.parsePrice(trimmed), hourlyRate > 0 else { return nil }
        return ScheduleEngine.sessionPrice(
            hourlyRate: hourlyRate,
            startMinutes: startMinutes,
            endMinutes: endMinutes
        )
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

    private var selectedStudent: Student? {
        guard let studentID else { return nil }
        return store.student(for: studentID)
    }

    private var affiliationName: String {
        selectedInstitution?.name ?? "独立学生"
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

                    lessonCard
                    dateTimeCard
                    if session != nil {
                        manageCard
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
        FormCard(session == nil ? "上课日期与时间" : "日期与时间（仅这一节）") {
            Text(session == nil
                 ? "已自动带入你点击的那一天和时间，可直接微调；只添加到「\(targetTimetableName)」的这一周这一节，不会生成其他周的课。"
                 : "修改日期或时间只调整这一节课，不会影响同批次其他周的固定课；如果要整体改每周时间，请返回课表点这节课选「整体调整每周时间」。")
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
                    priceInput(text: $studentPriceText, focus: .studentPrice)
                    Text("修改后会同步更新这位学生的每小时单价；以后给他排课会按「每小时单价 × 本节实际时长」自动算节价。要更换归属机构，请到「学生与机构」页编辑这位学生。")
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
                    FieldLabel("每小时单价")
                    priceInput(text: $studentPriceText, focus: .studentPrice)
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

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本节课时费")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text(sessionDurationMinutes > 0
                         ? "按 \(ScheduleEngine.durationText(startMinutes: 0, endMinutes: sessionDurationMinutes)) 计算\(hasActiveOverride ? " · 本节单独改价" : " · 每小时单价自动折算")"
                         : "请先设置正确的开始和结束时间")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 8)
                Text(computedSessionPrice.map { ScheduleEngine.currency($0) } ?? "—")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Theme.accentSoft.opacity(0.6))
            )

            DashedDivider()

            if showOverride {
                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("本节单独改价（固定节价，元 / 节）")
                    TextField("留空则按每小时单价 × 本节时长计算", text: $overridePriceText)
                        .keyboardType(.decimalPad)
                        .inputSurface()
                        .focused($focusedField, equals: .overridePrice)
                    Text("只影响这一节课的最终金额；以后正常排课仍按学生每小时单价 × 实际时长计算。")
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
            TextField("如：200", text: text)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: focus)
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

        if let session {
            institutionID = session.institutionID
            if let studentID, let student = store.student(for: studentID) {
                applyStudent(student)
                return
            }
            let normalized = session.studentName
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let pool = store.students(forAffiliation: session.institutionID)
            if let matched = pool.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
            }) {
                applyStudent(matched)
                return
            }
            studentID = nil
            studentName = session.studentName
            if studentPriceText.isEmpty {
                let fallback: Decimal
                if let institutionID = session.institutionID,
                   let institution = store.institution(for: institutionID) {
                    fallback = institution.pricePerLesson
                } else if let custom = session.customPrice {
                    let minutes = max(1, session.endMinutes - session.startMinutes)
                    fallback = ScheduleEngine.roundedMoney(custom * Decimal(60) / Decimal(minutes))
                } else {
                    fallback = .zero
                }
                studentPriceText = fallback > 0 ? ScheduleEngine.plainString(fallback) : ""
            }
            return
        }

        if let firstStudent = store.allStudents.first {
            applyStudent(firstStudent)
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

    private func selectAffiliation(_ newID: UUID?) {
        institutionID = newID
    }

    private func selectStudent(_ newID: UUID?) {
        guard newID != studentID else { return }
        studentID = newID
        overridePriceText = ""
        showOverride = false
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

        let start = ScheduleEngine.minutesFromTime(startTime)
        let end = ScheduleEngine.minutesFromTime(endTime)
        guard end > start else {
            fail("结束时间要晚于开始时间。")
            return
        }

        let trimmedPrice = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let studentPrice = ScheduleEngine.parsePrice(trimmedPrice), studentPrice > 0 else {
            fail("该学生的每小时单价需要是大于 0 的数字。")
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
                pricePerLesson: studentPrice,
                privatePayday: institutionID == nil ? privatePayday : nil
            )
        }

        var customPrice: Decimal?
        if showOverride {
            let trimmedOverride = overridePriceText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedOverride.isEmpty {
                guard let parsed = ScheduleEngine.parsePrice(trimmedOverride), parsed > 0 else {
                    fail("本节单独改价需要是大于 0 的数字，或者留空按每小时单价 × 本节时长自动计算。")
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
            institutionID: studentToSave.institutionID,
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