import SwiftUI

struct SessionFormView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    let session: CourseSession?

    @State private var selectedDate: Date
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var institutionID: UUID?
    @State private var studentName: String
    @State private var priceText: String
    @State private var didPrepare = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var showDeleteSingle = false
    @State private var showDeleteBatch = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case student
        case price
    }

    init(session: CourseSession? = nil, initialDate: Date? = nil, initialPeriod: PeriodSlot? = nil) {
        self.session = session
        let baseDate = session.flatMap { ScheduleEngine.date(fromKey: $0.date) }
            ?? initialDate
            ?? Date()
        let start = session?.startMinutes ?? initialPeriod?.startMinutes ?? 19 * 60
        let end = session?.endMinutes ?? initialPeriod?.endMinutes ?? 21 * 60

        _selectedDate = State(initialValue: ScheduleEngine.startOfDay(baseDate))
        _startTime = State(initialValue: ScheduleEngine.dateForTime(minutes: start))
        _endTime = State(initialValue: ScheduleEngine.dateForTime(minutes: end))
        _institutionID = State(initialValue: session?.institutionID)
        _studentName = State(initialValue: session?.studentName ?? "")
        _priceText = State(initialValue: session?.customPrice.map { ScheduleEngine.plainString($0) } ?? "")
    }

    private var startMinutes: Int {
        ScheduleEngine.minutesFromTime(startTime)
    }

    private var endMinutes: Int {
        ScheduleEngine.minutesFromTime(endTime)
    }

    private var matchedPeriod: (index: Int, period: PeriodSlot)? {
        guard let index = ScheduleEngine.periodIndex(
            forStartMinutes: startMinutes,
            in: store.data.periods
        ) else { return nil }
        return (index, store.data.periods[index])
    }

    private var selectedInstitution: Institution? {
        guard let institutionID else { return nil }
        return store.institution(for: institutionID)
    }

    private var batchCount: Int {
        guard let batchID = session?.batchID else { return 0 }
        return store.batchCount(for: batchID)
    }

    private var screenTitle: String {
        session == nil ? "添加单节课程" : "编辑课程"
    }

    private var screenSubtitle: String {
        let weekday = ScheduleEngine.weekdayName(ScheduleEngine.weekdayIndex(for: selectedDate))
        return "\(ScheduleEngine.dayTitle(selectedDate)) \(weekday) · \(ScheduleEngine.timeText(minutes: startMinutes))–\(ScheduleEngine.timeText(minutes: endMinutes))"
    }

    var body: some View {
        ZStack {
            Theme.paper.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetTopBar(title: screenTitle, subtitle: screenSubtitle) {
                        dismiss()
                    }

                    if store.data.institutions.isEmpty {
                        EmptyStateView(
                            icon: "building.2",
                            title: "还没有机构",
                            message: "请先到「机构」页添加机构和课时单价，再回来排课。"
                        )
                    } else {
                        dateTimeCard
                        lessonCard
                        if session != nil {
                            manageCard
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 112)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            if !store.data.institutions.isEmpty {
                bottomBar
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") {
                    focusedField = nil
                }
            }
        }
        .onAppear(perform: prepareIfNeeded)
        .alert("无法保存", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .alert("仅删除这一节？", isPresented: $showDeleteSingle) {
            Button("删除这一节", role: .destructive) {
                deleteSingle()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后，这节课不再出现在课表中，也不会计入课时费结算。")
        }
        .alert("删除整个批次？", isPresented: $showDeleteBatch) {
            Button("删除本批次 \(batchCount) 节", role: .destructive) {
                deleteWholeBatch()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("会删除和这节课一起批量添加的全部 \(batchCount) 节课程，课表与结算金额都会随之变化。")
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private var dateTimeCard: some View {
        FormCard("上课日期与时间") {
            HStack {
                Text("日期")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                DatePicker(
                    "上课日期",
                    selection: $selectedDate,
                    displayedComponents: .date
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            HStack {
                FieldLabel("开始")
                Spacer()
                DatePicker(
                    "开始时间",
                    selection: $startTime,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            HStack {
                FieldLabel("结束")
                Spacer()
                DatePicker(
                    "结束时间",
                    selection: $endTime,
                    displayedComponents: .hourAndMinute
                )
                .labelsHidden()
                .environment(\.locale, Locale(identifier: "zh_CN"))
            }

            if let matchedPeriod {
                Text("将排入第\(matchedPeriod.index + 1)节（\(ScheduleEngine.timeText(minutes: matchedPeriod.period.startMinutes))–\(ScheduleEngine.timeText(minutes: matchedPeriod.period.endMinutes))）。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var lessonCard: some View {
        FormCard("机构与学生") {
            HStack {
                Text("机构")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Picker("机构", selection: $institutionID) {
                    ForEach(store.data.institutions) { institution in
                        Text(institution.name).tag(Optional(institution.id))
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .tint(Theme.textPrimary)
            }

            if let institution = selectedInstitution {
                Text("机构默认课时费 \(ScheduleEngine.currency(institution.pricePerLesson)) / 节 · \(institution.payday.title)发薪")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("学生 / 课程名称")
                TextField("如：陈一诺 / 一对二", text: $studentName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .inputSurface()
                    .focused($focusedField, equals: .student)
            }

            VStack(alignment: .leading, spacing: 7) {
                FieldLabel("本节单价（可选）")
                TextField(pricePlaceholder, text: $priceText)
                    .keyboardType(.decimalPad)
                    .inputSurface()
                    .focused($focusedField, equals: .price)
                Text("不填就按机构单价计算；填写后，这一节单独按该单价结算。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var manageCard: some View {
        FormCard("管理课程") {
            if let batchID = session?.batchID, batchCount > 1 {
                Button {
                    showDeleteBatch = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash")
                        Text("删除本批次全部 \(batchCount) 节")
                        Spacer()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)

                Text("这节课是通过批量添加生成的，同一批次共有 \(batchCount) 节。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }

            Button {
                showDeleteSingle = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "minus.circle")
                    Text("仅删除这一节")
                    Spacer()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
        }
    }

    private var pricePlaceholder: String {
        if let institution = selectedInstitution {
            return "默认 \(ScheduleEngine.currency(institution.pricePerLesson)) / 节"
        }
        return "按机构默认单价"
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.line)
                .frame(height: 1)
            PrimaryActionButton(
                title: session == nil ? "添加课程" : "保存修改",
                action: submit
            )
            .padding(.horizontal, 18)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(Theme.paper)
    }

    private func prepareIfNeeded() {
        guard !didPrepare else { return }
        didPrepare = true
        if institutionID == nil {
            institutionID = store.data.institutions.first?.id
        }
    }

    private func fail(_ message: String) {
        errorMessage = message
        showError = true
    }

    private func deleteSingle() {
        guard let session else { return }
        store.deleteSession(session.id)
        dismiss()
    }

    private func deleteWholeBatch() {
        guard let batchID = session?.batchID else { return }
        store.deleteBatch(batchID)
        dismiss()
    }

    private func submit() {
        focusedField = nil
        guard let institutionID, store.institution(for: institutionID) != nil else {
            fail("请先添加并选择机构。")
            return
        }

        let name = studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            fail("请填写学生或课程名称。")
            return
        }

        let start = ScheduleEngine.minutesFromTime(startTime)
        let end = ScheduleEngine.minutesFromTime(endTime)
        guard end > start else {
            fail("结束时间要晚于开始时间。")
            return
        }

        var customPrice: Decimal?
        let trimmedPrice = priceText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedPrice.isEmpty {
            guard let parsed = ScheduleEngine.parsePrice(trimmedPrice), parsed > 0 else {
                fail("本节单价需要是大于 0 的数字，或者留空按机构单价计算。")
                return
            }
            customPrice = parsed
        }

        guard let periodIndex = ScheduleEngine.periodIndex(
            forStartMinutes: start,
            in: store.data.periods
        ) else {
            fail("课表还没有可用时段。")
            return
        }
        let period = store.data.periods[periodIndex]
        let dateKey = ScheduleEngine.dateKey(from: selectedDate)

        if let conflict = store.conflictingSession(
            date: dateKey,
            periodID: period.id,
            excluding: session?.id
        ) {
            fail("\(ScheduleEngine.dayTitle(selectedDate)) 第\(periodIndex + 1)节已有「\(conflict.studentName)」，请调整日期或时间。")
            return
        }

        let updated = CourseSession(
            id: session?.id ?? UUID(),
            batchID: session?.batchID,
            date: dateKey,
            periodID: period.id,
            startMinutes: start,
            endMinutes: end,
            institutionID: institutionID,
            studentName: name,
            customPrice: customPrice
        )
        store.saveSession(updated)
        dismiss()
    }
}