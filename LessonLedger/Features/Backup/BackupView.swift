import SwiftUI
import UniformTypeIdentifiers
import Foundation

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BackupView: View {
    @EnvironmentObject private var store: AppStore

    var onClose: (() -> Void)? = nil

    @State private var showFolderPicker = false
    @State private var showExporter = false
    @State private var exportDocument: BackupDocument?
    @State private var showRestoreImporter = false
    @State private var pendingRestoreData: Data?
    @State private var showRestoreConfirm = false
    @State private var pendingFolderURL: URL?
    @State private var showFolderChoice = false
    @State private var showDisconnectConfirm = false
    @State private var showForcePushConfirm = false
    @State private var message: String?

    private var isSyncing: Bool {
        if case .syncing = store.syncState { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        statsCard
                        cloudCard
                        manualCard
                        guideCard

                        if let message {
                            Text(message)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Theme.surface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Theme.line, lineWidth: 1)
                                )
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            }
            .background(Theme.paper.ignoresSafeArea())
            .navigationTitle("备份")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                if let onClose {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("完成") {
                            onClose()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    }
                }
            }
        }
        .onAppear {
            store.syncNow()
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            handleFolderResult(result)
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "课时账本备份-\(ScheduleEngine.dateKey(from: Date()))"
        ) { result in
            switch result {
            case .success:
                message = "备份文件已导出，可以保存到 iCloud Drive、文件，或通过 AirDrop 发到其他设备。"
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError {
                    message = "导出失败：\(error.localizedDescription)"
                }
            }
            exportDocument = nil
        }
        .fileImporter(
            isPresented: $showRestoreImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleRestoreResult(result)
        }
        .alert("从备份恢复？", isPresented: $showRestoreConfirm) {
            Button("恢复并覆盖本机", role: .destructive) {
                if let raw = pendingRestoreData, store.importBackup(from: raw) {
                    message = "已从备份恢复课表数据。"
                } else {
                    message = "备份文件无法读取，恢复失败。"
                }
                pendingRestoreData = nil
            }
            Button("取消", role: .cancel) {
                pendingRestoreData = nil
            }
        } message: {
            Text("会覆盖本机当前的机构、学生、课程和结算数据；如果已连接同步文件夹，也会同步写入文件夹。建议先导出当前数据做备份。")
        }
    }

    // MARK: - Cards

    private var statsCard: some View {
        HStack(spacing: 0) {
            statItem("\(store.data.institutions.count)", "机构")
            statDivider
            statItem("\(store.data.students.count)", "学生")
            statDivider
            statItem("\(store.data.sessions.count)", "已排课程")
        }
        .padding(.vertical, 13)
        .padding(.horizontal, 6)
        .cardSurface(cornerRadius: 18)
    }

    private func statItem(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(width: 1, height: 28)
    }

    private var cloudCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(Theme.accentSoft)
                    Image(systemName: "icloud.and.arrow.up.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 44, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text("iCloud Drive 课表同步")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("多台 iPhone / iPad 共用同一个 iCloud Drive 文件夹")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                statusBadge
            }

            if store.isCloudConnected {
                connectedContent
            } else {
                Text("不用付费开发者账号：在「文件」App 的 iCloud Drive 里建一个文件夹（如「课时账本」），在这里选中它。其他设备也选同一个文件夹，就能查看同一份课表。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                PrimaryActionButton(title: "选择 iCloud Drive 文件夹") {
                    message = nil
                    showFolderPicker = true
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(cornerRadius: 22)
        .confirmationDialog(
            "文件夹里已有课表备份",
            isPresented: $showFolderChoice,
            titleVisibility: .visible
        ) {
            Button("用云端数据覆盖本机", role: .destructive) {
                if let url = pendingFolderURL {
                    if store.connectCloudFolder(at: url, preferCloud: true) {
                        message = "已连接同步文件夹，并载入了里面已有的课表备份。"
                    }
                }
                pendingFolderURL = nil
            }
            Button("用本机数据覆盖云端") {
                if let url = pendingFolderURL {
                    if store.connectCloudFolder(at: url, preferCloud: false) {
                        message = "已连接同步文件夹，并用本机课表更新了里面的备份。"
                    }
                }
                pendingFolderURL = nil
            }
            Button("取消", role: .cancel) {
                pendingFolderURL = nil
            }
        } message: {
            Text("这个文件夹里已经有 lesson-ledger-data.json。\n选「用云端数据覆盖本机」会载入其他设备同步过去的课表；选「用本机数据覆盖云端」会把本机课表写入文件夹。")
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch store.syncState {
        case .localOnly:
            badge("未开启", color: Theme.textSecondary, background: Theme.surfaceMuted)
        case .syncing:
            badge("同步中", color: Theme.accent, background: Theme.accentSoft)
        case .synced(_):
            badge("已同步", color: Theme.success, background: Theme.successSoft)
        case .conflict:
            badge("有冲突", color: Theme.danger, background: Theme.dangerSoft)
        case .error(_):
            badge("需处理", color: Theme.danger, background: Theme.dangerSoft)
        }
    }

    private func badge(_ text: String, color: Color, background: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }

    private var connectedContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.surfaceMuted))
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.cloudFolderName ?? "同步文件夹")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                    Text("同步文件：lesson-ledger-data.json")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 4)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.paper)
            )

            statusDetail

            PrimaryActionButton(
                title: isSyncing ? "正在同步…" : "立即同步",
                isEnabled: !isSyncing
            ) {
                message = nil
                store.syncNow()
            }

            HStack(spacing: 10) {
                Button {
                    message = nil
                    showFolderPicker = true
                } label: {
                    Label("更换文件夹", systemImage: "folder.badge.gearshape")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.surfaceMuted)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    showDisconnectConfirm = true
                } label: {
                    Label("断开同步", systemImage: "icloud.slash")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.dangerSoft)
                        )
                }
                .buttonStyle(.plain)
                .confirmationDialog(
                    "断开同步？",
                    isPresented: $showDisconnectConfirm,
                    titleVisibility: .visible
                ) {
                    Button("断开同步", role: .destructive) {
                        store.disconnectCloudFolder()
                        message = "已断开同步。本机数据和 iCloud Drive 文件夹里的备份都会保留。"
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("只会断开本机与这个文件夹的连接，不会删除本机数据或文件夹里的备份。")
                }
            }

            Text("每次修改会自动写入文件夹；在另一台设备打开 App、进入本页或点「立即同步」时会载入最新课表。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var statusDetail: some View {
        switch store.syncState {
        case .localOnly:
            EmptyView()
        case .syncing:
            Text("正在检查云端是否有更新…")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        case .synced(let date):
            Text("上次同步：\(dateTimeText(date))")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        case .conflict:
            VStack(alignment: .leading, spacing: 10) {
                Text("本机和同步文件夹里的课表都发生了变化，无法自动判断保留哪一份。请选择要保留的版本：")
                    .font(.caption)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    if store.resolveConflictPreferCloud() {
                        message = "已用云端数据覆盖本机课表。"
                    }
                } label: {
                    Label("用云端覆盖本机", systemImage: "icloud.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.dangerSoft)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    if store.forcePushLocalToCloud() {
                        message = "已用本机数据覆盖云端课表。"
                    }
                } label: {
                    Label("用本机覆盖云端", systemImage: "icloud.and.arrow.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.ink)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.dangerSoft.opacity(0.45))
            )
        case .error(let text):
            VStack(alignment: .leading, spacing: 10) {
                Text(text)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
                Text("如果云端文件损坏或无法识别，可以用本机当前数据重新覆盖云端。")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    showForcePushConfirm = true
                } label: {
                    Label("用本机数据覆盖云端", systemImage: "icloud.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.dangerSoft))
                }
                .buttonStyle(.plain)
                .confirmationDialog(
                    "用本机数据覆盖云端？",
                    isPresented: $showForcePushConfirm,
                    titleVisibility: .visible
                ) {
                    Button("覆盖云端", role: .destructive) {
                        if store.forcePushLocalToCloud() {
                            message = "已用本机课表覆盖同步文件夹里的备份。"
                        }
                    }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("会把当前本机的数据写入同步文件夹，覆盖云端现有文件。")
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.dangerSoft.opacity(0.45))
            )
        }
    }

    private var manualCard: some View {
        FormCard("手动备份与恢复") {
            Text("如果暂时不想连接同步文件夹，也可以随时导出备份文件，保存到「文件」、iCloud Drive 或通过 AirDrop 发到其他设备；换设备时导入即可恢复全部机构、学生、课程和发薪日设置。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                exportDocument = BackupDocument(data: store.exportBackupData())
                showExporter = true
            } label: {
                manualActionRow(
                    icon: "square.and.arrow.up",
                    title: "导出备份文件",
                    subtitle: "生成 .json 备份，可保存到 iCloud Drive 或发给其他设备",
                    color: Theme.ink,
                    background: Theme.surfaceMuted
                )
            }
            .buttonStyle(.plain)

            Button {
                showRestoreImporter = true
            } label: {
                manualActionRow(
                    icon: "square.and.arrow.down",
                    title: "从备份文件恢复",
                    subtitle: "选择之前导出的 .json 备份，覆盖本机数据",
                    color: Theme.accent,
                    background: Theme.accentSoft
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func manualActionRow(
        icon: String,
        title: String,
        subtitle: String,
        color: Color,
        background: Color
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(Circle().fill(background))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.paper)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.line, lineWidth: 1)
        )
    }

    private var guideCard: some View {
        FormCard("多设备同步步骤") {
            guideStep(
                number: "1",
                text: "在当前设备点「选择 iCloud Drive 文件夹」，到「文件」App 的 iCloud Drive 里新建或选择一个文件夹，例如「课时账本」。"
            )
            guideStep(
                number: "2",
                text: "在另一台 iPhone / iPad 上确认登录同一个 Apple ID、已开启 iCloud Drive；打开「课时账本」→「备份」→ 选择同一个「课时账本」文件夹。如果提示已有备份，选「用云端数据覆盖本机」。"
            )
            guideStep(
                number: "3",
                text: "以后任何一台设备改了课表都会自动写回这个文件夹；其他设备打开 App 或点「立即同步」时会载入最新版本。"
            )
            Text("提示：这是通过系统「文件」的 iCloud Drive 同步，不需要付费开发者账号，也不是网页；但 iCloud Drive 传输不是即时推送，且两台设备不要同时编辑同一份课表，遇到冲突时本页会让你选择保留哪一份。")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func guideStep(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.ink))
            Text(text)
                .font(.caption)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dateTimeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - Actions

    private func handleFolderResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            if store.cloudFolderHasBackup(at: url) {
                pendingFolderURL = url
                showFolderChoice = true
            } else if store.connectCloudFolder(at: url, preferCloud: false) {
                message = "已连接同步文件夹，本机课表已写入该文件夹。"
            }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                message = "选择文件夹失败：\(error.localizedDescription)"
            }
        }
    }

    private func handleRestoreResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let didStart = url.startAccessingSecurityScopedResource()
            defer { if didStart { url.stopAccessingSecurityScopedResource() } }
            guard let raw = try? Data(contentsOf: url) else {
                message = "无法读取所选文件。"
                return
            }
            guard store.validateBackup(raw) else {
                message = "这个文件不是有效的课时账本备份。"
                return
            }
            pendingRestoreData = raw
            showRestoreConfirm = true
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError {
                message = "选择备份文件失败：\(error.localizedDescription)"
            }
        }
    }
}