import SwiftUI

struct TermSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var startDate: Date
    @State private var totalWeeks: Int
    @State private var showError = false
    @State private var errorMessage = ""
    @FocusState private var nameFocused: Bool

    init(name: String, startDate: Date, totalWeeks: Int) {
        _name = State(initialValue: name)
        _startDate = State(initialValue: startDate)
        _totalWeeks = State(initialValue: max(1, totalWeeks))
    }

    private var normalizedStart: Date {
        ScheduleEngine.startOfWeek(for: startDate)
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "学期设置",
                        subtitle: "用来计算当前是第几周，以及批量添加时可选哪些周次"
                    ) {
                        dismiss()
                    }

                    FormCard("学期名称") {
                        TextField("如：2026年秋", text: $name)
                            .inputSurface()
                            .focused($nameFocused)
                    }

                    FormCard("第1周开始日期") {
                        HStack {
                            Text("开始日期")
                                .font(.subheadline)
                                .foregroundStyle(Theme.textPrimary)
                            Spacer()
                            DatePicker(
                                "第1周开始日期",
                                selection: $startDate,
                                displayedComponents: .date
                            )
                            .labelsHidden()
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                        }
                        Text("会自动对齐到该日期所在周的周一，当前对齐为 \(ScheduleEngine.dayTitle(normalizedStart))。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    FormCard("学期总周数") {
                        Stepper(value: $totalWeeks, in: 1...30) {
                            HStack {
                                Text("总周数")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("\(totalWeeks) 周")
                                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textPrimary)
                            }
                        }
                        Text("批量添加时，会列出第 1 到第 \(totalWeeks) 周供勾选。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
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
                PrimaryActionButton(title: "保存设置", action: save)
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
                    nameFocused = false
                }
            }
        }
        .alert("无法保存", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func save() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请填写学期名称。"
            showError = true
            return
        }
        store.updateSemester(name: trimmed, startDate: normalizedStart, totalWeeks: totalWeeks)
        dismiss()
    }
}