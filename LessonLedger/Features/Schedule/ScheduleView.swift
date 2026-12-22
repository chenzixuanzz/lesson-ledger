import SwiftUI

private struct SingleSessionDraft: Identifiable {
    let id = UUID()
    let date: Date
    let period: PeriodSlot
}

struct ScheduleView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    var onOpenInstitutions: () -> Void = {}

    @State private var anchorDate: Date = Date()
    @State private var didAlignTimetable = false
    @State private var showBatchAdd = false
    @State private var editingSession: CourseSession?
    @State private var singleDraft: SingleSessionDraft?
    @State private var showSettings = false

    private var isWide: Bool { sizeClass == .regular }
    private var timetable: Timetable { store.data.activeTimetable }
    private var weekStart: Date { ScheduleEngine.startOfWeek(for: anchorDate) }
    private var rawWeekNumber: Int {
        ScheduleEngine.weekNumber(for: weekStart, semesterStartKey: timetable.startDate)
    }
    private var weekNumber: Int {
        max(1, min(max(1, timetable.totalWeeks), rawWeekNumber))
    }
    private var currentDateWeekNumber: Int {
        ScheduleEngine.weekNumber(for: Date(), semesterStartKey: timetable.startDate)
    }
    private var todayInsideTimetable: Bool {
        (1...max(1, timetable.totalWeeks)).contains(currentDateWeekNumber)
    }
    private var isCurrentWeek: Bool {
        todayInsideTimetable && weekNumber == currentDateWeekNumber
    }
    private var canGoPrevious: Bool { weekNumber > 1 }
    private var canGoNext: Bool { weekNumber < max(1, timetable.totalWeeks) }
    private var sessionsThisWeek: [CourseSession] {
        store.sessions(inWeekStarting: weekStart, timetableID: timetable.id)
    }
    private var activeDayCount: Int {
        Set(sessionsThisWeek.map { $0.date }).count
    }
    private var defaultWeekday: Int {
        ScheduleEngine.weekdayIndex(for: anchorDate)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        header

                        if store.data.institutions.isEmpty {
                            EmptyStateView(
                                icon: "building.2",
                                title: "还没有可排课的机构",
                                message: "先到「机构」页添加机构和学生，再回来排课。",
                                buttonTitle: "去添加机构",
                                action: onOpenInstitutions
                            )
                            actionPanel
                        } else {
                            timetableArea
                            weekNavigator
                            weekSummaryLine
                            actionPanel
                        }
                    }
                    .padding(.horizontal, isWide ? 28 : 14)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .background(Theme.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .onAppear {
                guard !didAlignTimetable else { return }
                didAlignTimetable = true
                anchorDate = initialDateForActiveTimetable()
            }
            .onChange(of: store.data.activeTimetableID) { _, _ in
                anchorDate = initialDateForActiveTimetable()
            }
            .sheet(isPresented: $showBatchAdd) {
                BatchAddView(
                    defaultWeekStart: weekStart,
                    defaultWeekday: defaultWeekday,
                    onSaved: { firstDate in
                        anchorDate = firstDate
                    }
                )
                .environmentObject(store)
            }
            .sheet(item: $editingSession) { session in
                SessionFormView(session: session)
                    .environmentObject(store)
            }
            .sheet(item: $singleDraft) { draft in
                SessionFormView(initialDate: draft.date, initialPeriod: draft.period)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showSettings, onDismiss: {
                ensureAnchorInRange()
            }) {
                TimetableSettingsView()
                    .environmentObject(store)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Button {
                    showSettings = true
                } label: {
                    HStack(spacing: 5) {
                        Text(timetable.name)
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("课表设置，当前课表 \(timetable.name)")

                Text("第\(weekNumber)周 / 共\(timetable.totalWeeks)周 · 左右滑动课表切换周")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Timetable

    private var timetableArea: some View {
        WeekTimetableGrid(
            weekStart: weekStart,
            weekNumber: weekNumber,
            sessions: sessionsThisWeek,
            periods: store.data.periods,
            institutions: store.data.institutions,
            onTapSession: { session in
                editingSession = session
            },
            onTapEmpty: { date, period in
                singleDraft = SingleSessionDraft(date: date, period: period)
            }
        )
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    let horizontal = value.translation.width
                    let vertical = value.translation.height
                    guard abs(horizontal) > 55, abs(horizontal) > abs(vertical) * 1.4 else { return }
                    if horizontal < 0 {
                        shiftWeek(1)
                    } else {
                        shiftWeek(-1)
                    }
                }
        )
    }

    private var weekNavigator: some View {
        HStack(spacing: 8) {
            weekButton(title: "上一周", leadingIcon: "chevron.left", trailingIcon: nil, isEnabled: canGoPrevious) {
                shiftWeek(-1)
            }
            weekButton(title: "本周", leadingIcon: "calendar", trailingIcon: nil, isEnabled: todayInsideTimetable && !isCurrentWeek) {
                goToCurrentWeek()
            }
            weekButton(title: "下一周", leadingIcon: nil, trailingIcon: "chevron.right", isEnabled: canGoNext) {
                shiftWeek(1)
            }
        }
    }

    private func weekButton(
        title: String,
        leadingIcon: String?,
        trailingIcon: String?,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let leadingIcon {
                    Image(systemName: leadingIcon)
                        .font(.system(size: 12, weight: .bold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let trailingIcon {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 12, weight: .bold))
                }
            }
            .foregroundStyle(isEnabled ? Theme.textPrimary : Theme.textSecondary.opacity(0.55))
            .frame(maxWidth: .infinity)
            .frame(height: 42)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(isEnabled ? Theme.surface : Theme.surface.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    private var weekSummaryLine: some View {
        HStack(spacing: 6) {
            Image(systemName: "calendar.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
            if sessionsThisWeek.isEmpty {
                Text("这一周还没有课，点下面的按钮添加")
            } else {
                Text("本周 \(sessionsThisWeek.count) 节课 · \(activeDayCount) 天要出门")
            }
            Spacer(minLength: 0)
        }
        .font(.caption)
        .foregroundStyle(Theme.textSecondary)
        .padding(.horizontal, 4)
    }

    // MARK: - Bottom actions

    private var actionPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("课表操作")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)

            HStack(spacing: 9) {
                actionButton(
                    icon: "calendar.badge.plus",
                    title: "批量添加",
                    subtitle: "每周固定",
                    tint: Theme.accent,
                    isEnabled: !store.data.institutions.isEmpty
                ) {
                    showBatchAdd = true
                }

                actionButton(
                    icon: "plus.circle",
                    title: "单节添加",
                    subtitle: "仅这一节",
                    tint: Theme.ink,
                    isEnabled: !store.data.institutions.isEmpty
                ) {
                    addSingleFromAnchor()
                }

                actionButton(
                    icon: "gearshape",
                    title: "课表设置",
                    subtitle: "周数 / 多课表",
                    tint: Theme.success,
                    isEnabled: true
                ) {
                    showSettings = true
                }
            }
        }
        .padding(12)
        .cardSurface(cornerRadius: 20)
    }

    private func actionButton(
        icon: String,
        title: String,
        subtitle: String,
        tint: Color,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(tint.opacity(0.12))
                    Image(systemName: icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 42, height: 42)

                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 4)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Theme.paper)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    // MARK: - Navigation actions

    private func initialDateForActiveTimetable() -> Date {
        let active = store.data.activeTimetable
        let total = max(1, active.totalWeeks)
        let todayWeek = ScheduleEngine.weekNumber(for: Date(), semesterStartKey: active.startDate)
        if (1...total).contains(todayWeek) {
            return Date()
        }
        let targetWeek = todayWeek < 1 ? 1 : total
        return ScheduleEngine.weekStart(forWeekNumber: targetWeek, semesterStartKey: active.startDate) ?? Date()
    }

    private func ensureAnchorInRange() {
        let raw = ScheduleEngine.weekNumber(for: anchorDate, semesterStartKey: timetable.startDate)
        if raw < 1 || raw > max(1, timetable.totalWeeks) {
            anchorDate = initialDateForActiveTimetable()
        }
    }

    private func shiftWeek(_ delta: Int) {
        let targetNumber = weekNumber + delta
        let total = max(1, timetable.totalWeeks)
        guard targetNumber >= 1, targetNumber <= total else { return }
        guard let targetStart = ScheduleEngine.weekStart(
            forWeekNumber: targetNumber,
            semesterStartKey: timetable.startDate
        ) else { return }
        let offset = max(0, min(6, ScheduleEngine.weekdayIndex(for: anchorDate) - 1))
        anchorDate = ScheduleEngine.addDays(targetStart, offset)
    }

    private func goToCurrentWeek() {
        if todayInsideTimetable {
            anchorDate = Date()
        } else {
            anchorDate = initialDateForActiveTimetable()
        }
    }

    private func addSingleFromAnchor() {
        guard let period = ScheduleEngine.period(forStartMinutes: 19 * 60, in: store.data.periods)
            ?? store.data.periods.first else { return }
        singleDraft = SingleSessionDraft(date: anchorDate, period: period)
    }
}