import SwiftUI

struct MoreView: View {
    @EnvironmentObject private var store: AppStore

    var onOpenInstitutions: () -> Void = {}

    @State private var showBackup = false
    @State private var showTimetableSettings = false
    @State private var showSettlement = false

    private var backupStatusText: String {
        store.isCloudConnected ? "已连接" : "未连接"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        titleBlock
                        heroCard

                        sectionLabel("数据与课表")
                        dataCard

                        sectionLabel("课时费")
                        settlementRow

                        Text("主界面和课表截图里默认不显示任何价格；需要算钱时从「更多」最下面进入，也可以在「课表设置」里打开或关闭课表费用显示。")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                            .padding(.top, 2)

                        sectionLabel("关于本软件")
                        aboutCard
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 118)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .background(Theme.paper.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showBackup) {
                BackupView(onClose: { showBackup = false })
                    .environmentObject(store)
            }
            .sheet(isPresented: $showTimetableSettings) {
                TimetableSettingsView()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showSettlement) {
                SettlementView(
                    onOpenInstitutions: {
                        showSettlement = false
                        onOpenInstitutions()
                    },
                    onClose: { showSettlement = false }
                )
                .environmentObject(store)
            }
        }
    }

    // MARK: - Header

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("MORE")
                .font(.system(size: 10, weight: .bold))
                .tracking(1.4)
                .foregroundStyle(Theme.textSecondary)
            Text("更多")
                .font(.system(size: 31, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
        }
        .padding(.top, 2)
    }

    private var heroCard: some View {
        HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                Image(systemName: "house")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text("\(store.data.institutions.count) 家机构 · \(store.data.students.count) 位学生")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text("\(store.data.timetables.count) 个课表 · 数据已保存在本机")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.onInkMuted)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Theme.ink)
        )
        .shadow(color: Theme.ink.opacity(0.16), radius: 12, x: 0, y: 6)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 4)
            .padding(.top, 4)
    }

    // MARK: - Data menu

    private var dataCard: some View {
        VStack(spacing: 0) {
            menuRow(
                icon: "icloud",
                title: "备份与同步",
                subtitle: "iCloud 云盘文件夹 · 多设备同步",
                trailingText: backupStatusText
            ) {
                showBackup = true
            }

            menuDivider

            menuRow(
                icon: "calendar",
                title: "课表设置",
                subtitle: "切换课表、设置起止日期与费用显示"
            ) {
                showTimetableSettings = true
            }

            menuDivider

            menuRow(
                icon: "house",
                title: "机构与学生",
                subtitle: "学生时薪、发薪日、机构信息"
            ) {
                onOpenInstitutions()
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .shadow(color: Theme.shadow, radius: 12, x: 0, y: 5)
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(Theme.line.opacity(0.85))
            .frame(height: 1)
            .padding(.leading, 64)
    }

    private func menuRow(
        icon: String,
        title: String,
        subtitle: String,
        trailingText: String? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.surfaceMuted)
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                }

                Spacer(minLength: 6)

                if let trailingText {
                    Text(trailingText)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Settlement (deliberately at the very bottom)
    private var settlementRow: some View {
        Button {
            showSettlement = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.accentSoft)
                    Image(systemName: "banknote")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text("课时费结算")
                        .font(.system(size: 15.5, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("按发薪日自动汇总每位学生的课时费")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.76)
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Theme.textSecondary.opacity(0.6))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface.opacity(0.62))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.line, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("课时费结算")
    }

    // MARK: - About

    private var versionText: String {
        let marketing = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.2.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "3"
        return "\(marketing)（构建 \(build)）"
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.ink)
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 2) {
                    Text("课时账本")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("排课 · 调课 · 学生机构 · 课时费结算")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }

                Spacer(minLength: 0)
            }

            Divider()
                .overlay(Theme.line)

            aboutRow(label: "版本号", value: versionText)
            aboutRow(label: "开发者", value: "陈梓轩 · 独立开发")
            aboutRow(label: "开发时间", value: "2026 年 12 月")
            aboutRow(label: "更新时间", value: "2026 年 12 月 23 日")
            aboutRow(label: "数据存储", value: "保存在本机，可选用 iCloud 云盘备份")

            Text("专为课后辅导老师设计的私人排课账本：周课表、批量排课、调课、学生与机构管理，并按发薪日自动结算课时费。")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
        .shadow(color: Theme.shadow, radius: 12, x: 0, y: 5)
    }

    private func aboutRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 74, alignment: .leading)
            Text(value)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}