import SwiftUI

enum AppTab: Hashable {
    case schedule
    case institutions
    case more
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .schedule

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            VStack(spacing: 0) {
                Group {
                    switch selectedTab {
                    case .schedule:
                        ScheduleView(onOpenInstitutions: {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                selectedTab = .institutions
                            }
                        })
                    case .institutions:
                        InstitutionsView()
                    case .more:
                        MoreView(onOpenInstitutions: {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                selectedTab = .institutions
                            }
                        })
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                tabBar
            }
        }
        .onAppear {
            store.syncNow()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.syncNow()
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.schedule, title: "课表", icon: "calendar")
            tabButton(.institutions, title: "机构", icon: "house")
            tabButton(.more, title: "更多", icon: "ellipsis")
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(
            Theme.surface.opacity(0.97)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Theme.line)
                        .frame(height: 1)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func tabButton(_ tab: AppTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedTab = tab
            }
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
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}