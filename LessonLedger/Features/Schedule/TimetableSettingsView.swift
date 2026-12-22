import SwiftUI

private enum TimetableEditorMode: Identifiable {
    case create
    case edit(Timetable)

    var id: String {
        switch self {
        case .create:
            return "create"
        case .edit(let timetable):
            return timetable.id.uuidString
        }
    }

    var timetable: Timetable? {
        switch self {
        case .create:
            return nil
        case .edit(let timetable):
            return timetable
        }
    }
}

struct TimetableSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var startDate: Date = Date()
    @State private var totalWeeks: Int = 20
    @State private var loadedTimetableID: UUID?
    @State private var editorMode: TimetableEditorMode?
    @State private var pendingDelete: Timetable?
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private var normalizedStart: Date {
        ScheduleEngine.startOfWeek(for: startDate)
    }

    private var termEndDate: Date {
        let lastWeekStart = ScheduleEngine.addDays(normalizedStart, (max(1, totalWeeks) - 1) * 7)
        return ScheduleEngine.addDays(lastWeekStart, 6)
    }

    private var todayPositionText: String {
        let startKey = ScheduleEngine.dateKey(from: normalizedStart)
        let week = ScheduleEngine.weekNumber(for: Date(), semesterStartKey: startKey)
        if week < 1 {
            return "今天早于第 1 周"
        }
        if week > max(1, totalWeeks) {
            return "今天已超过最后一周"
        }
        return "今天在第 \(week) 周"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: "课表设置",
                        subtitle: "设置本学期有多少周，也可以新建学期、暑假等多个课表。"
                    ) {
                        dismiss()
                    }

                    activeEditorCard
                    timetableListCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 24)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryActionButton(title: "保存当前课表") {
                saveActive()
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Theme.paper.opacity(0.96))
        }
        .onAppear {
            loadActiveFields()
        }
        .onChange(of: store.data.activeTimetableID) { _, _ in
            loadActiveFields()
        }
        .onChange(of: store.data.timetables) { _, _ in
            if loadedTimetableID != store.data.activeTimetableID {
                loadActiveFields()
            }
        }
        .sheet(item: $editorMode, onDismiss: {
            loadActiveFields()
        }) { mode in
            TimetableEditorView(existing: mode.timetable)
                .environmentObject(store)
        }
        .confirmationDialog(
            "删除课表「\(pendingDelete?.name ?? "")」？",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("删除这个课表", role: .destructive) {
                confirmDelete()
            }
            Button("取消", role: .cancel) {
                pendingDelete = nil
            }
        } message: {
            Text("会同时删除这个课表里的全部课程，机构、学生和课时费不受影响。至少要保留一个课表。")
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { newValue in
                    if !newValue { errorMessage = nil }
                }
            )
        ) {
            Button("好", role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: - Active timetable editor

    private var activeEditorCard: some View {
        FormCard("正在编辑") {
            FieldLabel("课表名称")
            TextField("如：2026年秋、2027年暑假", text: $name)
                .focused($nameFocused)
                .submitLabel(.done)
                .inputSurface()

            FieldLabel("第 1 周开始日期")
            HStack(spacing: 12) {
                DatePicker("第 1 周开始日期", selection: $startDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("自动对齐到周一")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                    Text("\(ScheduleEngine.dayTitle(normalizedStart)) 开始")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.paper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("本学期总周数")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("决定第 1 周到第几周，批量添加和左右翻周都按这个范围")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Stepper(value: $totalWeeks, in: 1...60) {
                    Text("\(totalWeeks) 周")
                        .font(.subheadline.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                .fixedSize()
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("第 1 周 \(ScheduleEngine.dayTitle(normalizedStart)) 开始 · 第 \(totalWeeks) 周 \(ScheduleEngine.dayTitle(termEndDate)) 结束")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(todayPositionText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.accentSoft.opacity(0.6))
            )
        }
    }

    // MARK: - Timetable list

    private var timetableListCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("我的课表")
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text("\(store.data.timetables.count) 个")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }

            Text("点一下切换课表；点右侧「…」可以编辑或删除。每个课表的课程互相独立。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 8) {
                ForEach(store.data.timetables) { item in
                    timetableRow(item)
                }
            }

            Button {
                editorMode = .create
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    Text("新增课表（新学期 / 暑假）")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.paper)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 20)
    }

    private func timetableRow(_ item: Timetable) -> some View {
        let isActive = item.id == store.data.activeTimetableID
        let startLabel = ScheduleEngine.date(fromKey: item.startDate).map { ScheduleEngine.shortMonthDay($0) } ?? item.startDate
        return HStack(spacing: 6) {
            Button {
                guard !isActive else { return }
                store.setActiveTimetable(item.id)
                dismiss()
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isActive ? Theme.accentSoft : Theme.paper)
                        Image(systemName: isActive ? "calendar.circle.fill" : "calendar")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isActive ? Theme.accent : Theme.textSecondary)
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            if isActive {
                                Text("当前")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.accent))
                            }
                        }
                        Text("共 \(item.totalWeeks) 周 · 第1周 \(startLabel) 开始")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)

                    if !isActive {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.textSecondary.opacity(0.65))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                Button {
                    editorMode = .edit(item)
                } label: {
                    Label("编辑课表", systemImage: "pencil")
                }
                if store.data.timetables.count > 1 {
                    Button(role: .destructive) {
                        pendingDelete = item
                        showDeleteConfirm = true
                    } label: {
                        Label("删除课表", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.paper))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("更多操作，\(item.name)")
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isActive ? Theme.accentSoft.opacity(0.5) : Theme.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActive ? Theme.accent.opacity(0.35) : Theme.line, lineWidth: 1)
        )
    }

    // MARK: - Actions

    private func loadActiveFields() {
        let active = store.data.activeTimetable
        loadedTimetableID = active.id
        name = active.name
        startDate = ScheduleEngine.date(fromKey: active.startDate) ?? Date()
        totalWeeks = max(1, active.totalWeeks)
    }

    private func saveActive() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "课表名称不能为空，比如可以填「2026年秋」或「2027年暑假」。"
            return
        }
        let active = store.data.activeTimetable
        store.updateTimetable(
            Timetable(
                id: active.id,
                name: trimmed,
                startDate: ScheduleEngine.dateKey(from: normalizedStart),
                totalWeeks: totalWeeks
            )
        )
        dismiss()
    }

    private func confirmDelete() {
        guard let target = pendingDelete else { return }
        let deleted = store.deleteTimetable(target.id)
        pendingDelete = nil
        if !deleted {
            errorMessage = "至少要保留一个课表，不能删除最后一个课表。"
        }
        loadActiveFields()
    }
}

