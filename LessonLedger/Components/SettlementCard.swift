import SwiftUI

struct SettlementCard: View {
    let item: InstitutionSettlement
    @State private var isExpanded = false

    private var color: Color {
        Theme.institutionColor(item.institution.colorIndex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                header
                cycleRail
                amountRow

                if item.lines.isEmpty {
                    Text("本期没有排课，金额为 0")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(18)

            if isExpanded && !item.lines.isEmpty {
                DashedDivider()
                    .padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(item.lines) { line in
                        detailRow(line)
                    }
                }
                .padding(18)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 22)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(color)
                .frame(width: 5, height: 40)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.institution.name)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                Text(item.isIndependent
                     ? "\(ScheduleEngine.dayTitle(item.settlementDate))发薪 · 独立学生（家长直接结算）"
                     : "\(ScheduleEngine.dayTitle(item.settlementDate))发薪")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            Spacer(minLength: 8)

            Text(item.institution.payday.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(color.opacity(0.12)))
        }
    }

    private var cycleRail: some View {
        let periodEnd = ScheduleEngine.addDays(item.periodEndExclusive, -1)
        return HStack(spacing: 10) {
            Text(ScheduleEngine.shortMonthDay(item.periodStart))
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)

            HStack(spacing: 5) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Rectangle()
                    .fill(color.opacity(0.32))
                    .frame(height: 1.5)
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }

            Text(ScheduleEngine.shortMonthDay(periodEnd))
                .font(.system(.caption, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.paper)
        )
    }

    private var amountRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ScheduleEngine.currency(item.totalAmount))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.62)

            Text("\(item.totalLessons) 节")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)

            Spacer(minLength: 8)

            if !item.lines.isEmpty {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(isExpanded ? "收起" : "核对明细")
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.surfaceMuted))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func detailBreakdown(_ line: SettlementLine) -> String {
        if line.isCustomPrice {
            return "\(line.count) 节 · 每节 \(ScheduleEngine.currency(line.perSessionAmount))（本节单独改价）"
        }
        return "\(line.count) 节 · 每节 \(ScheduleEngine.currency(line.perSessionAmount))（\(ScheduleEngine.currency(line.hourlyRate))/小时 × \(line.durationText)）"
    }

    private func detailRow(_ line: SettlementLine) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(line.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(ScheduleEngine.currency(line.amount))
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
            }

            Text(detailBreakdown(line))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(line.datesText)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct DashedDivider: View {
    var body: some View {
        GeometryReader { geometry in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: geometry.size.width, y: 0))
            }
            .stroke(Theme.line, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(height: 1)
    }
}