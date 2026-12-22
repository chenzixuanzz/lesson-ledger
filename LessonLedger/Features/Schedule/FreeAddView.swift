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

    private var institutionStudents: [Student] {
        guard let institutionID else { return [] }
        return store.students(for: institutionID)
    }

    private var selectedStudent: Student? {
        guard let studentID else { return nil }
        return institutionStudents.first { $0.id == studentID }
    }

    private var canSubmit: Bool {
        !slots.isEmpty && institutionID != nil
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "自由添加",
                        subtitle: "已在课表上勾选 \(slots.count) 节，填一次机构、学生和价格，就能一起生成。适合国庆长假、寒暑假连续上课。"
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
                        slotsCard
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

    // MARK: - Selected slots

    private var slotsCard: some View {
        FormCard("已选课程") {
            HStack(alignment: .firstTextBaseline) {
                Text("共 \(sortedSlots.count) 节 · \(groupedSlots.count) 天")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Text("按格子时段生成")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(spacing: 9) {
                ForEach(groupedSlots) { group in
                    HStack(alignment: .top, spacing: 10) {
                        Text(group.dateTitle)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(width: 88, alignment: .leading)

                        Text(group.slots.map(\.timeText).joined(separator: "、"))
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

            Text("每一节都会按课表格子对应的时段生成，并归到当前课表「\(store.data.activeTimetable.name)」。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Institution, student, price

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
                    Text("修改后会同步更新这位学生的每节课单价；这次勾选的课程都按该单价结算。")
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
                        Text("保存后会自动归到「\(institution.name)」名下，并记为该学生的每节课单价。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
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
        guard let unitPrice = ScheduleEngine.parsePrice(trimmed), unitPrice > 0 else { return nil }
        let total = unitPrice * Decimal(sortedSlots.count)
        return "按 \(ScheduleEngine.currency(unitPrice)) / 节 × \(sortedSlots.count) 节 = \(ScheduleEngine.currency(total))"
    }

    // MARK: - Actions

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        if let firstInstitution = store.data.institutions.first?.id {
            selectInstitution(firstInstitution)
        }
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
        guard let institutionID, let institution = store.institution(for: institutionID) else {
            fail("请先添加并选择机构。")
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

        var conflicts: [String] = []
        for slot in sortedSlots {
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
        let sessions = sortedSlots.map { slot in
            CourseSession(
                batchID: batchID,
                date: slot.dateKey,
                periodID: slot.periodID,
                startMinutes: slot.startMinutes,
                endMinutes: slot.endMinutes,
                institutionID: institution.id,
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