import SwiftUI

enum AppTab: Hashable {
    case schedule
    case settlement
    case institutions
    case backup
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .schedule

    var body: some View {
        TabView(selection: $selectedTab) {
            ScheduleView(onOpenInstitutions: {
                selectedTab = .institutions
            })
            .tabItem {
                Label("课表", systemImage: "calendar")
            }
            .tag(AppTab.schedule)

            SettlementView(onOpenInstitutions: {
                selectedTab = .institutions
            })
            .tabItem {
                Label("结算", systemImage: "banknote")
            }
            .tag(AppTab.settlement)

            InstitutionsView()
                .tabItem {
                    Label("机构", systemImage: "building.2")
                }
                .tag(AppTab.institutions)

            BackupView()
                .tabItem {
                    Label("备份", systemImage: "icloud")
                }
                .tag(AppTab.backup)
        }
        .tint(Theme.accent)
        .onAppear {
            store.syncNow()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                store.syncNow()
            }
        }
    }
}