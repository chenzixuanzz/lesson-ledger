import SwiftUI

struct SettlementView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    var onOpenInstitutions: () -> Void = {}
    var onClose: (() -> Void)? = nil

    @State private var selectedMonth: Date

    init(
        onOpenInstitutions: @escaping () -> Void = {},
        onClose: (() -> Void)? = nil
    ) {
        self.onOpenInstitutions = onOpenInstitutions
        self.onClose = onClose
        _selectedMonth = State(initialValue: SettlementView.preferredPaydayMonth())
    }

    /// 当月上的课在次月发薪月结算：默认直接打开下个月，例如 12 月 23 日打开时显示次年 1 月发薪合计。
    private static func preferredPaydayMonth(from date: Date = Date()) -> Date {
        ScheduleEngine.addMonths(ScheduleEngine.monthStart(date), 1)
    }

    private var isWide: Bool { sizeClass == .regular }
    private var defaultPaydayMonth: Date {
        Self.preferredPaydayMonth()
    }
    private var isDefaultPaydayMonth: Bool {
        ScheduleEngine.monthStart(selectedMonth) == defaultPaydayMonth
    }

    private var settlement: MonthSettlement {
        SettlementEngine.monthSettlement(
            institutions: store.data.institutions,
            sessions: store.data.sessions,
            students: store.data.students,
            month: selectedMonth
        )
    }

    private var cardColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 320), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        monthNavigator

                        if settlement.items.isEmpty {
                            EmptyStateView(
                                icon: "building.2",
                                title: "还没有可结算的机构或学生",
                                message: "先添加学生（可挂靠机构，也可以作为独立学生由家长直接结算），填好每小时单价并排入课程，这里会按每节实际时长折算节价，再按 1 号或 15 号自动汇总课时费。",
                                buttonTitle: "去添加学生",
                                action: onOpenInstitutions
                            )
                        } else {
                            summaryHero
                            ruleNote

                            LazyVGrid(columns: cardColumns, spacing: 14) {
                                ForEach(settlement.items) { item in
                                    SettlementCard(item: item)
                                }
                            }

                            Text("金额按排课记录自动计算。点击结算卡片里的「核对明细」，可以查看每位学生的节数、每小时单价、每节金额和实际上课日期。")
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
            .navigationTitle("课时费")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成") {
                            onClose()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    }
                }
            }
        }
    }

    private var monthNavigator: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                monthArrow("chevron.left") {
                    selectedMonth = ScheduleEngine.addMonths(selectedMonth, -1)
                }

                Spacer(minLength: 8)

                VStack(spacing: 2) {
                    Text("发薪月（当月课 · 次月发薪）")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Text(ScheduleEngine.monthTitle(selectedMonth))
                        .font(.system(size: isWide ? 24 : 21, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }

                Spacer(minLength: 8)

                monthArrow("chevron.right") {
                    selectedMonth = ScheduleEngine.addMonths(selectedMonth, 1)
                }
            }

            if !isDefaultPaydayMonth {
                Button("回到待结算月 · \(ScheduleEngine.monthTitle(defaultPaydayMonth))") {
                    selectedMonth = defaultPaydayMonth
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.surfaceMuted))
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func monthArrow(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.surface))
                .overlay(Circle().stroke(Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var summaryHero: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("\(ScheduleEngine.monthTitle(selectedMonth))发薪合计")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.onInkMuted)
                Spacer()
                Image(systemName: "banknote")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.onInkMuted)
            }

            Text(settlementCycleSummary)
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.onInkMuted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            Text(ScheduleEngine.currency(settlement.totalAmount))
                .font(.system(size: isWide ? 48 : 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.48)

            HStack(spacing: 8) {
                if settlement.institutionCount > 0 {
                    heroChip("\(settlement.institutionCount) 家机构")
                }
                if settlement.independentCount > 0 {
                    heroChip("\(settlement.independentCount) 位独立学生")
                }
                heroChip("\(settlement.totalLessons) 节课")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.ink)
        )
    }

    private var settlementCycleSummary: String {
        let items = settlement.items
        guard let first = items.first else { return "当月课 · 次月发薪" }
        let starts = Set(items.map { ScheduleEngine.dateKey(from: $0.periodStart) })
        let ends = Set(items.map { ScheduleEngine.dateKey(from: $0.periodEndExclusive) })
        if starts.count == 1, ends.count == 1 {
            let end = ScheduleEngine.addDays(first.periodEndExclusive, -1)
            return "统计 \(fullDateText(first.periodStart))–\(fullDateText(end)) 的课"
        }
        return "含 1 号发薪（上月整月）与 15 号发薪（上月15日–本月14日）"
    }

    private func fullDateText(_ date: Date) -> String {
        let comps = ScheduleEngine.calendar.dateComponents([.year, .month, .day], from: date)
        return "\(comps.year ?? 0)年\(comps.month ?? 0)月\(comps.day ?? 0)日"
    }

    private func heroChip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Color.white.opacity(0.12)))
    }

    private var ruleNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 1)

            Text("默认打开下一个月的发薪月：当月上的课在次月发薪月结算（例如 12 月课在次年 1 月发薪月汇总）。1号发薪：统计上月1日到月末；15号发薪：统计上月15日到本月14日。每位学生填写「每小时多少钱」，每节课按「每小时单价 × 本节实际时长」计算节价：1 小时、1.5 小时、2 小时的课会自动算出不同的节价；单节改价则按改后的固定金额计算。挂靠机构的学生归到对应机构统一结算；不挂靠机构的独立学生按本人姓名单独结算（默认每月1号，可在学生资料里改成15号）。")
                .font(.caption)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.accentSoft)
        )
    }
}