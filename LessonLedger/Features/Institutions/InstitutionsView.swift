import SwiftUI

private struct InstitutionCard: View {
    let institution: Institution
    let sessionCount: Int
    let students: [Student]
    let action: () -> Void

    private var color: Color {
        Theme.institutionColor(institution.colorIndex)
    }

    private var priceHeadline: String {
        guard !students.isEmpty else { return "待设单价" }
        let prices = students.map { $0.pricePerLesson }
        let minPrice = prices.min() ?? .zero
        let maxPrice = prices.max() ?? .zero
        if minPrice == maxPrice {
            return ScheduleEngine.currency(minPrice)
        }
        return "\(ScheduleEngine.currency(minPrice))–\(ScheduleEngine.currency(maxPrice))"
    }

    private var studentSummary: String {
        if students.isEmpty {
            return "还没有学生，点击添加学生和各自的课时单价"
        }
        let parts = students.prefix(4).map { student in
            "\(student.name) \(ScheduleEngine.currency(student.pricePerLesson))"
        }
        var text = parts.joined(separator: " · ")
        if students.count > 4 {
            text += " 等 \(students.count) 位"
        }
        return text
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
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
                    Text("\(students.count) 位学生 · 已排 \(sessionCount) 节课 · \(institution.payday.cycleDescription)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }

                Text(studentSummary)
                    .font(.caption)
                    .foregroundStyle(students.isEmpty ? Theme.accent : Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.paper)
                    )

                Rectangle()
                    .fill(Theme.line)
                    .frame(height: 1)

                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(priceHeadline)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(students.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                    if !students.isEmpty {
                        Text("/ 节")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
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
                                message: "设置机构名称和每月发薪日；学生和各自的课时单价可以在这里添加，也可以在排课时直接新增。",
                                buttonTitle: "添加机构",
                                action: { showNewInstitution = true }
                            )
                        } else {
                            LazyVGrid(columns: gridColumns, spacing: 14) {
                                ForEach(store.data.institutions) { institution in
                                    InstitutionCard(
                                        institution: institution,
                                        sessionCount: store.sessionCount(for: institution.id),
                                        students: store.students(for: institution.id)
                                    ) {
                                        editingInstitution = institution
                                    }
                                }
                            }

                            Text("同一机构可以有多位学生，每位学生按自己的「元 / 节」单价计算课时费，不按时长折算。发薪日只支持每月 1 号或 15 号，结算区间会自动切分。")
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
                InstitutionFormView(
                    institution: institution,
                    existingStudents: store.students(for: institution.id)
                )
                .environmentObject(store)
            }
            .alert("恢复示例数据？", isPresented: $showResetConfirm) {
                Button("恢复示例", role: .destructive) {
                    store.resetToSample()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会覆盖当前全部机构、学生、课程和学期设置，替换为示例数据。")
            }
            .alert("清空全部数据？", isPresented: $showClearConfirm) {
                Button("清空", role: .destructive) {
                    store.clearAll()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会删除全部机构、学生和排课记录，且无法撤销。")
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
                Text("可以先体验课表、学生单价和结算，再清空录入自己的机构与课程。")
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