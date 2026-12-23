import SwiftUI

private struct SingleSessionDraft: Identifiable {
    let id = UUID()
    let date: Date
    let period: PeriodSlot
}

private struct PendingCell {
    let date: Date
    let period: PeriodSlot
}

private struct RescheduleTarget: Identifiable {
    let id = UUID()
    let session: CourseSession
    let date: Date
    let period: PeriodSlot
}

private struct BatchSeed: Identifiable {
    let id = UUID()
    let date: Date
    let weekStart: Date
    let weekday: Int
    let startMinutes: Int
    let durationMinutes: Int
}

struct ScheduleView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    var onOpenInstitutions: () -> Void = {}

    @State private var anchorDate: Date = Date()
    @State private var didAlignTimetable = false
    @State private var showAddChoice = false
    @State private var pendingCell: PendingCell?
    @State private var editingSession: CourseSession?
    @State private var actionSession: CourseSession?
    @State private var showSessionActions = false
    @State private var reschedulingSession: CourseSession?
    @State private var isRescheduling = false
    @State private var rescheduleTarget: RescheduleTarget?
    @State private var batchTimeSession: CourseSession?
    @State private var singleDraft: SingleSessionDraft?
    @State private var showSettings = false
    @State private var showBackup = false
    @State private var isFreeSelecting = false
    @State private var selectedFreeSlots: [FreeSlot] = []
    @State private var showFreeAdd = false
    @State private var batchSeed: BatchSeed?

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
    private var defaultWeekday: Int {
        ScheduleEngine.weekdayIndex(for: anchorDate)
    }
    private var defaultPeriod: PeriodSlot? {
        ScheduleEngine.period(forStartMinutes: 19 * 60, in: store.data.periods)
            ?? store.data.periods.first
    }
    private var timetableRangeText: String {
        guard let start = ScheduleEngine.date(fromKey: timetable.startDate),
              let end = ScheduleEngine.date(fromKey: timetable.endDate) else {
            return timetable.startDate
        }
        return "\(ScheduleEngine.dayTitle(start)) – \(ScheduleEngine.dayTitle(end))"
    }
    private var selectedDateText: String {
        ScheduleEngine.dayTitle(anchorDate)
    }
    private var selectedWeekdayText: String {
        ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: anchorDate))
    }
    private var defaultStartTimeText: String {
        ScheduleEngine.timeText(minutes: defaultPeriod?.startMinutes ?? 19 * 60)
    }
    private var pendingDate: Date {
        pendingCell?.date ?? anchorDate
    }
    private var pendingDateText: String {
        ScheduleEngine.dayTitle(pendingDate)
    }
    private var pendingWeekdayText: String {
        ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: pendingDate))
    }
    private var pendingTimeText: String {
        let minutes = pendingCell?.period.startMinutes ?? defaultPeriod?.startMinutes ?? 19 * 60
        return ScheduleEngine.timeText(minutes: minutes)
    }
    private var selectedFreeSlotKeys: Set<String> {
        Set(selectedFreeSlots.map(\.key))
    }
    private var sortedSelectedFreeSlots: [FreeSlot] {
        selectedFreeSlots.sorted { lhs, rhs in
            if lhs.dateKey != rhs.dateKey { return lhs.dateKey < rhs.dateKey }
            return lhs.startMinutes < rhs.startMinutes
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.paper.ignoresSafeArea()

                GeometryReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            header

                            if store.allStudents.isEmpty && store.data.sessions.isEmpty {
                                EmptyStateView(
                                    icon: "person.badge.plus",
                                    title: "还没有可排课的学生",
                                    message: "先到「学生与机构」页添加学生（可挂靠机构，也可以不挂靠机构作为独立学生），再回来排课。",
                                    buttonTitle: "去添加学生",
                                    action: onOpenInstitutions
                                )
                                .padding(.top, 16)

                                Spacer(minLength: 0)

                                actionRow
                                    .padding(.top, 4)
                            } else {
                                timetableArea(height: gridHeight(for: proxy))
                                weekNavigator
                                summaryLine
                                Spacer(minLength: 0)
                                if isRescheduling {
                                    rescheduleSelectionBar
                                } else if isFreeSelecting {
                                    freeSelectionBar
                                } else {
                                    actionRow
                                }
                            }
                        }
                        .padding(.horizontal, isWide ? 24 : 10)
                        .padding(.top, 4)
                        .padding(.bottom, 14)
                        .frame(maxWidth: 1120)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: proxy.size.height, alignment: .top)
                    }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
                }

                if showAddChoice {
                    addChoiceOverlay
                        .zIndex(20)
                }

                if showSessionActions, let actionSession {
                    sessionActionOverlay(for: actionSession)
                        .zIndex(21)
                }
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
                cancelFreeSelection()
                cancelRescheduleSelection()
                hideSessionActions(immediately: true)
            }
            .sheet(item: $batchSeed) { seed in
                BatchAddView(
                    defaultDate: seed.date,
                    defaultWeekStart: seed.weekStart,
                    defaultWeekday: seed.weekday,
                    defaultStartMinutes: seed.startMinutes,
                    defaultDurationMinutes: seed.durationMinutes,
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
            .sheet(item: $rescheduleTarget) { target in
                RescheduleView(
                    session: target.session,
                    initialDate: target.date,
                    initialPeriod: target.period,
                    onMoved: { newDate in
                        anchorDate = newDate
                    }
                )
                .environmentObject(store)
            }
            .sheet(item: $batchTimeSession) { session in
                BatchTimeEditView(
                    session: session,
                    onSaved: { date in
                        anchorDate = date
                    }
                )
                .environmentObject(store)
            }
            .sheet(item: $singleDraft) { draft in
                SessionFormView(initialDate: draft.date, initialPeriod: draft.period)
                    .environmentObject(store)
            }
            .sheet(isPresented: $showFreeAdd) {
                FreeAddView(
                    slots: sortedSelectedFreeSlots,
                    onSaved: { firstDate in
                        anchorDate = firstDate
                        cancelFreeSelection()
                    }
                )
                .environmentObject(store)
            }
            .sheet(isPresented: $showSettings, onDismiss: {
                ensureAnchorInRange()
            }) {
                TimetableSettingsView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showBackup) {
                BackupView(onClose: { showBackup = false })
                    .environmentObject(store)
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                showSettings = true
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text("当前课表")
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Theme.textSecondary)

                    HStack(spacing: 4) {
                        Text(timetable.name)
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Theme.textSecondary)
                    }

                    Text("\(timetableRangeText) · 第\(weekNumber)周/共\(timetable.totalWeeks)周")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("课表设置，当前课表 \(timetable.name)")

            Spacer(minLength: 4)

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    .shadow(color: Theme.ink.opacity(0.05), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("课表设置")

            Button {
                presentAddChoice()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.ink))
                    .shadow(color: Theme.ink.opacity(0.18), radius: 5, x: 0, y: 3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加课程")
        }
    }

    // MARK: - Timetable

    private func gridHeight(for proxy: GeometryProxy) -> CGFloat {
        if isWide {
            return min(920, max(560, proxy.size.height - 230))
        }
        return max(470, proxy.size.height - 230)
    }

    private func timetableArea(height: CGFloat) -> some View {
        WeekTimetableGrid(
            weekStart: weekStart,
            weekNumber: weekNumber,
            sessions: sessionsThisWeek,
            periods: store.data.periods,
            institutions: store.data.institutions,
            students: store.data.students,
            showsPrice: store.data.scheduleShowsPrice,
            priceFor: { session in
                store.price(for: session)
            },
            onTapSession: { session in
                if isRescheduling {
                    // 调课模式：点这节课原来的格子也可以进入修改页（时间不变，只调开始/结束）。
                    if let target = reschedulingSession, target.id == session.id {
                        rescheduleFromOriginalCell(session)
                    }
                    return
                }
                guard !isFreeSelecting else { return }
                hideAddChoice()
                actionSession = session
                withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                    showSessionActions = true
                }
            },
            onTapEmpty: { date, period in
                if isRescheduling {
                    chooseRescheduleTarget(date: date, period: period)
                } else if isFreeSelecting {
                    toggleFreeSlot(date: date, period: period)
                } else {
                    pendingCell = PendingCell(date: date, period: period)
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
                        showAddChoice = true
                    }
                }
            },
            selectingSlots: isFreeSelecting || isRescheduling,
            selectedSlotKeys: selectedFreeSlotKeys,
            reschedulingSessionID: reschedulingSession?.id
        )
        .frame(height: height)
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
        HStack(spacing: 7) {
            weekButton(
                title: "上一周",
                leadingIcon: "chevron.left",
                trailingIcon: nil,
                isEnabled: canGoPrevious
            ) {
                shiftWeek(-1)
            }

            Button {
                goToCurrentWeek()
            } label: {
                Text("本周")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(todayInsideTimetable ? Color.white : Theme.textSecondary.opacity(0.6))
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(todayInsideTimetable ? Theme.ink : Theme.surface.opacity(0.55))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(todayInsideTimetable ? Color.clear : Theme.line, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(!todayInsideTimetable)

            weekButton(
                title: "下一周",
                leadingIcon: nil,
                trailingIcon: "chevron.right",
                isEnabled: canGoNext
            ) {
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
                        .font(.system(size: 11, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                if let trailingIcon {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 11, weight: .bold))
                }
            }
            .foregroundStyle(isEnabled ? Theme.ink : Theme.textSecondary.opacity(0.5))
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
    }

    @ViewBuilder
    private var summaryLine: some View {
        if isRescheduling {
            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.accent)

                Text("调课：点空白格或这节课原位置，可左右滑周")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.90))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 4)

                if let session = reschedulingSession {
                    Text(session.studentName)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.accentDeep)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, 2)
        } else if isFreeSelecting {
            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.accent)

                Text("自由添加：点空白格勾选，可左右滑周继续选")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.90))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 4)

                Text("已选 \(selectedFreeSlots.count) 节")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accentDeep)
                    .monospacedDigit()
            }
            .padding(.horizontal, 2)
        } else {
            HStack(spacing: 6) {
                Text("第\(weekNumber)周 / 共\(timetable.totalWeeks)周")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink.opacity(0.86))
                    .monospacedDigit()

                if !sessionsThisWeek.isEmpty {
                    Text("· 本周 \(sessionsThisWeek.count) 节")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
                Text("左右滑动课表切换周")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2)
        }
    }

    private var rescheduleSelectionBar: some View {
        HStack(spacing: 8) {
            Button {
                cancelRescheduleSelection()
            } label: {
                Text("取消")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 76, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(Theme.line, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 15, weight: .bold))
                Text(rescheduleBarTitle)
                    .font(.system(size: 14.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(Theme.ink)
            )
            .shadow(color: Theme.ink.opacity(0.18), radius: 8, x: 0, y: 4)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlassSurface(cornerRadius: 24)
        .shadow(color: Theme.ink.opacity(0.10), radius: 14, x: 0, y: 6)
        .padding(.top, 2)
    }

    private var rescheduleBarTitle: String {
        if let name = reschedulingSession?.studentName, !name.isEmpty {
            return "点空白格或原格子 · 给「\(name)」调课"
        }
        return "请点一个空白格或原格子作为新位置"
    }

    private var freeSelectionBar: some View {
        HStack(spacing: 8) {
            Button {
                cancelFreeSelection()
            } label: {
                Text("取消")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 76, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .stroke(Theme.line, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            Button {
                guard !selectedFreeSlots.isEmpty else { return }
                showFreeAdd = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .bold))
                    Text(selectedFreeSlots.isEmpty ? "请先点选空白格" : "下一步 · 已选 \(selectedFreeSlots.count) 节")
                        .font(.system(size: 14.5, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(selectedFreeSlots.isEmpty ? Theme.textSecondary.opacity(0.45) : Theme.ink)
                )
                .shadow(
                    color: selectedFreeSlots.isEmpty ? Color.clear : Theme.ink.opacity(0.18),
                    radius: 8,
                    x: 0,
                    y: 4
                )
            }
            .buttonStyle(.plain)
            .disabled(selectedFreeSlots.isEmpty)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlassSurface(cornerRadius: 24)
        .shadow(color: Theme.ink.opacity(0.10), radius: 14, x: 0, y: 6)
        .padding(.top, 2)
    }

    // MARK: - Bottom actions

    private var actionRow: some View {
        HStack(spacing: 8) {
            actionButton(icon: "plus", title: "添加课程", isPrimary: true) {
                presentAddChoice()
            }
            actionButton(icon: "calendar", title: "课表设置", isPrimary: false) {
                showSettings = true
            }
            actionButton(icon: "house", title: "机构学生", isPrimary: false) {
                onOpenInstitutions()
            }
            actionButton(icon: "icloud", title: "备份同步", isPrimary: false) {
                showBackup = true
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .liquidGlassSurface(cornerRadius: 26)
        .shadow(color: Theme.ink.opacity(0.10), radius: 14, x: 0, y: 6)
        .padding(.top, 4)
    }

    private func actionButton(
        icon: String,
        title: String,
        isPrimary: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isPrimary ? Theme.accent : Theme.surfaceMuted)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isPrimary ? Color.white : Theme.ink)
                }
                .frame(width: 36, height: 36)
                .shadow(color: isPrimary ? Theme.accent.opacity(0.25) : Color.clear, radius: 5, x: 0, y: 3)

                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 9)
            .padding(.bottom, 8)
            .padding(.horizontal, 2)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isPrimary ? Theme.accentWarmSurface : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isPrimary ? Theme.accentWarmLine : Theme.line, lineWidth: 1)
            )
            .shadow(color: Theme.ink.opacity(0.04), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    // MARK: - Add course method overlay

    private var addChoiceOverlay: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.30)
                .ignoresSafeArea()
                .onTapGesture {
                    hideAddChoice()
                }

            AddCourseMethodOverlay(
                dateText: pendingDateText,
                weekdayText: pendingWeekdayText,
                timeText: pendingTimeText,
                onClose: { hideAddChoice() },
                onSingle: { chooseSingle() },
                onBatch: { chooseBatch() },
                onFree: { chooseFree() }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .transition(.opacity)
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: showAddChoice)
    }

    private func presentAddChoice() {
        cancelRescheduleSelection()
        pendingCell = nil
        withAnimation(.spring(response: 0.32, dampingFraction: 0.88)) {
            showAddChoice = true
        }
    }

    private func hideAddChoice() {
        withAnimation(.easeOut(duration: 0.18)) {
            showAddChoice = false
        }
    }

    // MARK: - Existing session actions

    private func sessionActionOverlay(for session: CourseSession) -> some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.30)
                .ignoresSafeArea()
                .onTapGesture {
                    hideSessionActions()
                }

            SessionActionOverlay(
                session: session,
                institutionName: session.institutionID.flatMap { store.institution(for: $0)?.name } ?? "独立学生",
                batchCount: session.batchID.map { store.batchCount(for: $0) } ?? 0,
                onClose: { hideSessionActions() },
                onReschedule: { chooseReschedule(session) },
                onBatchTime: { chooseBatchTime(session) },
                onEdit: { chooseEdit(session) }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
        .transition(.opacity)
        .animation(.spring(response: 0.32, dampingFraction: 0.88), value: showSessionActions)
    }

    private func hideSessionActions(immediately: Bool = false) {
        if immediately {
            showSessionActions = false
            actionSession = nil
            return
        }
        withAnimation(.easeOut(duration: 0.18)) {
            showSessionActions = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            if !showSessionActions {
                actionSession = nil
            }
        }
    }

    private func chooseReschedule(_ session: CourseSession) {
        hideSessionActions()
        cancelFreeSelection()
        reschedulingSession = session
        withAnimation(.easeInOut(duration: 0.18)) {
            isRescheduling = true
        }
    }

    private func chooseRescheduleTarget(date: Date, period: PeriodSlot) {
        guard let session = reschedulingSession else { return }
        let target = RescheduleTarget(session: session, date: date, period: period)
        cancelRescheduleSelection()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            rescheduleTarget = target
        }
    }

    /// 调课模式下点这节课原来的格子：带入它当前的日期和所在时段，进入时间修改页。
    private func rescheduleFromOriginalCell(_ session: CourseSession) {
        let date = ScheduleEngine.date(fromKey: session.date) ?? anchorDate
        guard let period = store.data.periods.first(where: { $0.id == session.periodID })
            ?? store.data.periods.first
        else { return }
        chooseRescheduleTarget(date: date, period: period)
    }

    private func cancelRescheduleSelection() {
        withAnimation(.easeInOut(duration: 0.16)) {
            isRescheduling = false
        }
        reschedulingSession = nil
    }

    private func chooseBatchTime(_ session: CourseSession) {
        hideSessionActions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            batchTimeSession = session
        }
    }

    private func chooseEdit(_ session: CourseSession) {
        hideSessionActions()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            editingSession = session
        }
    }

    private func chooseSingle() {
        let context = pendingCell
        let date = context?.date ?? anchorDate
        let period = context?.period ?? defaultPeriod ?? PeriodSlot(startMinutes: 19 * 60, endMinutes: 21 * 60)
        let draft = SingleSessionDraft(date: date, period: period)
        cancelFreeSelection()
        pendingCell = nil
        hideAddChoice()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            singleDraft = draft
        }
    }

    private func chooseBatch() {
        let context = pendingCell
        let targetDate = context?.date ?? anchorDate
        let period = context?.period ?? defaultPeriod ?? PeriodSlot(startMinutes: 19 * 60, endMinutes: 21 * 60)
        let seed = BatchSeed(
            date: targetDate,
            weekStart: ScheduleEngine.startOfWeek(for: targetDate),
            weekday: max(1, min(7, ScheduleEngine.weekdayIndex(for: targetDate))),
            startMinutes: period.startMinutes,
            durationMinutes: max(60, period.endMinutes - period.startMinutes)
        )
        cancelFreeSelection()
        pendingCell = nil
        hideAddChoice()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            batchSeed = seed
        }
    }

    private func chooseFree() {
        let context = pendingCell
        cancelFreeSelection()
        pendingCell = nil
        hideAddChoice()
        if let context {
            let slot = FreeSlot(
                dateKey: ScheduleEngine.dateKey(from: context.date),
                periodID: context.period.id,
                startMinutes: context.period.startMinutes,
                endMinutes: context.period.endMinutes
            )
            selectedFreeSlots = [slot]
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            isFreeSelecting = true
        }
    }

    private func toggleFreeSlot(date: Date, period: PeriodSlot) {
        let slot = FreeSlot(
            dateKey: ScheduleEngine.dateKey(from: date),
            periodID: period.id,
            startMinutes: period.startMinutes,
            endMinutes: period.endMinutes
        )
        if let index = selectedFreeSlots.firstIndex(where: { $0.key == slot.key }) {
            selectedFreeSlots.remove(at: index)
        } else {
            selectedFreeSlots.append(slot)
        }
    }

    private func cancelFreeSelection() {
        withAnimation(.easeInOut(duration: 0.16)) {
            isFreeSelecting = false
        }
        selectedFreeSlots.removeAll()
        showFreeAdd = false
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
        withAnimation(.easeInOut(duration: 0.16)) {
            anchorDate = ScheduleEngine.addDays(targetStart, offset)
        }
    }

    private func goToCurrentWeek() {
        if todayInsideTimetable {
            withAnimation(.easeInOut(duration: 0.16)) {
                anchorDate = Date()
            }
        } else {
            anchorDate = initialDateForActiveTimetable()
        }
    }
}

