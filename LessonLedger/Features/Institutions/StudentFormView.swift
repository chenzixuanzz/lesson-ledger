import SwiftUI

struct StudentFormView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let student: Student?

    @State private var name: String
    @State private var grade: String
    @State private var priceText: String
    @State private var institutionID: UUID?
    @State private var privatePayday: Payday
    @State private var colorIndex: Int
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showDeleteConfirm = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case grade
        case price
    }

    init(student: Student? = nil) {
        self.student = student
        _name = State(initialValue: student?.name ?? "")
        _grade = State(initialValue: student?.grade ?? "")
        _priceText = State(initialValue: student.map { ScheduleEngine.plainString($0.pricePerLesson) } ?? "")
        _institutionID = State(initialValue: student?.institutionID)
        _privatePayday = State(initialValue: student?.effectivePayday ?? .first)
        let initialColor: Int
        if let student {
            initialColor = student.colorIndex ?? Theme.stableColorIndex(for: student.name)
        } else {
            initialColor = Int.random(in: 0..<Theme.institutionPalette.count)
        }
        _colorIndex = State(initialValue: initialColor)
    }

    private var colorColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 6)
    }

    private var selectedInstitution: Institution? {
        guard let institutionID else { return nil }
        return store.institution(for: institutionID)
    }

    private var affiliationScopeName: String {
        selectedInstitution?.name ?? "独立学生"
    }

    private var sessionCount: Int {
        guard let student else { return 0 }
        return store.sessionCount(forStudent: student.id)
    }

    private var screenTitle: String {
        student == nil ? "添加学生" : "编辑学生"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: screenTitle,
                        subtitle: "先填学生姓名和每小时单价，再选择是否挂靠某个机构；不挂靠也完全可以。"
                    ) {
                        dismiss()
                    }

                    FormCard("学生信息") {
                        VStack(alignment: .leading, spacing: 7) {
                            FieldLabel("学生姓名")
                            TextField("如：陈一诺", text: $name)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .inputSurface()
                                .focused($focusedField, equals: .name)
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            FieldLabel("年级 / 备注（可选）")
                            TextField("如：初二", text: $grade)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .inputSurface()
                                .focused($focusedField, equals: .grade)
                        }

                        VStack(alignment: .leading, spacing: 7) {
                            FieldLabel("每小时单价")
                            HStack(spacing: 8) {
                                Text("¥")
                                    .font(.headline)
                                    .foregroundStyle(Theme.textSecondary)
                                TextField("如：220", text: $priceText)
                                    .keyboardType(.decimalPad)
                                    .focused($focusedField, equals: .price)
                                Text("/ 小时")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            .inputSurface()
                            Text("每节课会按「每小时单价 × 本节实际时长」自动计算节价：1 小时、1.5 小时、2 小时的课会自动算出不同金额；某一节要单独改价也可以。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    FormCard("课表颜色") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("选一个显眼的颜色，课表里这位学生的课就用这个颜色；可以随时回来更换。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)

                            LazyVGrid(columns: colorColumns, spacing: 9) {
                                ForEach(0..<Theme.institutionPalette.count, id: \.self) { index in
                                    studentColorButton(index)
                                }
                            }
                        }
                    }

                    FormCard("挂靠机构（可选）") {
                        VStack(spacing: 10) {
                            affiliationRow(
                                icon: "person.fill",
                                title: "不挂靠机构（独立学生）",
                                subtitle: "家长直接结算，结算时按学生姓名单独列一张卡片，同样支持每月 1 号或 15 号周期。",
                                selected: institutionID == nil
                            ) {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    institutionID = nil
                                }
                            }

                            ForEach(store.data.institutions) { institution in
                                affiliationRow(
                                    icon: "building.2.fill",
                                    title: institution.name,
                                    subtitle: "\(institution.payday.title)发薪 · \(institution.payday.cycleDescription)",
                                    selected: institutionID == institution.id
                                ) {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        institutionID = institution.id
                                    }
                                }
                            }
                        }

                        if let institution = selectedInstitution {
                            Text("这位学生挂靠在「\(institution.name)」名下，结算时归到该机构，并跟随机构的\(institution.payday.title)发薪日统一汇总。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                FieldLabel("独立学生的结算发薪日")
                                HStack(spacing: 10) {
                                    ForEach(Payday.allCases) { option in
                                        paydayButton(option)
                                    }
                                }
                                Text("独立学生的课时费由家长直接结算，不经过机构；结算页会直接显示学生姓名「\(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "学生姓名" : name)」，按这里的发薪日自动汇总。")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        if student != nil {
                            Text("修改挂靠关系后，这位学生已排的课程会同步归到新的归属（独立学生或新机构），结算卡片也会随之调整。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if student != nil {
                        FormCard("管理学生") {
                            Button {
                                showDeleteConfirm = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "trash")
                                    Text("删除这位学生")
                                    Spacer()
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.danger)
                                .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)

                            if sessionCount > 0 {
                                Text("该学生已有 \(sessionCount) 节排课。删除学生档案后，已排课程会保留，并按原来的节价继续显示与结算。")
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
                    title: student == nil ? "添加学生" : "保存修改",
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
        .alert("删除这位学生？", isPresented: $showDeleteConfirm) {
            Button("删除学生", role: .destructive) {
                deleteStudent()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(sessionCount > 0
                 ? "已排的 \(sessionCount) 节课会保留，并按原来的节价继续显示与结算；学生档案删除后无法撤销。"
                 : "删除后无法撤销，但不会影响其他学生和课程。")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Components

    private func affiliationRow(
        icon: String,
        title: String,
        subtitle: String,
        selected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selected ? Theme.ink : Theme.surfaceMuted)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(selected ? Color.white : Theme.ink)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(selected ? Theme.ink : Theme.textSecondary.opacity(0.35))
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(selected ? Theme.accentWarmSurface : Theme.paper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(selected ? Theme.accentWarmLine : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func studentColorButton(_ index: Int) -> some View {
        let selected = colorIndex == index
        let color = Theme.institutionColor(index)
        return Button {
            withAnimation(.easeInOut(duration: 0.12)) {
                colorIndex = index
            }
        } label: {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Circle()
                            .stroke(Color.white, lineWidth: selected ? 3 : 0)
                    )
                    .shadow(color: color.opacity(0.25), radius: selected ? 4 : 1, x: 0, y: 1)

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("颜色 \(index + 1)\(selected ? "，已选中" : "")")
    }

    private func paydayButton(_ option: Payday) -> some View {
        let isSelected = privatePayday == option
        return Button {
            privatePayday = option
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

    // MARK: - Actions

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func save() {
        focusedField = nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            fail("请填写学生姓名。")
            return
        }
        guard let price = ScheduleEngine.parsePrice(priceText), price > 0 else {
            fail("请填写这位学生的每小时单价（大于 0 的数字）。")
            return
        }

        let peers = store.students(forAffiliation: institutionID).filter { $0.id != student?.id }
        let normalized = trimmedName.lowercased()
        if peers.contains(where: {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
        }) {
            fail("\(affiliationScopeName)里已经有学生「\(trimmedName)」。如果同名学生属于不同机构，可以换一个挂靠机构；同一归属下请合并为一位学生。")
            return
        }

        let trimmedGrade = grade.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = Student(
            id: student?.id ?? UUID(),
            institutionID: institutionID,
            name: trimmedName,
            grade: trimmedGrade.isEmpty ? nil : trimmedGrade,
            pricePerLesson: price,
            privatePayday: institutionID == nil ? privatePayday : nil,
            colorIndex: colorIndex
        )
        store.saveStudent(saved)
        dismiss()
    }

    private func deleteStudent() {
        guard let student else { return }
        store.deleteStudent(student.id)
        dismiss()
    }
}