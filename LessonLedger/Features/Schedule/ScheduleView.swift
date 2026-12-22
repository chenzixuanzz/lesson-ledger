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
    @State private var showBatchAdd = false
    @State private var editingSession: CourseSession?
    @State private var singleDraft: SingleSessionDraft?
    @State private var showTermSettings = false
    @AppStorage("scheduleShowsPrices") private var showsPrices: Bool = true

    private var isWide: Bool { sizeClass == .regular }
    private var weekStart: Date { ScheduleEngine.startOfWeek(for: anchorDate) }
    private var currentWeekStart: Date { ScheduleEngine.startOfWeek(for: Date()) }
    private var isCurrentWeek: Bool { weekStart == currentWeekStart }

    private var weekNumber: Int {
        ScheduleEngine.weekNumber(
            for: weekStart,
            semesterStartKey: store.data.semesterStart
        )
    }

    private var weekNumberLabel: String {
        if weekNumber < 1 { return "学期前" }
        if weekNumber > store.data.totalWeeks { return "第\(weekNumber)周 · 学期外" }
        return "第\(weekNumber)周"
    }

    private var sessionsThisWeek: [CourseSession] {
        store.sessions(inWeekStarting: weekStart)
    }

    private var weekTotal: Decimal {
        sessionsThisWeek.reduce(Decimal.zero) { partial, session in
            partial + store.price(for: session)
        }
    }

    private var activeDayCount: Int {
        Set(sessionsThisWeek.map { $0.date }).count
    }

    private var legendInstitutions: [Institution] {
        let activeIDs = Set(sessionsThisWeek.map { $0.institutionID })
        return store.data.institutions.filter { activeIDs.contains($0.id) }
    }

    private var defaultWeekday: Int {
        ScheduleEngine.weekdayIndex(for: anchorDate)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        weekNavigator

                        if store.data.institutions.isEmpty {
                            EmptyStateView(
                                icon: "building.2",
                                title: "先添加一个机构",
                                message: "设置机构名称和发薪日，并在排课时添加学生和该学生的课时费，就可以开始排课并自动结算。",
                                buttonTitle: "去添加机构",
                                action: onOpenInstitutions
                            )
                        } else {
                            summaryCard

                            WeekTimetableGrid(
                                weekStart: weekStart,
                                weekNumber: max(weekNumber, 0),
                                sessions: sessionsThisWeek,
                                periods: store.data.periods,
                                institutions: store.data.institutions,
                                students: store.data.students,
                                showsPrices: showsPrices,
                                isWide: isWide,
                                onTapSession: { session in
                                    editingSession = session
                                },
                                onTapEmpty: { date, period in
                                    singleDraft = SingleSessionDraft(date: date, period: period)
                                }
                            )

                            if !showsPrices {
                                Text("当前已隐藏课时费，这份课表可以直接发给家长查看空余时段；点击右上角眼睛图标可恢复显示价格。")
                                    .font(.caption)
                                    .foregroundStyle(Theme.accent)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.horizontal, 4)
                            }

                            if !legendInstitutions.isEmpty {
                                legend
                            }

                            Text("点击课程格可编辑或删除；点击空格可添加单节课程。同一日期同一时段只能排一节课。")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(.horizontal, isWide ? 28 : 16)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle("课表")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 8) {
                        Button {
                            showsPrices.toggle()
                        } label: {
                            Image(systemName: showsPrices ? "eye" : "eye.slash")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Theme.surface))
                                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                        }
                        .accessibilityLabel(showsPrices ? "隐藏课时费" : "显示课时费")

                        Menu {
                            Button {
                                showBatchAdd = true
                            } label: {
                                Label("批量添加课程", systemImage: "calendar.badge.plus")
                            }

                            Button {
                                guard let period = store.data.periods.first else { return }
                                singleDraft = SingleSessionDraft(date: anchorDate, period: period)
                            } label: {
                                Label("添加单节课程", systemImage: "plus.circle")
                            }
                            .disabled(store.data.institutions.isEmpty || store.data.periods.isEmpty)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 36, height: 36)
                                .background(Circle().fill(Theme.surface))
                                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                        }
                        .accessibilityLabel("添加课程")
                    }
                }
            }
            .sheet(isPresented: $showBatchAdd) {
                BatchAddView(
                    defaultWeekStart: weekStart,
                    defaultWeekday: defaultWeekday
                ) { firstDate in
                    anchorDate = firstDate
                }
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
            .sheet(isPresented: $showTermSettings) {
                TermSettingsView(
                    name: store.data.semesterName,
                    startDate: ScheduleEngine.date(fromKey: store.data.semesterStart) ?? Date(),
                    totalWeeks: store.data.totalWeeks
                )
                .environmentObject(store)
            }
        }
    }

    private var weekNavigator: some View {
        HStack(spacing: 8) {
            weekArrow("chevron.left") {
                anchorDate = ScheduleEngine.addDays(weekStart, -7)
            }

            VStack(alignment: .leading, spacing: 3) {
                Button {
                    showTermSettings = true
                } label: {
                    HStack(spacing: 5) {
                        Text("\(store.data.semesterName) · \(weekNumberLabel)")
                            .font(isWide ? .headline : .subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                        Image(systemName: "pencil")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                Text(ScheduleEngine.weekRangeTitle(weekStart: weekStart))
                    .font(isWide ? .subheadline : .caption)
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if !isCurrentWeek {
                Button("回本周") {
                    anchorDate = Date()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.surfaceMuted))
                .buttonStyle(.plain)
            }

            weekArrow("chevron.right") {
                anchorDate = ScheduleEngine.addDays(anchorDate, 7)
            }
        }
    }

    private func weekArrow(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.surface))
                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var summaryCard: some View {
        HStack(spacing: 0) {
            summaryMetric(value: "\(sessionsThisWeek.count) 节", label: "本周排课")
            summaryDivider
            summaryMetric(value: "\(activeDayCount) 天", label: "要出门")
            summaryDivider
            summaryMetric(
                value: showsPrices ? ScheduleEngine.currency(weekTotal) : "已隐藏",
                label: showsPrices ? "预计课时费" : "课时费"
            )
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 6)
        .cardSurface(cornerRadius: 18)
    }

    private func summaryMetric(value: String, label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: isWide ? 22 : 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.52)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    private var summaryDivider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(width: 1, height: 28)
    }

    private var legend: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(legendInstitutions) { institution in
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Theme.institutionColor(institution.colorIndex))
                            .frame(width: 8, height: 8)
                        Text(institution.name)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }
}