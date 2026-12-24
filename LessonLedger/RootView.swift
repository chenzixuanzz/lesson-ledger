import SwiftUI
import UIKit

// 触发云端重新构建（构建取消机制已移除，本轮推送只作为构建触发点）。
enum AppTab: Hashable {
    case schedule
    case institutions
    case more
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedTab: AppTab = .schedule
    @State private var slideDirection: Edge = .trailing
    @State private var showSignatureWarning = false

    /// 主 Dock 悬浮在内容上方，ScheduleView 需要知道它占了多少高度，
    /// 把自己的按钮栏紧贴主 Dock 上方分层放置，避免两层 Dock 相隔太远、也不遮挡课表内容。
    /// 仅在 iPhone Duo 内屏展开（regular 宽度）时 Dock 竖排到右侧，底部不再占位；
    /// iPad 虽然也是 regular 宽度，但保持底部 Dock（与 iPhone 一致的常规布局）。
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var isWide: Bool { sizeClass == .regular && !isPad }
    private var dockBottomInset: CGFloat { isWide ? 0 : (isPad ? 74 : 66) }

    private var tabIndex: Int {
        switch selectedTab {
        case .schedule: return 0
        case .institutions: return 1
        case .more: return 2
        }
    }

    private var oppositeSlide: Edge {
        slideDirection == .trailing ? .leading : .trailing
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            // 内容区域：tab 切换时整页从玻璃下方横向滑过
            ZStack {
                tabContent
                    .id(selectedTab)
                    .transition(.asymmetric(
                        insertion: .move(edge: slideDirection),
                        removal: .move(edge: oppositeSlide)
                    ))
            }
            .clipped()
        }
        .overlay(alignment: isWide ? .trailing : .bottom) {
            Group {
                if isWide {
                    sideTabBar
                        .padding(.trailing, 12)
                        .padding(.vertical, 12)
                } else {
                    tabBar
                        .padding(.horizontal, isPad ? 28 : 16)
                        .padding(.bottom, isPad ? 12 : 10)
                }
            }
        }
        .onAppear {
            store.syncNow()
            checkSignatureDeadline()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.syncNow()
                checkSignatureDeadline()
            }
        }
        .fullScreenCover(isPresented: $showSignatureWarning) {
            SignatureWarningView {
                showSignatureWarning = false
            }
        }
    }

    /// 签名倒计时剩余不足 24 小时（或已过期）时，进入 App 前弹出提醒，防止出门后才发现用不了。
    private func checkSignatureDeadline() {
        guard let signedAt = store.data.lastSignedAt else { return }
        let remaining = 7 * 24 * 60 * 60 - Date().timeIntervalSince(signedAt)
        if remaining <= 24 * 60 * 60 {
            showSignatureWarning = true
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .schedule:
            ScheduleView(
                onOpenInstitutions: {
                    switchToTab(.institutions)
                },
                bottomInset: dockBottomInset
            )
        case .institutions:
            InstitutionsView()
        case .more:
            MoreView(
                onOpenInstitutions: {
                    switchToTab(.institutions)
                }
            )
        }
    }

    /// 悬浮液态玻璃主 Dock：按钮透明化只留图标 + 文字，支持左右滑动手势切页，
    /// 切换时内容从玻璃下方滑过，玻璃折射/模糊随之变化（苹果原生液态玻璃滑动特效）。
    private var tabBar: some View {
        HStack(spacing: isPad ? 8 : 4) {
            tabButton(.schedule, title: "课表", icon: "calendar")
            tabButton(.institutions, title: "机构", icon: "house")
            tabButton(.more, title: "更多", icon: "ellipsis")
        }
        .padding(.horizontal, isPad ? 22 : 14)
        .padding(.vertical, isPad ? 10 : 7)
        .liquidGlassSurface(cornerRadius: isPad ? 36 : 30)
        .shadow(color: Theme.ink.opacity(0.12), radius: 16, x: 0, y: 8)
        .gesture(dockSwipeGesture)
        .accessibilityLabel("底部导航，左右滑动可切换页面")
    }

    /// iPhone Duo 内屏展开（regular 宽度）时的右侧淘宝式竖带：
    /// 顶部课表工具按钮（设置 / 云备份 / 加号，仅课表页显示）→ 中间 App 标志 → 底部导航（课表 / 机构 / 更多）。
    /// 液态玻璃竖立在屏幕右侧，内容（课表）铺满左侧。
    private var sideTabBar: some View {
        VStack(spacing: 0) {
            if selectedTab == .schedule {
                VStack(spacing: 11) {
                    sideToolButton(icon: "gearshape", action: postSettingsAction)
                    sideToolButton(icon: "icloud.and.arrow.up", action: postBackupAction)
                    sideToolButton(icon: "plus", isPrimary: true, action: postAddAction)
                }
                .padding(.top, 12)
            }

            Spacer(minLength: 0)

            Image(systemName: "apple.logo")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.30))
                .frame(width: 54, height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.white.opacity(0.45))
                )
                .accessibilityLabel("课时账本")

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                sideTabButton(.schedule, title: "课表", icon: "calendar")
                sideTabButton(.institutions, title: "机构", icon: "house")
                sideTabButton(.more, title: "更多", icon: "ellipsis")
            }
            .padding(.bottom, 12)
        }
        .frame(width: 76)
        .liquidGlassSurface(cornerRadius: 34)
        .shadow(color: Theme.ink.opacity(0.12), radius: 16, x: 0, y: 8)
        .gesture(sideDockSwipeGesture)
        .accessibilityLabel("右侧导航，上下滑动可切换页面")
    }

    /// 竖带工具按钮把动作发给当前显示的 ScheduleView（课表页顶部按钮的镜像入口）。
    private func postSettingsAction() { postRailAction("settings") }
    private func postBackupAction() { postRailAction("backup") }
    private func postAddAction() { postRailAction("add") }

    private func postRailAction(_ action: String) {
        NotificationCenter.default.post(
            name: .scheduleRailAction,
            object: nil,
            userInfo: ["action": action]
        )
    }

    private func sideToolButton(icon: String, isPrimary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: isPrimary ? .bold : .semibold))
                .foregroundStyle(isPrimary ? Color.white : Theme.ink)
                .frame(width: 40, height: 40)
                .background(
                    Circle()
                        .fill(isPrimary ? Theme.accent : Theme.surface)
                )
                .overlay(
                    Circle().stroke(Theme.line, lineWidth: 1).opacity(isPrimary ? 0 : 1)
                )
                .shadow(color: Theme.ink.opacity(0.05), radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon == "gearshape" ? "课表设置" : (icon == "icloud.and.arrow.up" ? "备份同步" : "添加课程"))
    }

    /// 右侧竖排 Dock 上上下滑动切换课表 / 机构 / 更多。
    private var sideDockSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 22)
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard abs(vertical) > 44, abs(vertical) > abs(horizontal) * 1.3 else { return }
                if vertical < 0 {
                    switchToTab(tabIndex + 1)
                } else {
                    switchToTab(tabIndex - 1)
                }
            }
    }

    private func sideTabButton(_ tab: AppTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            switchToTab(tab)
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Capsule()
                        .fill(isSelected ? Theme.ink : Color.clear)
                        .frame(width: 46, height: 26)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : Color(hex: "#8B958F"))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(isSelected ? Theme.ink : Color(hex: "#8B958F"))
            }
            .frame(width: 58)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    /// 在 Dock 玻璃上左右滑动即可切换课表 / 机构 / 更多，滑动方向决定内容滑入方向。
    private var dockSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 22)
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard abs(horizontal) > 44, abs(horizontal) > abs(vertical) * 1.3 else { return }
                if horizontal < 0 {
                    switchToTab(tabIndex + 1)
                } else {
                    switchToTab(tabIndex - 1)
                }
            }
    }

    private func switchToTab(_ index: Int) {
        guard index >= 0, index <= 2 else { return }
        let target: AppTab = [.schedule, .institutions, .more][index]
        switchToTab(target)
    }

    private func switchToTab(_ tab: AppTab) {
        guard tab != selectedTab else { return }
        let from = tabIndex
        slideDirection = tabOrderIndex(tab) > from ? .trailing : .leading
        withAnimation(.spring(response: 0.4, dampingFraction: 0.88)) {
            selectedTab = tab
        }
    }

    private func tabOrderIndex(_ tab: AppTab) -> Int {
        switch tab {
        case .schedule: return 0
        case .institutions: return 1
        case .more: return 2
        }
    }

    private func tabButton(_ tab: AppTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            switchToTab(tab)
        } label: {
            VStack(spacing: isPad ? 4 : 3) {
                ZStack {
                    Capsule()
                        .fill(isSelected ? Theme.ink : Color.clear)
                        .frame(width: isPad ? 58 : 46, height: isPad ? 33 : 26)
                    Image(systemName: icon)
                        .font(.system(size: isPad ? 19 : 15, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : Color(hex: "#8B958F"))
                }
                Text(title)
                    .font(.system(size: isPad ? 13 : 10.5, weight: .bold))
                    .foregroundStyle(isSelected ? Theme.ink : Color(hex: "#8B958F"))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

extension Notification.Name {
    /// 右侧竖带工具按钮 → ScheduleView 的动作转发通道。
    static let scheduleRailAction = Notification.Name("scheduleRailAction")
}

/// 签名剩余不足 24 小时（或已过期）时，进入 App 前弹出的全屏提醒。
/// 防止忘记续签，出门后才发现 App 因签名过期无法打开。
struct SignatureWarningView: View {
    @EnvironmentObject private var store: AppStore
    var onDismiss: () -> Void

    private var remaining: TimeInterval? {
        guard let signedAt = store.data.lastSignedAt else { return nil }
        return 7 * 24 * 60 * 60 - Date().timeIntervalSince(signedAt)
    }

    private var isExpired: Bool {
        (remaining ?? 1) <= 0
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Theme.ink,
                    Theme.ink.opacity(0.85),
                    Color(hex: "#1B463C")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.10))
                        .frame(width: 104, height: 104)
                    Image(systemName: isExpired ? "exclamationmark.triangle.fill" : "signature")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(isExpired ? Color(hex: "#FFB020") : Color.white)
                }

                VStack(spacing: 8) {
                    Text(isExpired ? "签名已到期" : "签名即将到期")
                        .font(.system(size: 27, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)

                    Text(warningDetail)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Color.white.opacity(0.92))
                }

                Text("本 App 使用免费开发者签名，每 7 天需要重新签名一次。\n请尽快把 iPhone 用数据线连接电脑，用 Sideloadly 重新安装一次（数据不会丢失），以免出门后 App 无法打开。")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.onInkMuted)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 28)

                Button {
                    onDismiss()
                } label: {
                    Text("我知道了")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            Capsule()
                                .fill(Color.white)
                        )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 44)
                .padding(.top, 6)
            }
            .padding(.horizontal, 20)
        }
    }

    private var warningDetail: String {
        guard let remaining, remaining > 0 else {
            return "App 可能随时无法打开"
        }
        let hours = Int(remaining / 3600)
        let minutes = Int(remaining.truncatingRemainder(dividingBy: 3600) / 60)
        if hours > 0 {
            return "剩余 \(hours) 小时 \(minutes) 分钟后到期"
        }
        return "剩余 \(minutes) 分钟后到期"
    }
}
