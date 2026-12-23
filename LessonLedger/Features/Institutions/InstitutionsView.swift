import SwiftUI

private struct InstitutionCard: View {
    let institution: Institution
    let sessionCount: Int
    let students: [Student]
    let stats: [StudentLessonStat]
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

    /// 每位学生的明细：几节课、合计多少小时、每小时单价、该学生总价。
    private var studentDetailList: some View {
        if stats.isEmpty {
            return AnyView(
                Text("还没有学生，点击添加学生并填写各自的每小时单价")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.paper)
                    )
            )
        }
        return AnyView(
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(stats.enumerated()), id: \.element.id) { index, stat in
                    if index > 0 {
                        Rectangle()
                            .fill(Theme.line.opacity(0.45))
                            .frame(height: 1)
                    }
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(stat.student.name)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text("\(stat.lessonCount) 节 · \(ScheduleEngine.durationText(startMinutes: 0, endMinutes: stat.totalMinutes))")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        Spacer(minLength: 8)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(ScheduleEngine.currency(stat.student.pricePerLesson)) / 小时")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            Text("合计 \(ScheduleEngine.currency(stat.totalPrice))")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .padding(.vertical, 7)
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.paper)
            )
        )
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

                studentDetailList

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
                        Text("/ 小时")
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

private struct IndependentStudentCard: View {
    let student: Student
    let sessionCount: Int
    let action: () -> Void

    private var color: Color {
        Theme.institutionColor(student.colorIndex ?? Theme.stableColorIndex(for: student.name))
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(color.opacity(0.14))
                        Image(systemName: "person.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(color)
                    }
                    .frame(width: 44, height: 44)

                    Spacer(minLength: 8)

                    Text(student.effectivePayday.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(color.opacity(0.12)))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(student.name)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text("\(student.displayName == student.name ? "独立学生" : student.displayName) · 家长直接结算 · 已排 \(sessionCount) 节课")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Text("不挂靠机构，结算页直接显示学生姓名「\(student.name)」，按\(student.effectivePayday.title)单独汇总（\(student.effectivePayday.cycleDescription)）。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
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
                    Text(ScheduleEngine.currency(student.pricePerLesson))
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                    Text("/ 小时")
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
    @State private var showNewStudent = false
    @State private var editingInstitution: Institution?
    @State private var editingStudent: Student?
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

                        addStudentCard

                        if !store.independentStudents.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                sectionHeader(
                                    title: "独立学生（家长直接结算）",
                                    subtitle: "不挂靠机构，结算时直接按学生姓名单独列出，可各自设置 1 号或 15 号发薪日。"
                                )

                                LazyVGrid(columns: gridColumns, spacing: 14) {
                                    ForEach(store.independentStudents) { student in
                                        IndependentStudentCard(
                                            student: student,
                                            sessionCount: store.sessionCount(forStudent: student.id)
                                        ) {
                                            editingStudent = student
                                        }
                                    }
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .center, spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("机构")
                                        .font(.headline)
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("挂靠机构的学生按机构发薪日统一结算")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                }
                                Spacer(minLength: 8)
                                Button {
                                    showNewInstitution = true
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "plus")
                                            .font(.system(size: 11, weight: .bold))
                                        Text("添加机构")
                                            .font(.caption.weight(.semibold))
                                    }
                                    .foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(Theme.surface))
                                    .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }

                            if store.data.institutions.isEmpty {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("还没有机构")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.textPrimary)
                                    Text("需要走机构统一结算时再添加机构；只带私教学生可以直接用上面的「添加学生」。")
                                        .font(.caption)
                                        .foregroundStyle(Theme.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cardSurface(cornerRadius: 18, fill: Theme.surface)
                            } else {
                                LazyVGrid(columns: gridColumns, spacing: 14) {
                                    ForEach(store.data.institutions) { institution in
                                        InstitutionCard(
                                            institution: institution,
                                            sessionCount: store.sessionCount(for: institution.id),
                                            students: store.students(for: institution.id),
                                            stats: store.lessonStats(for: institution.id)
                                        ) {
                                            editingInstitution = institution
                                        }
                                    }
                                }
                            }
                        }

                        Text("每位学生按自己的「每小时多少钱」计算课时费，每节课再按实际时长折算节价：1 小时、1.5 小时、2 小时的课会自动算出不同金额。挂靠机构的学生跟随机构发薪日；不挂靠机构的独立学生把学生本人当成单独的结算单位，结算页直接显示学生姓名并单独汇总。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, isWide ? 28 : 16)
                    .padding(.top, 4)
                    .padding(.bottom, 118)
                    .frame(maxWidth: 1120)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle("学生与机构")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showNewStudent = true
                    } label: {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Theme.surface))
                            .overlay(Circle().stroke(Theme.line, lineWidth: 1))
                    }
                    .accessibilityLabel("添加学生")

                    Button {
                        showNewInstitution = true
                    } label: {
                        Image(systemName: "building.2")
                            .font(.system(size: 14, weight: .semibold))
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
            .sheet(isPresented: $showNewStudent) {
                StudentFormView()
                    .environmentObject(store)
            }
            .sheet(item: $editingStudent) { student in
                StudentFormView(student: student)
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

    private var addStudentCard: some View {
        Button {
            showNewStudent = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.accent)
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 46, height: 46)
                .shadow(color: Theme.accent.opacity(0.25), radius: 5, x: 0, y: 3)

                VStack(alignment: .leading, spacing: 3) {
                    Text("添加学生")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("先填学生姓名和每小时单价，再选择挂靠机构；也可以不挂靠机构，由家长直接结算。")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Theme.accentWarmSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.accentWarmLine, lineWidth: 1)
            )
            .shadow(color: Theme.ink.opacity(0.04), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("添加学生")
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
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
                Text("可以先体验课表、学生单价和结算，再清空录入自己的学生、机构与课程。")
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