struct TimetableEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: Timetable?

    @State private var name: String
    @State private var startDate: Date
    @State private var totalWeeks: Int
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    init(existing: Timetable? = nil) {
        self.existing = existing
        if let existing {
            _name = State(initialValue: existing.name)
            _startDate = State(initialValue: ScheduleEngine.date(fromKey: existing.startDate) ?? Date())
            _totalWeeks = State(initialValue: max(1, existing.totalWeeks))
        } else {
            _name = State(initialValue: "")
            _startDate = State(initialValue: ScheduleEngine.startOfWeek(for: Date()))
            _totalWeeks = State(initialValue: 8)
        }
    }

    private var normalizedStart: Date {
        ScheduleEngine.startOfWeek(for: startDate)
    }

    private var termEndDate: Date {
        let lastWeekStart = ScheduleEngine.addDays(normalizedStart, (max(1, totalWeeks) - 1) * 7)
        return ScheduleEngine.addDays(lastWeekStart, 6)
    }

    private var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "未命名课表" : trimmed
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(
                        title: existing == nil ? "新增课表" : "编辑课表",
                        subtitle: existing == nil
                            ? "可以新建这个学期、下学期或暑假的课表，创建后会自动切换过去。"
                            : "修改名称、第 1 周开始日期或总周数。"
                    ) {
                        dismiss()
                    }

                    FormCard("课表信息") {
                        FieldLabel("课表名称")
                        TextField("如：2027年春季、2027年暑假", text: $name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .inputSurface()

                        FieldLabel("第 1 周开始日期")
                        HStack(spacing: 12) {
                            DatePicker("第 1 周开始日期", selection: $startDate, displayedComponents: .date)
                                .labelsHidden()
                                .datePickerStyle(.compact)
                            Spacer(minLength: 0)
                            Text("会自动对齐到 \(ScheduleEngine.dayTitle(normalizedStart))（周一）")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.trailing)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.paper)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Theme.line, lineWidth: 1)
                        )

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("这个课表有多少周")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.textPrimary)
                                Text("例如暑假可以设 6～10 周，之后还能改")
                                    .font(.caption2)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                            Spacer(minLength: 4)
                            Stepper(value: $totalWeeks, in: 1...60) {
                                Text("\(totalWeeks) 周")
                                    .font(.subheadline.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.textPrimary)
                            }
                            .fixedSize()
                        }
                    }

                    FormCard("预览") {
                        Text("「\(displayName)」共 \(totalWeeks) 周")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("第 1 周从 \(ScheduleEngine.dayTitle(normalizedStart))（周一）开始，最后一周到 \(ScheduleEngine.dayTitle(termEndDate))（周日）结束。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 24)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            PrimaryActionButton(title: existing == nil ? "创建并切换到这个课表" : "保存修改") {
                save()
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Theme.paper.opacity(0.96))
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { newValue in
                    if !newValue { errorMessage = nil }
                }
            )
        ) {
            Button("好", role: .cancel) {
                errorMessage = nil
            }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func save() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请填写课表名称，例如「2026年秋」或「2027年暑假」。"
            return
        }
        let startKey = ScheduleEngine.dateKey(from: normalizedStart)
        if var existing {
            existing.name = trimmed
            existing.startDate = startKey
            existing.totalWeeks = max(1, min(60, totalWeeks))
            store.updateTimetable(existing)
        } else {
            _ = store.addTimetable(name: trimmed, startDate: normalizedStart, totalWeeks: totalWeeks)
        }
        dismiss()
    }
}