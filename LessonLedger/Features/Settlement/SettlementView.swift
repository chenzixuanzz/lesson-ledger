import SwiftUI

struct SettlementView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    var onOpenInstitutions: () -> Void = {}
    var onClose: (() -> Void)? = nil

    @State private var selectedMonth: Date = ScheduleEngine.monthStart(Date())

    private var isWide: Bool { sizeClass == .regular }
    private var isCurrentMonth: Bool {
        ScheduleEngine.monthStart(selectedMonth) == ScheduleEngine.monthStart(Date())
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

                        if store.data.institutions.isEmpty {
                            EmptyStateView(
                                icon: "building.2",
                                title: "还没有可结算的机构",
                                message: "先添加机构、学生与各自的课时单价，再排入课程，这里就会按 1 号或 15 号自动汇总课时费。",
                                buttonTitle: "去添加机构",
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

                            Text("金额按排课记录自动计算。点击机构卡片里的「核对明细」，可以查看每位学生的节数、单价和实际上课日期。")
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
                    Text("发薪月")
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

            if !isCurrentMonth {
                Button("回到本月") {
                    selectedMonth = ScheduleEngine.monthStart(Date())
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

            Text(ScheduleEngine.currency(settlement.totalAmount))
                .font(.system(size: isWide ? 48 : 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.48)

            HStack(spacing: 8) {
                heroChip("\(settlement.items.count) 家机构")
                heroChip("\(settlement.totalLessons) 节课")
                heroChip("按学生单价")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.ink)
        )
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

            Text("1号发薪：统计上月1日到月末；15号发薪：统计上月15日到本月14日。只计算该机构、该结算区间内的课程，并按每位学生自己的课时单价结算。")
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