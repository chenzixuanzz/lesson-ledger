import SwiftUI

private struct StudentDraft: Identifiable {
    let id: UUID
    var name: String
    var grade: String
    var priceText: String
}

struct InstitutionFormView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let institution: Institution?
    private let institutionID: UUID

    @State private var name: String
    @State private var payday: Payday
    @State private var colorIndex: Int
    @State private var studentDrafts: [StudentDraft]
    @State private var originalStudentIDs: Set<UUID>
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showDeleteConfirm = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case studentName(UUID)
        case studentGrade(UUID)
        case studentPrice(UUID)
    }

    init(
        institution: Institution? = nil,
        suggestedColorIndex: Int = 0,
        existingStudents: [Student] = []
    ) {
        self.institution = institution
        self.institutionID = institution?.id ?? UUID()
        _name = State(initialValue: institution?.name ?? "")
        _payday = State(initialValue: institution?.payday ?? .first)
        _colorIndex = State(initialValue: institution?.colorIndex ?? suggestedColorIndex)
        _studentDrafts = State(initialValue: existingStudents.map { student in
            StudentDraft(
                id: student.id,
                name: student.name,
                grade: student.grade ?? "",
                priceText: ScheduleEngine.plainString(student.pricePerLesson)
            )
        })
        _originalStudentIDs = State(initialValue: Set(existingStudents.map { $0.id }))
    }

    private var colorColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    }

    private var linkedSessionCount: Int {
        guard let institution else { return 0 }
        return store.sessionCount(for: institution.id)
    }

    private var linkedStudentCount: Int {
        guard let institution else { return 0 }
        return store.studentCount(for: institution.id)
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: institution == nil ? "新增机构" : "编辑机构",
                        subtitle: "设置发薪日，并为机构里的每位学生分别设置每小时单价"
                    ) {
                        dismiss()
                    }

                    FormCard("机构名称") {
                        TextField("如：启航教育", text: $name)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .inputSurface()
                            .focused($focusedField, equals: .name)
                    }

                    FormCard("学生与课时费") {
                        studentSection
                    }

                    FormCard("每月发薪日") {
                        HStack(spacing: 10) {
                            ForEach(Payday.allCases) { option in
                                paydayButton(option)
                            }
                        }

                        Text("例：12月1日发薪统计11月1日–11月30日；12月15日发薪统计11月15日–12月14日。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    FormCard("机构颜色") {
                        LazyVGrid(columns: colorColumns, spacing: 8) {
                            ForEach(0..<Theme.institutionPalette.count, id: \.self) { index in
                                colorButton(index)
                            }
                        }
                        Text("挂靠在本机构、且没有单独选颜色的学生，课表里会跟着机构颜色；学生也可以在「编辑学生」里单独选颜色。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if institution != nil {
                        FormCard("管理机构") {
                            Button {
                                showDeleteConfirm = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "trash")
                                    Text("删除这家机构")
                                    Spacer()
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.danger)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)

                            if linkedSessionCount > 0 || linkedStudentCount > 0 {
                                Text("该机构下已有 \(linkedStudentCount) 位学生、\(linkedSessionCount) 节排课；删除机构会同时删除这些学生和课程，并影响对应月份的结算。")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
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
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                PrimaryActionButton(
                    title: institution == nil ? "添加机构" : "保存修改",
                    action: save
                )
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 8)
            }
            .background(Theme.paper)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
            }
        }
        .alert("无法保存", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .alert("删除这家机构？", isPresented: $showDeleteConfirm) {
            Button("删除机构", role: .destructive) {
                deleteInstitution()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(linkedSessionCount > 0
                 ? "会同时删除该机构下的 \(linkedStudentCount) 位学生和 \(linkedSessionCount) 节已排课程，且无法撤销。"
                 : (linkedStudentCount > 0
                    ? "会同时删除该机构下的 \(linkedStudentCount) 位学生，且无法撤销。"
                    : "删除后无法撤销，但不会影响其他机构。"))
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder
    private var studentSection: some View {
        if studentDrafts.isEmpty {
            Text("还没有学生。点击下方「添加学生」，填写学生姓名和该学生的每小时单价。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 14) {
                ForEach($studentDrafts) { draft in
                    studentDraftRow(draft: draft)
                }
            }
        }

        Button {
            addDraft()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus.circle.fill")
                Text("添加学生")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surfaceMuted)
            )
        }
        .buttonStyle(.plain)

        Text("同一个机构可以有多位学生，每位学生有自己的每小时单价；每节课按实际时长自动折算节价，结算时分别计算。")
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func studentDraftRow(draft: Binding<StudentDraft>) -> some View {
        let id = draft.wrappedValue.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField("学生姓名（如：陈一诺）", text: draft.name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .studentName(id))

                Button {
                    removeDraft(id: id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(width: 44, height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.dangerSoft)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除学生")
            }

            HStack(spacing: 8) {
                TextField("年级 / 备注（可选）", text: draft.grade)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .studentGrade(id))

                HStack(spacing: 4) {
                    Text("¥")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    TextField("时薪", text: draft.priceText)
                        .keyboardType(.decimalPad)
                        .focused($focusedField, equals: .studentPrice(id))
                    Text("/ 小时")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                .inputSurface()
                .frame(width: 164)
            }
        }
    }

    private func addDraft() {
        focusedField = nil
        studentDrafts.append(StudentDraft(id: UUID(), name: "", grade: "", priceText: ""))
    }

    private func removeDraft(id: UUID) {
        focusedField = nil
        studentDrafts.removeAll { $0.id == id }
    }

    private func paydayButton(_ option: Payday) -> some View {
        let isSelected = payday == option
        return Button {
            payday = option
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                Text(option.title)
                    .font(.subheadline.weight(.semibold))
                Text(option.cycleDescription)
                    .font(.caption2)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isSelected ? Color.white : Theme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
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

    private func colorButton(_ index: Int) -> some View {
        let isSelected = colorIndex == index
        let color = Theme.institutionColor(index)
        return Button {
            colorIndex = index
        } label: {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Circle()
                            .stroke(isSelected ? Theme.ink : Color.clear, lineWidth: 2)
                            .padding(-4)
                    )
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 42)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("机构颜色 \(index + 1)")
    }

    private func save() {
        focusedField = nil

        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            fail("请填写机构名称。")
            return
        }

        var studentsToSave: [Student] = []
        var seenNames: Set<String> = []
        for (index, draft) in studentDrafts.enumerated() {
            let studentName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !studentName.isEmpty else {
                fail("请填写第 \(index + 1) 位学生的姓名，或点击右侧删除按钮移除多余的一栏。")
                return
            }
            guard let price = ScheduleEngine.parsePrice(draft.priceText), price > 0 else {
                fail("请填写「\(studentName)」的每小时单价（大于 0 的数字）。")
                return
            }
            let normalized = studentName.lowercased()
            guard !seenNames.contains(normalized) else {
                fail("学生「\(studentName)」重复了，请合并为一位学生。")
                return
            }
            seenNames.insert(normalized)
            let grade = draft.grade.trimmingCharacters(in: .whitespacesAndNewlines)
            studentsToSave.append(
                Student(
                    id: draft.id,
                    institutionID: institutionID,
                    name: studentName,
                    grade: grade.isEmpty ? nil : grade,
                    pricePerLesson: price
                )
            )
        }

        let fallbackPrice = studentsToSave.first?.pricePerLesson
            ?? institution?.pricePerLesson
            ?? 0

        let saved = Institution(
            id: institutionID,
            name: trimmedName,
            payday: payday,
            pricePerLesson: fallbackPrice,
            colorIndex: colorIndex
        )

        let currentIDs = Set(studentDrafts.map { $0.id })
        let deletedIDs = Array(originalStudentIDs.subtracting(currentIDs))
        store.saveInstitution(saved, students: studentsToSave, deletedStudentIDs: deletedIDs)
        dismiss()
    }

    private func deleteInstitution() {
        guard let institution else { return }
        store.deleteInstitution(institution.id)
        dismiss()
    }

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }
}