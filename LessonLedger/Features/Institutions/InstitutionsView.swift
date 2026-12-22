import SwiftUI

private struct InstitutionCard: View {
    let institution: Institution
    let sessionCount: Int
    let action: () -> Void

    private var color: Color {
        Theme.institutionColor(institution.colorIndex)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(color.opacity(0.14))
                        Image(systemName: "building.2.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(color)
                    }
                    .frame(width: 44, height: 44)

                    Spacer(minLength: 8)

                    Text(institution.payday.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(color.opacity(0.12)))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(institution.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text("已排 \(sessionCount) 节课 · \(institution.payday.cycleDescription)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }

                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)

                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(ScheduleEngine.currency(institution.pricePerLesson))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("/ 节")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(cornerRadius: 22)
        }
        .buttonStyle(.plain)
    }
}

struct InstitutionsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showNewInstitution = false
    @State private var editingInstitution: Institution?
    @State private var showResetConfirm = false
    @State private var showClearConfirm = false

    private var isWide: Bool { sizeClass == .regular }

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 290), spacing: 14)]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if store.data.isSampleData {
                            sampleBanner
                        }

                        if store.data.institutions.isEmpty {
                            EmptyStateView(
                                icon: "building.2",
                                title: "添加第一家机构",
                                message: "设置机构名称、每节课的单价和每月发薪日。之后排课会自动按这里的单价计算课时费。",
                                buttonTitle: "添加机构",
                                action: { showNewInstitution = true }
                            )
                        } else {
                            LazyVGrid(columns: gridColumns, spacing: 14) {
                                ForEach(store.data.institutions) { institution in
                                    InstitutionCard(
                                        institution: institution,
                                        sessionCount: store.sessionCount(for: institution.id)
                                    ) {
                                        editingInstitution = institution
                                    }
                                }
                            }

                            Text("课时费按「元 / 节」计算，不按时长折算。发薪日只支持每月 1 号或 15 号，结算区间会自动切分。")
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
            .navigationTitle("机构")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showNewInstitution = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.surface))
                            .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    }
                    .accessibilityLabel("添加机构")

                    Menu {
                        Button {
                            showResetConfirm = true
                        } label: {
                            Label("恢复示例数据", systemImage: "arrow.counterclockwise")
                        }

                        Button(role: .destructive) {
                            showClearConfirm = true
                        } label: {
                            Label("清空全部数据", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.surface))
                            .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    }
                    .accessibilityLabel("数据管理")
                }
            }
            .sheet(isPresented: $showNewInstitution) {
                InstitutionFormView(
                    institution: nil,
                    suggestedColorIndex: store.data.institutions.count % Theme.institutionPalette.count
                )
                .environmentObject(store)
            }
            .sheet(item: $editingInstitution) { institution in
                InstitutionFormView(institution: institution)
                    .environmentObject(store)
            }
            .alert("恢复示例数据？", isPresented: $showResetConfirm) {
                Button("恢复示例", role: .destructive) {
                    store.resetToSample()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会覆盖当前全部机构、课程和学期设置，替换为示例数据。")
            }
            .alert("清空全部数据？", isPresented: $showClearConfirm) {
                Button("清空", role: .destructive) {
                    store.clearAll()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会删除全部机构、课程和排课记录，且无法撤销。")
            }
        }
    }

    private var sampleBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.accentSoft))

            VStack(alignment: .leading, spacing: 2) {
                Text("当前含示例数据")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("可以先体验课表和结算，再清空录入自己的机构与课程。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button("清空") {
                showClearConfirm = true
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Capsule().fill(Theme.ink))
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 18)
    }
}