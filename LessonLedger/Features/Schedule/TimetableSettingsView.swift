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
    @State private var endDate: Date = Date()
    @State private var loadedTimetableID: UUID?
    @State private var editorMode: TimetableEditorMode?
    @State private var pendingDelete: Timetable?
    @State private var showDeleteConfirm = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private var dateRange: ScheduleEngine.TimetableRange {
        ScheduleEngine.timetableRange(start: startDate, end: endDate)
    }

    private var todayPositionText: String {
        let startKey = ScheduleEngine.dateKey(from: dateRange.startMonday)
        let week = ScheduleEngine.weekNumber(for: Date(), semesterStartKey: startKey)
        if week < 1 {
            return "今天早于第 1 周"
        }
        if week > dateRange.weeks {
            return "今天已超过最后一周"
        }
        return "今天在第 \(week) 周"
    }

    private var rangeSummaryText: String {
        "第 1 周 \(ScheduleEngine.dayTitle(dateRange.startMonday)) 周一开始 · 第 \(dateRange.weeks) 周 \(ScheduleEngine.dayTitle(dateRange.endSunday)) 周日结束"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SheetTopBar(
                        title: "课表设置",
                        subtitle: "一个课表对应一段日期，可以分别建「秋季学期」「暑假」「寒假」；点一下即可切换。"
                    ) {
                        dismiss()
                    }

                    introBanner
                    timetablesSection
                    activeEditorCard
                    feeDisplayCard
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 36)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.paper.ignoresSafeArea())
        .onAppear {
            loadActiveFields()
        }
        .onChange(of: store.data.activeTimetableID) { _, _ in
            loadActiveFields()
        }
        .onChange(of: store.data.timetables) { _, newValue in
            if loadedTimetableID == nil || !newValue.contains(where: { $0.id == loadedTimetableID }) {
                loadActiveFields()
            }
        }
        .onChange(of: startDate) { _, newValue in
            if endDate < newValue {
                endDate = newValue
            }
        }
        .onChange(of: endDate) { _, newValue in
            if newValue < startDate {
                startDate = newValue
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

    // MARK: - Intro

    private var introBanner: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "info.circle")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 1)
            Text("一个课表对应一段日期。可以分别建「秋季学期」「暑假」「寒假」课表，点选即可切换；主界面只显示当前课表的课程。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.accentDeep)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.accentSoft.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.accentWarmLine.opacity(0.85), lineWidth: 1)
        )
    }

    // MARK: - Timetable list

    private var timetablesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("我的课表")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(store.data.timetables.count) 个课表")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 2)

            VStack(spacing: 8) {
                ForEach(store.data.timetables) { item in
                    timetableRow(item)
                }
            }

            Button {
                editorMode = .create
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                    Text("新建课表")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Theme.surface.opacity(0.45))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.line, style: StrokeStyle(lineWidth: 1.3, dash: [5, 4]))
                )
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    private func timetableRow(_ item: Timetable) -> some View {
        let isActive = item.id == store.data.activeTimetableID
        let startLabel = dottedDate(item.startDate)
        let endLabel = dottedDate(item.endDate)
        let summary = "\(startLabel) – \(endLabel) 共 \(item.totalWeeks) 周 · \(item.totalDays) 天"
        return HStack(spacing: 4) {
            Button {
                switchTo(item)
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        if isActive {
                            Circle()
                                .fill(Theme.ink)
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                        } else {
                            Circle()
                                .stroke(Color(hex: "#C7D0C8"), lineWidth: 1.5)
                        }
                    }
                    .frame(width: 23, height: 23)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(item.name)
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                            if isActive {
                                Text("当前使用")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Theme.ink))
                            }
                        }
                        Text(summary)
                            .font(.system(size: 11.5, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }

                    Spacer(minLength: 0)

                    if !isActive {
                        Text("切换")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary.opacity(0.8))
                    }
                }
                .padding(.leading, 12)
                .padding(.vertical, 12)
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
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.surfaceMuted))
            }
            .buttonStyle(.plain)
            .padding(.trailing, 8)
            .accessibilityLabel("更多操作，\(item.name)")
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(isActive ? Theme.surface : Theme.surface.opacity(0.82))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isActive ? Theme.ink : Theme.line, lineWidth: isActive ? 1.8 : 1)
        )
        .shadow(color: isActive ? Theme.ink.opacity(0.06) : Color.clear, radius: 8, x: 0, y: 3)
    }

    // MARK: - Active timetable editor

    private var activeEditorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("编辑当前课表")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Text(store.data.activeTimetable.name)
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer(minLength: 6)
                Text("当前使用")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.accentDeep)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.accentSoft))
            }

            VStack(alignment: .leading, spacing: 6) {
                FieldLabel("课表名称")
                TextField("如：2026 秋季课表、2027 暑假课表", text: $name)
                    .focused($nameFocused)
                    .submitLabel(.done)
                    .inputSurface()
            }

            VStack(alignment: .leading, spacing: 6) {
                FieldLabel("本学期从几号到几号")
                HStack(spacing: 8) {
                    dateBox(title: "开始日期", selection: $startDate)
                    Rectangle()
                        .fill(Theme.line)
                        .frame(width: 16, height: 1.5)
                    dateBox(title: "结束日期", selection: $endDate)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("共 \(dateRange.weeks) 周")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(dateRange.days) 天 · 第1周 \(ScheduleEngine.dayTitle(dateRange.startMonday)) 周一开始")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surfaceMuted.opacity(0.86))
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(rangeSummaryText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(todayPositionText)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.accentDeep)
            }
            .padding(.horizontal, 2)

            PrimaryActionButton(title: "保存当前课表") {
                saveActive()
            }
            .padding(.top, 2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 22)
    }

    private func dateBox(title: String, selection: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
            DatePicker(title, selection: selection, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    // MARK: - Fee display setting

    private var feeDisplayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("课表显示")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.ink)

            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.accentSoft)
                    Image(systemName: store.data.scheduleShowsPrice ? "eye" : "eye.slash")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 3) {
                    Text("在课表格子显示课时费")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("关闭后格子只显示「时间、教室名、学生名」三行，价格不会出现在课表截图里，方便发给家长；打开后会多显示一行「¥220」。")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineSpacing(1.5)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Toggle("", isOn: Binding(
                    get: { store.data.scheduleShowsPrice },
                    set: { newValue in
                        store.setScheduleShowsPrice(newValue)
                    }
                ))
                .labelsHidden()
                .tint(Theme.ink)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 22)
    }

    // MARK: - Actions

    private func dottedDate(_ key: String) -> String {
        guard let date = ScheduleEngine.date(fromKey: key) else { return key }
        let comps = ScheduleEngine.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d.%02d.%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    private func loadActiveFields() {
        let active = store.data.activeTimetable
        loadedTimetableID = active.id
        name = active.name
        let parsedStart = ScheduleEngine.date(fromKey: active.startDate) ?? Date()
        let parsedEnd = ScheduleEngine.date(fromKey: active.endDate) ?? ScheduleEngine.addDays(parsedStart, 7 * 20 - 1)
        startDate = parsedStart
        endDate = parsedEnd < parsedStart ? parsedStart : parsedEnd
    }

    private func switchTo(_ item: Timetable) {
        guard item.id != store.data.activeTimetableID else { return }
        nameFocused = false
        store.setActiveTimetable(item.id)
        loadActiveFields()
    }

    private func saveActive() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "课表名称不能为空，比如可以填「2026 秋季课表」或「2027 暑假课表」。"
            return
        }
        let range = ScheduleEngine.timetableRange(start: startDate, end: endDate)
        let active = store.data.activeTimetable
        store.updateTimetable(
            Timetable(
                id: active.id,
                name: trimmed,
                startDate: ScheduleEngine.dateKey(from: range.startMonday),
                endDate: ScheduleEngine.dateKey(from: range.endSunday)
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

// MARK: - Create / edit timetable

struct TimetableEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let existing: Timetable?

    @State private var name: String
    @State private var startDate: Date
    @State private var endDate: Date
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    init(existing: Timetable? = nil) {
        self.existing = existing
        if let existing {
            let start = ScheduleEngine.date(fromKey: existing.startDate) ?? Date()
            let end = ScheduleEngine.date(fromKey: existing.endDate) ?? ScheduleEngine.addDays(start, 7 * 20 - 1)
            _name = State(initialValue: existing.name)
            _startDate = State(initialValue: start)
            _endDate = State(initialValue: end < start ? start : end)
        } else {
            let defaultStart = ScheduleEngine.startOfWeek(for: Date())
            _name = State(initialValue: "")
            _startDate = State(initialValue: defaultStart)
            _endDate = State(initialValue: ScheduleEngine.addDays(defaultStart, 8 * 7 - 1))
        }
    }

    private var dateRange: ScheduleEngine.TimetableRange {
        ScheduleEngine.timetableRange(start: startDate, end: endDate)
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
                        title: existing == nil ? "新建课表" : "编辑课表",
                        subtitle: existing == nil
                            ? "可以新建这个学期、下学期或暑假的课表，创建后会自动切换过去。"
                            : "修改名称或起止日期，周次数会按起止日期自动计算。"
                    ) {
                        dismiss()
                    }

                    FormCard("课表信息") {
                        FieldLabel("课表名称")
                        TextField("如：2027 春季课表、2027 暑假课表", text: $name)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .inputSurface()

                        FieldLabel("从几号到几号")
                        HStack(spacing: 8) {
                            dateBox(title: "开始日期", selection: $startDate)
                            Rectangle()
                                .fill(Theme.line)
                                .frame(width: 16, height: 1.5)
                            dateBox(title: "结束日期", selection: $endDate)
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("共 \(dateRange.weeks) 周")
                                .font(.system(size: 17, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(Theme.ink)
                            Spacer(minLength: 4)
                            Text("\(dateRange.days) 天 · 第1周 \(ScheduleEngine.dayTitle(dateRange.startMonday)) 周一开始")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.68)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.surfaceMuted.opacity(0.86))
                        )
                    }

                    FormCard("预览") {
                        Text("「\(displayName)」共 \(dateRange.weeks) 周")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.ink)
                        Text("第 1 周从 \(ScheduleEngine.dayTitle(dateRange.startMonday))（周一）开始，最后一周到 \(ScheduleEngine.dayTitle(dateRange.endSunday))（周日）结束，共 \(dateRange.days) 天。")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 110)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)
                PrimaryActionButton(title: existing == nil ? "创建并切换到这个课表" : "保存修改") {
                    save()
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            .background(Theme.paper.opacity(0.97))
        }
        .onChange(of: startDate) { _, newValue in
            if endDate < newValue {
                endDate = newValue
            }
        }
        .onChange(of: endDate) { _, newValue in
            if newValue < startDate {
                startDate = newValue
            }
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

    private func dateBox(title: String, selection: Binding<Date>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
            DatePicker(title, selection: selection, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
                .tint(Theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    private func save() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请填写课表名称，例如「2026 秋季课表」或「2027 暑假课表」。"
            return
        }
        let range = ScheduleEngine.timetableRange(start: startDate, end: endDate)
        if var updated = existing {
            updated.name = trimmed
            updated.startDate = ScheduleEngine.dateKey(from: range.startMonday)
            updated.endDate = ScheduleEngine.dateKey(from: range.endSunday)
            store.updateTimetable(updated)
        } else {
            _ = store.addTimetable(
                name: trimmed,
                startDate: range.startMonday,
                endDate: range.endSunday
            )
        }
        dismiss()
    }
}