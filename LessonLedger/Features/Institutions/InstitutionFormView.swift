import SwiftUI

struct InstitutionFormView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let institution: Institution?

    @State private var name: String
    @State private var priceText: String
    @State private var payday: Payday
    @State private var colorIndex: Int
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showDeleteConfirm = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name
        case price
    }

    init(institution: Institution? = nil, suggestedColorIndex: Int = 0) {
        self.institution = institution
        _name = State(initialValue: institution?.name ?? "")
        _priceText = State(initialValue: institution.map { ScheduleEngine.plainString($0.pricePerLesson) } ?? "")
        _payday = State(initialValue: institution?.payday ?? .first)
        _colorIndex = State(initialValue: institution?.colorIndex ?? suggestedColorIndex)
    }

    private var colorColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)
    }

    private var linkedSessionCount: Int {
        guard let institution else { return 0 }
        return store.sessionCount(for: institution.id)
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: institution == nil ? "新增机构" : "编辑机构",
                        subtitle: "单价和发薪日会用于课表课时费与月度结算"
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

                    FormCard("每节课单价") {
                        HStack(spacing: 8) {
                            Text("¥")
                                .font(.headline)
                                .foregroundStyle(Theme.textSecondary)
                            TextField("如：220", text: $priceText)
                                .keyboardType(.decimalPad)
                                .focused($focusedField, equals: .price)
                            Text("/ 节")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        .inputSurface()

                        Text("按每节课计费，不按小时折算。单节课程还可以在编辑时单独设置这一节的单价。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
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
                        Text("课表中的课程格会使用机构颜色，方便一眼看出要去哪家机构。")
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

                            if linkedSessionCount > 0 {
                                Text("该机构下已有 \(linkedSessionCount) 节排课，删除机构会同时删除这些课程，并影响对应月份的结算。")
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
                 ? "会同时删除该机构下的 \(linkedSessionCount) 节已排课程，且无法撤销。"
                 : "删除后无法撤销，但不会影响其他机构。")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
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

        guard let price = ScheduleEngine.parsePrice(priceText), price > 0 else {
            fail("每节课单价需要是大于 0 的数字。")
            return
        }

        let saved = Institution(
            id: institution?.id ?? UUID(),
            name: trimmedName,
            payday: payday,
            pricePerLesson: price,
            colorIndex: colorIndex
        )
        store.saveInstitution(saved)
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