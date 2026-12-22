import SwiftUI

enum AppTab: Hashable {
    case schedule
    case institutions
    case backup
    case settlement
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

            SettlementView(onOpenInstitutions: {
                selectedTab = .institutions
            })
            .tabItem {
                Label("课时费", systemImage: "banknote")
            }
            .tag(AppTab.settlement)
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