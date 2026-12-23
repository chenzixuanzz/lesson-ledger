import SwiftUI

struct FreeSlot: Identifiable, Hashable {
    let dateKey: String
    let periodID: UUID
    let startMinutes: Int
    let endMinutes: Int

    var id: String { key }

    var key: String {
        "\(dateKey)|\(periodID.uuidString)"
    }

    var dateTitle: String {
        guard let date = ScheduleEngine.date(fromKey: dateKey) else { return dateKey }
        return "\(ScheduleEngine.dayTitle(date)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: date)))"
    }

    var timeText: String {
        "\(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
    }
}

private struct FreeDayGroup: Identifiable {
    let dateKey: String
    var slots: [FreeSlot]
    var id: String { dateKey }

    var dateTitle: String {
        guard let date = ScheduleEngine.date(fromKey: dateKey) else { return dateKey }
        return "\(ScheduleEngine.dayTitle(date)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: date)))"
    }
}

struct FreeAddView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let slots: [FreeSlot]
    let onSaved: (Date) -> Void

    @State private var institutionID: UUID?
    @State private var roomName: String = ""
    @State private var studentID: UUID?
    @State private var studentName: String = ""
    @State private var studentGrade: String = ""
    @State private var studentPriceText: String = ""
    @State private var privatePayday: Payday = .first
    @State private var startTime: Date = Date()
    @State private var durationMinutes: Int = 60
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

    private var sortedSlots: [FreeSlot] {
        slots.sorted { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey < rhs.dateKey }
            return lhs.startMinutes < rhs.startMinutes
        }
    }

    private var groupedSlots: [FreeDayGroup] {
        var groups: [FreeDayGroup] = []
        for slot in sortedSlots {
            if let index = groups.firstIndex(where: { $0.dateKey == slot.dateKey }) {
                groups[index].slots.append(slot)
            } else {
                groups.append(FreeDayGroup(dateKey: slot.dateKey, slots: [slot]))
            }
        }
        return groups
    }

    private var selectedInstitution: Institution? {
        guard let institutionID else { return nil }
        return store.institution(for: institutionID)
    }

    private var selectedStudent: Student? {
        guard let studentID else { return nil }
        return store.student(for: studentID)
    }

    private var affiliationName: String {
        selectedInstitution?.name ?? "独立学生"
    }

    private var canSubmit: Bool {
        !slots.isEmpty && timeFitsInDay
    }

    // MARK: - Time

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        min(23 * 60 + 59, startMinutes + durationMinutes)
    }

    private var newTimeText: String {
        "\(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
    }

    private var timeFitsInDay: Bool {
        startMinutes + durationMinutes <= 23 * 60 + 59
    }

    /// 开始时间能对应到课表里的哪个时段格子。
    private var matchedPeriod: PeriodSlot? {
        guard let index = ScheduleEngine.periodIndex(
            forStartMinutes: startMinutes,
            in: store.data.periods
        ) else { return nil }
        return store.data.periods[index]
    }

    /// 勾选的格子统一套用新的开始时间与时长；
    /// 开始时间能对上某个时段时放到对应格子，对不上就保留原勾选格子、只改时间。
    private var effectiveSlots: [FreeSlot] {
        sortedSlots.map { slot in
            FreeSlot(
                dateKey: slot.dateKey,
                periodID: matchedPeriod?.id ?? slot.periodID,
                startMinutes: startMinutes,
                endMinutes: endMinutes
            )
        }
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "自由添加",
                        subtitle: "已在课表上勾选 \(slots.count) 节。先确认学生与每小时单价，再设置统一的上课时间与时长；每节会按实际时长自动算出节价并一起生成。"
                    ) {
                        dismiss()
                    }

                    if slots.isEmpty {
                        EmptyStateView(
                            icon: "hand.tap",
                            title: "还没有勾选课程",
                            message: "请回到课表，在「自由添加」模式中点选空白格子。"
                        )
                    } else {
                        lessonCard
                        timeCard
                        slotsCard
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
            if !slots.isEmpty {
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

    // MARK: - Time card

    private var timeCard: some View {
        FormCard("上课时间与时长") {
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
                durationPill(minutes: 60, title: "一小时")
                durationPill(minutes: 90, title: "一个半小时")
                durationPill(minutes: 120, title: "两小时")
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

            if !timeFitsInDay {
                Text("开始时间太晚，结束时间会超过 23:59，请把开始时间往前提。")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let matchedPeriod {
                let periodIndex = store.data.periods.firstIndex { $0.id == matchedPeriod.id } ?? 0
                Text("开始时间对应课表第\(periodIndex + 1)节（\(ScheduleEngine.timeText(minutes: matchedPeriod.startMinutes))–\(ScheduleEngine.timeText(minutes: matchedPeriod.endMinutes))），课程会放到对应的格子，格子里显示实际时间 \(newTimeText)。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("课表里没有以 \(ScheduleEngine.timeText(minutes: startMinutes)) 开头的时段，课程会保留在你勾选的格子里，格子里显示实际时间 \(newTimeText)。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text("勾选的 \(sortedSlots.count) 节课会统一用这个时间；试课一小时、常规一个半小时、加长两小时可直接点选。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func durationPill(minutes: Int, title: String) -> some View {
        SelectionPill(
            title: title,
            isSelected: durationMinutes == minutes
        ) {
            durationMinutes = minutes
        }
    }

    // MARK: - Selected slots

    private var slotsCard: some View {
        FormCard("已选课程") {
            HStack(alignment: .firstTextBaseline) {
                Text("共 \(sortedSlots.count) 节 · \(groupedSlots.count) 天")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text(newTimeText)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(spacing: 9) {
                ForEach(groupedSlots) { group in
                    HStack(alignment: .top, spacing: 10) {
                        Text(group.dateTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 88, alignment: .leading)

                        Text("\(group.slots.count) 节 · \(newTimeText)")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 0)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.paper)
            )

            Text("每一节都会按上面设置的时间生成，并归到当前课表「\(store.data.activeTimetable.name)」。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Institution, student, price

    private var lessonCard: some View {
        FormCard("学生与课时费") {
            VStack(alignment: .leading, spacing: 9) {
                FieldLabel("学生")
                StudentPickerList(studentID: $studentID) { newID in
                    selectStudent(newID)
                }
            }

            if let selectedStudent {
                Text(affiliationSummary(for: selectedStudent))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 7) {
                    FieldLabel("每小时单价")
                    priceInput
                    Text("修改后会同步更新这位学生的每小时单价；这次勾选的课程会逐节按实际时长折算成每节费用。要更换归属机构，请到「学生与机构」页编辑这位学生。")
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

    // MARK: - Preview

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("本次将生成")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.onInkMuted)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(sortedSlots.count)")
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
                title: "生成 \(sortedSlots.count) 节课",
                isEnabled: canSubmit,
                action: submit
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(Theme.paper)
    }

    private var previewSubtitle: String {
        var text = "共 \(groupedSlots.count) 天 · \(sortedSlots.count) 节"
        let who = selectedStudent?.displayName ?? studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !who.isEmpty {
            text += " · \(who)"
        }
        return text
    }

    private var estimateText: String? {
        guard !sortedSlots.isEmpty else { return nil }
        let trimmed = studentPriceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let hourlyRate = ScheduleEngine.parsePrice(trimmed), hourlyRate > 0 else { return nil }
        let total = effectiveSlots.reduce(Decimal.zero) { partial, slot in
            partial + ScheduleEngine.sessionPrice(
                hourlyRate: hourlyRate,
                startMinutes: slot.startMinutes,
                endMinutes: slot.endMinutes
            )
        }
        return "\(ScheduleEngine.currency(hourlyRate))/小时 · 逐节按实际时长折算 · 共 \(sortedSlots.count) 节 = \(ScheduleEngine.currency(total))"
    }

    // MARK: - Actions

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        if let firstSlot = sortedSlots.first {
            startTime = ScheduleEngine.dateForTime(minutes: firstSlot.startMinutes)
            durationMinutes = max(30, firstSlot.endMinutes - firstSlot.startMinutes)
        }
        if let firstStudent = store.allStudents.first {
            applyStudent(firstStudent)
        }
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

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func submit() {
        focusedField = nil
        guard !sortedSlots.isEmpty else {
            fail("还没有勾选课程，请回到课表点选空白格子。")
            return
        }
        guard timeFitsInDay else {
            fail("开始时间太晚，结束时间会超过 23:59，请把开始时间往前提。")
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

        var conflicts: [String] = []
        for slot in effectiveSlots {
            if let existing = store.conflictingSession(date: slot.dateKey, periodID: slot.periodID) {
                conflicts.append("\(slot.dateTitle) \(slot.timeText) 已有「\(existing.studentName)」")
            }
        }
        if !conflicts.isEmpty {
            let shown = conflicts.prefix(4).joined(separator: "；")
            let suffix = conflicts.count > 4 ? " 等 \(conflicts.count) 处冲突" : ""
            fail("以下时间已经排课：\(shown)\(suffix)。请取消对应勾选后再生成。")
            return
        }

        let batchID = UUID()
        let timetableID = store.data.activeTimetableID
        let trimmedRoom = roomName.trimmingCharacters(in: .whitespacesAndNewlines)
        let sessionRoom: String? = trimmedRoom.isEmpty ? nil : trimmedRoom
        let sessions = effectiveSlots.map { slot in
            CourseSession(
                batchID: batchID,
                date: slot.dateKey,
                periodID: slot.periodID,
                startMinutes: slot.startMinutes,
                endMinutes: slot.endMinutes,
                institutionID: studentToSave.institutionID,
                studentName: studentToSave.name,
                roomName: sessionRoom,
                customPrice: nil,
                studentID: studentToSave.id,
                timetableID: timetableID
            )
        }

        store.saveStudentAndAddSessions(studentToSave, sessions: sessions)
        if let first = sortedSlots.first, let firstDate = ScheduleEngine.date(fromKey: first.dateKey) {
            onSaved(firstDate)
        }
        dismiss()
    }
}