// MARK: - Add course method sheet

private struct AddCourseMethodOverlay: View {
    let dateText: String
    let weekdayText: String
    let timeText: String
    let onClose: () -> Void
    let onSingle: () -> Void
    let onBatch: () -> Void
    let onFree: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Capsule()
                .fill(Color(hex: "#DFE4DE"))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("添加课程")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("先选添加方式，再填学生和时间")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 6)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.surfaceMuted))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }

            optionRow(
                icon: "arrow.triangle.2.circlepath",
                title: "每周固定 · 批量添加",
                badge: "推荐",
                subtitle: "每周\(weekdayText) \(timeText) 都是这个学生的课，可勾选本学期任意周次，放假那周不勾即可。",
                highlighted: true,
                action: onBatch
            )

            optionRow(
                icon: "calendar.badge.plus",
                title: "仅添加本周（单节）",
                badge: "单节",
                subtitle: "只排 \(dateText) \(weekdayText) \(timeText) 这一节，适合临时加课或调课。",
                highlighted: false,
                action: onSingle
            )

            optionRow(
                icon: "checklist",
                title: "自由添加（课表勾选）",
                badge: "假期连上",
                subtitle: "进入勾选模式，直接在课表上点选多个空格；可以左右滑周继续选，适合国庆、寒暑假每天连上。",
                highlighted: false,
                action: onFree
            )

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11, weight: .semibold))
                Text("点课表上的空白格会自动带入那一格的日期、星期和时间，不用再手动改；从下方「添加课程」进入则用默认日期和时间。")
                    .font(.system(size: 10.5, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 28)
        .background(Theme.surface)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
                style: .continuous
            )
        )
        .shadow(color: Theme.ink.opacity(0.18), radius: 24, x: 0, y: -8)
        .ignoresSafeArea(edges: .bottom)
    }

    private func optionRow(
        icon: String,
        title: String,
        badge: String,
        subtitle: String,
        highlighted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(highlighted ? Theme.accent : Theme.surfaceMuted)
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(highlighted ? Color.white : Theme.ink)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Text(badge)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(highlighted ? Color.white : Theme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(highlighted ? Theme.ink : Theme.surfaceMuted))
                    }
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.65))
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(highlighted ? Theme.accentWarmSurface : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(highlighted ? Theme.accentWarmLine : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Existing session actions sheet

private struct SessionActionOverlay: View {
    let session: CourseSession
    let institutionName: String
    let batchCount: Int
    let onClose: () -> Void
    let onReschedule: () -> Void
    let onBatchTime: () -> Void
    let onEdit: () -> Void

    private var dateTitle: String {
        guard let date = ScheduleEngine.date(fromKey: session.date) else { return session.date }
        return "\(ScheduleEngine.dayTitle(date)) \(ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: date)))"
    }

    private var timeText: String {
        "\(ScheduleEngine.timeText(minutes: session.startMinutes))–\(ScheduleEngine.timeText(minutes: session.endMinutes))"
    }

    private var roomText: String {
        let trimmed = session.roomName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? institutionName : trimmed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Capsule()
                .fill(Color(hex: "#DFE4DE"))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("这节课要怎么处理？")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("\(session.studentName) · \(dateTitle) \(timeText)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
                Spacer(minLength: 6)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.surfaceMuted))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关闭")
            }

            optionRow(
                icon: "clock.arrow.circlepath",
                title: "调课",
                badge: "选格子挪课",
                subtitle: "进入课表，点一个空白格作为新时间，或点这节课原来的格子只调时间（可左右滑周），再在弹出的页面里调几小时、几点到几点；改开始时间时结束时间自动跟随，也可以直接改结束时间；只改这一节。",
                highlighted: true,
                action: onReschedule
            )

            if batchCount > 1 {
                optionRow(
                    icon: "arrow.triangle.2.circlepath",
                    title: "整体调整每周时间",
                    badge: "整批 \(batchCount) 节",
                    subtitle: "把这个每周固定批次的 \(batchCount) 节课统一改到新的开始时间（例如 19:30 → 19:50）；日期、星期和课时费不变。",
                    highlighted: false,
                    action: onBatchTime
                )
            }

            optionRow(
                icon: "slider.horizontal.3",
                title: "编辑课程详情",
                badge: "改信息",
                subtitle: "修改学生、机构、教室名、每小时单价，或删除这一节 / 整批删除。",
                highlighted: false,
                action: onEdit
            )

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(institutionName) · \(roomText) · 调课只影响这一节；整体调整会影响这个固定批次的全部课程。")
                    .font(.system(size: 10.5, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.textSecondary)
            .padding(.top, 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 9)
        .padding(.bottom, 28)
        .background(Theme.surface)
        .clipShape(
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24,
                style: .continuous
            )
        )
        .shadow(color: Theme.ink.opacity(0.18), radius: 24, x: 0, y: -8)
        .ignoresSafeArea(edges: .bottom)
    }

    private func optionRow(
        icon: String,
        title: String,
        badge: String,
        subtitle: String,
        highlighted: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(highlighted ? Theme.accent : Theme.surfaceMuted)
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(highlighted ? Color.white : Theme.ink)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Text(badge)
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(highlighted ? Color.white : Theme.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(highlighted ? Theme.ink : Theme.surfaceMuted))
                    }
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.65))
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(highlighted ? Theme.accentWarmSurface : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(highlighted ? Theme.accentWarmLine : Theme.line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}