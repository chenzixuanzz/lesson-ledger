import SwiftUI
import Photos

/// 「今日课表壁纸」生成与保存：把今天的课程按“圆形、最多两排每排三个”的样式
/// 渲染成一张壁纸图片，保存到相册后用户可以设为桌面 / 锁屏壁纸，
/// 出门前不打开 App 也能一眼看到今天的课。
/// （桌面小组件因免费开发者签名无法打包扩展，用壁纸方案替代。）
struct TodayWallpaperView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var saving = false
    @State private var saved = false
    @State private var alertText: String?

    /// 今天的课，按开始时间排序，最多取前 6 节。
    private var todaySessions: [CourseSession] {
        let key = ScheduleEngine.dateKey(from: Date())
        return store.data.sessions
            .filter { $0.date == key }
            .sorted { $0.startMinutes < $1.startMinutes }
            .prefix(6)
            .map { $0 }
    }

    private var dayTitle: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter.string(from: Date())
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.paper.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("一键把今天的课程生成壁纸，保存到相册后设为桌面 / 锁屏壁纸，出门前一眼看到今天的课。")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)

                        // 等比例预览
                        wallpaperCanvas
                            .frame(width: 300, height: 650)
                            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 34, style: .continuous)
                                    .stroke(Theme.line, lineWidth: 1)
                            )
                            .shadow(color: Theme.ink.opacity(0.14), radius: 16, x: 0, y: 8)
                            .frame(maxWidth: .infinity)

                        if todaySessions.count > 6 {
                            Text("今天共 \(store.data.sessions.filter { $0.date == ScheduleEngine.dateKey(from: Date()) }.count) 节课，壁纸最多显示 6 节。")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Color(hex: "#F5A623"))
                                .padding(.horizontal, 4)
                        }

                        Button {
                            saveWallpaper()
                        } label: {
                            HStack(spacing: 7) {
                                if saving {
                                    ProgressView()
                                        .tint(Color.white)
                                } else {
                                    Image(systemName: saved ? "checkmark.circle.fill" : "square.and.arrow.down")
                                        .font(.system(size: 14, weight: .bold))
                                }
                                Text(saved ? "已保存到相册" : (saving ? "正在保存…" : "保存到相册"))
                                    .font(.system(size: 15, weight: .bold))
                            }
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                Capsule()
                                    .fill(Theme.ink)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(saving || saved)

                        Text("保存后：打开相册 → 分享 → 用作墙纸，桌面和锁屏都能看到。课程有变化时重新生成一次即可。")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.textSecondary)
                            .lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                    .padding(18)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("今日课表壁纸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Theme.ink)
                }
            }
            .alert(
                "提示",
                isPresented: Binding(
                    get: { alertText != nil },
                    set: { if !$0 { alertText = nil } }
                )
            ) {
                Button("好", role: .cancel) { }
            } message: {
                Text(alertText ?? "")
            }
        }
    }

    // MARK: - Wallpaper canvas

    private var wallpaperCanvas: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hex: "#0D2B26"),
                    Color(hex: "#123A31"),
                    Color(hex: "#1B463C")
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 0) {
                // 顶部：日期与标题
                VStack(spacing: 6) {
                    Text(dayTitle)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.72))

                    Text("今日课表")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color.white)
                }
                .padding(.top, 74)

                Spacer(minLength: 26)

                if todaySessions.isEmpty {
                    emptyState
                } else {
                    circlesArea
                }

                Spacer(minLength: 26)

                VStack(spacing: 5) {
                    Text(todaySessions.isEmpty ? "今天没有安排课程" : "今天共 \(todaySessions.count) 节课")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.85))

                    Text("课时账本")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                .padding(.bottom, 56)
            }
        }
        .frame(width: 390, height: 844)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 44, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.5))
            Text("今天休息")
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
    }

    /// 圆形课程区：≤4 节一排居中；5 节 3+2 居中；6 节 3+3。
    private var circlesArea: some View {
        let count = todaySessions.count
        let firstRow = min(count, 3)
        let secondRow = count > 3 ? count - 3 : 0

        return VStack(spacing: 26) {
            HStack(spacing: 22) {
                ForEach(0..<firstRow, id: \.self) { index in
                    courseCircle(todaySessions[index])
                }
            }
            .frame(maxWidth: .infinity)

            if secondRow > 0 {
                HStack(spacing: 22) {
                    ForEach(firstRow..<firstRow + secondRow, id: \.self) { index in
                        courseCircle(todaySessions[index])
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func courseCircle(_ session: CourseSession) -> some View {
        let tint = tintFor(session)
        return ZStack {
            Circle()
                .fill(tint.fill)
                .overlay(
                    Circle()
                        .stroke(Color.white.opacity(0.22), lineWidth: 1.4)
                )
                .shadow(color: Color.black.opacity(0.25), radius: 9, x: 0, y: 5)

            VStack(spacing: 5) {
                Text(ScheduleEngine.timeText(minutes: session.startMinutes))
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Text(session.studentName)
                    .font(.system(size: 17, weight: .heavy))
                    .foregroundStyle(tint.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
        }
        .frame(width: 104, height: 104)
    }

    private func tintFor(_ session: CourseSession) -> Theme.InstitutionTint {
        if let studentID = session.studentID,
           let student = store.student(for: studentID),
           let colorIndex = student.colorIndex {
            return Theme.institutionTint(colorIndex)
        }
        if let institutionID = session.institutionID,
           let institution = store.institution(for: institutionID) {
            return Theme.institutionTint(institution.colorIndex)
        }
        let trimmedName = session.studentName.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = trimmedName.isEmpty ? session.id.uuidString : trimmedName
        return Theme.institutionTint(Theme.stableColorIndex(for: key))
    }

    // MARK: - Save

    private func saveWallpaper() {
        let renderer = ImageRenderer(content: wallpaperCanvas)
        renderer.scale = 3
        guard let image = renderer.uiImage else {
            alertText = "生成图片失败，请重试。"
            return
        }

        saving = true
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            DispatchQueue.main.async {
                switch status {
                case .authorized, .limited:
                    PHPhotoLibrary.shared().performChanges {
                        PHAssetChangeRequest.creationRequestForAsset(from: image)
                    } completionHandler: { success, _ in
                        DispatchQueue.main.async {
                            saving = false
                            if success {
                                saved = true
                            } else {
                                alertText = "保存失败，请检查相册权限后重试。"
                            }
                        }
                    }
                case .denied, .restricted:
                    saving = false
                    alertText = "没有相册权限。请在系统设置 → 隐私 → 照片里允许「课时账本」添加照片。"
                default:
                    saving = false
                    alertText = "没有获得相册权限，请在系统设置里允许后再试。"
                }
            }
        }
    }
}
