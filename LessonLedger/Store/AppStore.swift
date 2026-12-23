import Foundation
import Combine
import CryptoKit

enum CloudSyncState: Equatable {
    case localOnly
    case syncing
    case synced(Date)
    case conflict
    case error(String)
}

/// 机构卡片里每位学生的排课统计：课次、总时长与总价。
struct StudentLessonStat: Identifiable {
    let student: Student
    let lessonCount: Int
    let totalMinutes: Int
    let totalPrice: Decimal

    var id: UUID { student.id }
}

final class AppStore: ObservableObject {
    @Published private(set) var data: AppData
    @Published private(set) var syncState: CloudSyncState = .localOnly
    @Published private(set) var cloudFolderName: String?

    private let fileURL: URL
    private let defaults: UserDefaults

    private static let cloudFileName = "lesson-ledger-data.json"

    private enum DefaultsKey {
        static let cloudBookmark = "lessonledger.cloudFolderBookmark"
        static let cloudFolderName = "lessonledger.cloudFolderName"
        static let lastSyncedLocalHash = "lessonledger.lastSyncedLocalHash"
        static let lastSyncedRemoteHash = "lessonledger.lastSyncedRemoteHash"
        static let lastSyncDate = "lessonledger.lastSyncDate"
    }

    init(fileURL: URL? = nil, defaults: UserDefaults = .standard) {
        let resolvedURL = fileURL ?? Self.defaultFileURL()
        self.fileURL = resolvedURL
        self.defaults = defaults

        if let loaded = Self.load(from: resolvedURL) {
            self.data = loaded
        } else {
            let sample = SampleData.make()
            self.data = sample
            if !FileManager.default.fileExists(atPath: resolvedURL.path) {
                Self.write(sample, to: resolvedURL)
            }
        }

        let hasBookmark = defaults.data(forKey: DefaultsKey.cloudBookmark) != nil
        self.cloudFolderName = hasBookmark ? defaults.string(forKey: DefaultsKey.cloudFolderName) : nil
        if hasBookmark, let lastDate = defaults.object(forKey: DefaultsKey.lastSyncDate) as? Date {
            self.syncState = .synced(lastDate)
        } else {
            self.syncState = .localOnly
        }
    }

    private static func defaultFileURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent("lesson-ledger-data.json")
    }

    // MARK: - Files

    private static func encode(_ data: AppData) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(data)
    }

    private static func write(_ data: AppData, to url: URL) {
        guard let raw = encode(data) else { return }
        try? raw.write(to: url, options: .atomic)
    }

    private static func load(from url: URL) -> AppData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        guard let decoded = try? JSONDecoder().decode(AppData.self, from: raw) else { return nil }
        let migration = migrated(decoded)
        // 把旧版单课表结构规范化为多课表结构并立即写回，保证本机与云端哈希稳定。
        write(migration.data, to: url)
        return migration.data
    }

    private static func decodeBackup(_ raw: Data) -> (data: AppData, changed: Bool)? {
        guard let decoded = try? JSONDecoder().decode(AppData.self, from: raw) else { return nil }
        return migrated(decoded)
    }

    private static func canonicalData(for data: AppData) -> Data {
        encode(data) ?? Data()
    }

    private static func fingerprint(_ raw: Data) -> String {
        SHA256.hash(data: raw).map { String(format: "%02x", $0) }.joined()
    }

    private func commit(_ newData: AppData, pushToCloud: Bool = true) {
        data = newData
        Self.write(newData, to: fileURL)
        if pushToCloud {
            pushLocalToCloudIfConnected()
        }
        if newData.calendarSyncEnabled {
            CalendarSync.scheduleSync(store: self)
        }
    }

    // MARK: - Legacy migration

    /// 旧版本只有机构统一单价。这里把历史课程按「机构 + 学生姓名」迁移成学生档案：
    /// - 把每节课原来的实际价格（单节自定义价，否则机构价）记到学生单价上；
    /// - 如果同一学生历史上存在多个不同价格，保留与旧金额一致的明细，不改变已排课程的结算结果。
    private static func migrated(_ input: AppData) -> (data: AppData, changed: Bool) {
        var next = input
        var changed = false
        var students = next.students

        let validTimetableIDs = Set(next.timetables.map { $0.id })
        for index in next.sessions.indices {
            if let timetableID = next.sessions[index].timetableID,
               validTimetableIDs.contains(timetableID) {
                continue
            }
            next.sessions[index].timetableID = next.activeTimetableID
            changed = true
        }

        let institutionsByID = Dictionary(uniqueKeysWithValues: next.institutions.map { ($0.id, $0) })

        struct LegacyGroupKey: Hashable {
            let institutionID: UUID
            let nameKey: String
        }

        var groups: [LegacyGroupKey: [Int]] = [:]
        for (index, session) in next.sessions.enumerated() where session.studentID == nil {
            guard let institutionID = session.institutionID else { continue }
            let trimmed = session.studentName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = LegacyGroupKey(institutionID: institutionID, nameKey: trimmed.lowercased())
            groups[key, default: []].append(index)
        }

        var studentIndexByKey: [LegacyGroupKey: Int] = [:]
        for (index, student) in students.enumerated() {
            guard let institutionID = student.institutionID else { continue }
            let trimmed = student.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = LegacyGroupKey(institutionID: institutionID, nameKey: trimmed.lowercased())
            if studentIndexByKey[key] == nil {
                studentIndexByKey[key] = index
            }
        }

        let sortedKeys = groups.keys.sorted { lhs, rhs in
            if lhs.institutionID != rhs.institutionID {
                return lhs.institutionID.uuidString < rhs.institutionID.uuidString
            }
            return lhs.nameKey < rhs.nameKey
        }

        for key in sortedKeys {
            guard let sessionIndices = groups[key], !sessionIndices.isEmpty else { continue }
            let fallbackPrice = institutionsByID[key.institutionID]?.pricePerLesson ?? .zero

            var oldPriceBySessionIndex: [Int: Decimal] = [:]
            var frequency: [String: (price: Decimal, count: Int)] = [:]
            for index in sessionIndices {
                let session = next.sessions[index]
                let effective = session.customPrice ?? fallbackPrice
                oldPriceBySessionIndex[index] = effective
                let priceKey = ScheduleEngine.plainString(effective)
                var entry = frequency[priceKey] ?? (price: effective, count: 0)
                entry.count += 1
                frequency[priceKey] = entry
            }

            let studentIndex: Int
            if let existingIndex = studentIndexByKey[key] {
                studentIndex = existingIndex
            } else {
                let originalName = next.sessions[sessionIndices[0]].studentName
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let chosenPrice = frequency.values.sorted { lhs, rhs in
                    if lhs.count != rhs.count { return lhs.count > rhs.count }
                    return lhs.price > rhs.price
                }.first?.price ?? fallbackPrice
                let student = Student(
                    institutionID: key.institutionID,
                    name: originalName,
                    grade: nil,
                    pricePerLesson: chosenPrice
                )
                students.append(student)
                studentIndex = students.count - 1
                studentIndexByKey[key] = studentIndex
                changed = true
            }

            let student = students[studentIndex]
            let studentPriceKey = ScheduleEngine.plainString(student.pricePerLesson)
            for index in sessionIndices {
                if next.sessions[index].studentID == nil {
                    next.sessions[index].studentID = student.id
                    changed = true
                }
                if let oldPrice = oldPriceBySessionIndex[index] {
                    let oldPriceKey = ScheduleEngine.plainString(oldPrice)
                    if oldPriceKey == studentPriceKey {
                        if next.sessions[index].customPrice != nil {
                            next.sessions[index].customPrice = nil
                            changed = true
                        }
                    } else if next.sessions[index].customPrice == nil {
                        next.sessions[index].customPrice = oldPrice
                        changed = true
                    }
                }
            }
        }

        let validInstitutionIDs = Set(next.institutions.map { $0.id })
        let beforeCount = students.count
        students.removeAll { student in
            guard let institutionID = student.institutionID else { return false }
            return !validInstitutionIDs.contains(institutionID)
        }
        if students.count != beforeCount {
            changed = true
        }

        next.students = students
        if next.pricingVersion < AppData.currentPricingVersion {
            if migratePricingToHourly(&next) {
                changed = true
            }
        }
        return (next, changed)
    }

    /// 计费口径从旧版「元 / 节」迁移为「元 / 小时」：
    /// 按该学生（或机构）历史课程里最常见的课时长，把原节价折算成每小时单价，
    /// 这样历史课程按新口径重新算出的每节金额与原来保持基本一致（不凭空翻倍）。
    private static func migratePricingToHourly(_ data: inout AppData) -> Bool {
        guard data.pricingVersion < 2 else { return false }
        let sessions = data.sessions

        for index in data.students.indices {
            let studentID = data.students[index].id
            let durations = sessions
                .filter { $0.studentID == studentID }
                .map { $0.endMinutes - $0.startMinutes }
            guard let typical = typicalDuration(durations), typical != 60 else { continue }
            let oldPrice = data.students[index].pricePerLesson
            data.students[index].pricePerLesson = ScheduleEngine.roundedMoney(
                oldPrice * Decimal(60) / Decimal(typical)
            )
        }

        for index in data.institutions.indices {
            let institutionID = data.institutions[index].id
            let durations = sessions
                .filter { $0.institutionID == institutionID }
                .map { $0.endMinutes - $0.startMinutes }
            guard let typical = typicalDuration(durations), typical != 60 else { continue }
            let oldPrice = data.institutions[index].pricePerLesson
            data.institutions[index].pricePerLesson = ScheduleEngine.roundedMoney(
                oldPrice * Decimal(60) / Decimal(typical)
            )
        }

        data.pricingVersion = 2
        return true
    }

    private static func typicalDuration(_ durations: [Int]) -> Int? {
        let valid = durations.filter { $0 > 0 }
        guard !valid.isEmpty else { return nil }
        var counts: [Int: Int] = [:]
        for duration in valid {
            counts[duration, default: 0] += 1
        }
        return counts.sorted { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value > rhs.value }
            return lhs.key < rhs.key
        }.first?.key
    }

    // MARK: - Backups

    func exportBackupData() -> Data {
        Self.canonicalData(for: data)
    }

    func validateBackup(_ raw: Data) -> Bool {
        Self.decodeBackup(raw) != nil
    }

    @discardableResult
    func importBackup(from raw: Data) -> Bool {
        guard let decoded = Self.decodeBackup(raw) else { return false }
        commit(decoded.data)
        return true
    }

    // MARK: - iCloud Drive folder sync (Files picker, no paid developer account required)

    var isCloudConnected: Bool {
        defaults.data(forKey: DefaultsKey.cloudBookmark) != nil
    }

    /// 选择文件夹前先检查里面是否已有课表备份，由界面决定是载入云端还是用本机覆盖。
    func cloudFolderHasBackup(at url: URL) -> Bool {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }
        let remoteURL = url.appendingPathComponent(Self.cloudFileName)
        return FileManager.default.fileExists(atPath: remoteURL.path)
    }

    @discardableResult
    func connectCloudFolder(at url: URL, preferCloud: Bool) -> Bool {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        let localRaw = Self.canonicalData(for: data)
        let localHash = Self.fingerprint(localRaw)
        let remoteURL = url.appendingPathComponent(Self.cloudFileName)
        let folderName = url.lastPathComponent.isEmpty ? "iCloud Drive" : url.lastPathComponent

        do {
            let bookmark = try url.bookmarkData(
                options: .minimalBookmark,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )

            if let remoteRaw = try Self.readCoordinated(remoteURL) {
                guard let remote = Self.decodeBackup(remoteRaw) else {
                    if preferCloud {
                        syncState = .error("这个文件夹里的课表文件无法识别，未覆盖本机数据。")
                        return false
                    }
                    try Self.writeCoordinated(localRaw, to: remoteURL)
                    storeCloudBookmark(bookmark, folderName: folderName, hash: localHash)
                    return true
                }
                let remoteCanonical = Self.canonicalData(for: remote.data)
                let remoteHash = Self.fingerprint(remoteCanonical)
                if preferCloud {
                    if remoteHash != localHash {
                        data = remote.data
                        Self.write(remote.data, to: fileURL)
                    }
                    storeCloudBookmark(bookmark, folderName: folderName, hash: remoteHash)
                } else {
                    try Self.writeCoordinated(localRaw, to: remoteURL)
                    storeCloudBookmark(bookmark, folderName: folderName, hash: localHash)
                }
            } else {
                try Self.writeCoordinated(localRaw, to: remoteURL)
                storeCloudBookmark(bookmark, folderName: folderName, hash: localHash)
            }
            return true
        } catch {
            syncState = .error("连接同步文件夹失败：\(error.localizedDescription)")
            return false
        }
    }

    func disconnectCloudFolder() {
        defaults.removeObject(forKey: DefaultsKey.cloudBookmark)
        defaults.removeObject(forKey: DefaultsKey.cloudFolderName)
        defaults.removeObject(forKey: DefaultsKey.lastSyncedLocalHash)
        defaults.removeObject(forKey: DefaultsKey.lastSyncedRemoteHash)
        defaults.removeObject(forKey: DefaultsKey.lastSyncDate)
        cloudFolderName = nil
        syncState = .localOnly
    }

    /// 打开 App、进入备份页或点击「立即同步」时调用。
    func syncNow() {
        guard isCloudConnected else {
            syncState = .localOnly
            return
        }
        guard let folderURL = resolveCloudFolderURL() else {
            syncState = .error("找不到原来的同步文件夹，请重新选择。")
            return
        }

        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }

        syncState = .syncing
        let localRaw = Self.canonicalData(for: data)
        let localHash = Self.fingerprint(localRaw)
        let remoteURL = folderURL.appendingPathComponent(Self.cloudFileName)

        do {
            guard let remoteRaw = try Self.readCoordinated(remoteURL) else {
                try Self.writeCoordinated(localRaw, to: remoteURL)
                markSynced(hash: localHash)
                return
            }
            guard let remote = Self.decodeBackup(remoteRaw) else {
                syncState = .error("云端课表文件无法识别，未覆盖本机数据。")
                return
            }
            let remoteCanonical = Self.canonicalData(for: remote.data)
            let remoteHash = Self.fingerprint(remoteCanonical)

            if remoteHash == localHash {
                markSynced(hash: localHash)
                return
            }

            let lastLocalHash = defaults.string(forKey: DefaultsKey.lastSyncedLocalHash)
            let lastRemoteHash = defaults.string(forKey: DefaultsKey.lastSyncedRemoteHash)
            let localChanged = lastLocalHash == nil || localHash != lastLocalHash
            let remoteChanged = lastRemoteHash == nil || remoteHash != lastRemoteHash

            if remoteChanged && !localChanged {
                data = remote.data
                Self.write(remote.data, to: fileURL)
                markSynced(hash: remoteHash)
            } else if localChanged && !remoteChanged {
                try Self.writeCoordinated(localRaw, to: remoteURL)
                markSynced(hash: localHash)
            } else {
                syncState = .conflict
            }
        } catch {
            syncState = .error("同步失败：\(error.localizedDescription)")
        }
    }

    @discardableResult
    func resolveConflictPreferCloud() -> Bool {
        guard let folderURL = resolveCloudFolderURL() else {
            syncState = .error("找不到同步文件夹，请重新选择。")
            return false
        }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }

        let remoteURL = folderURL.appendingPathComponent(Self.cloudFileName)
        do {
            guard let remoteRaw = try Self.readCoordinated(remoteURL),
                  let remote = Self.decodeBackup(remoteRaw) else {
                syncState = .error("云端课表文件无法读取，未覆盖本机数据。")
                return false
            }
            let remoteHash = Self.fingerprint(Self.canonicalData(for: remote.data))
            data = remote.data
            Self.write(remote.data, to: fileURL)
            markSynced(hash: remoteHash)
            return true
        } catch {
            syncState = .error("读取云端数据失败：\(error.localizedDescription)")
            return false
        }
    }

    @discardableResult
    func forcePushLocalToCloud() -> Bool {
        guard isCloudConnected else {
            syncState = .localOnly
            return false
        }
        guard let folderURL = resolveCloudFolderURL() else {
            syncState = .error("找不到同步文件夹，请重新选择。")
            return false
        }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }

        let localRaw = Self.canonicalData(for: data)
        let localHash = Self.fingerprint(localRaw)
        let remoteURL = folderURL.appendingPathComponent(Self.cloudFileName)
        do {
            try Self.writeCoordinated(localRaw, to: remoteURL)
            markSynced(hash: localHash)
            return true
        } catch {
            syncState = .error("写入云端失败：\(error.localizedDescription)")
            return false
        }
    }

    private func pushLocalToCloudIfConnected() {
        guard isCloudConnected else { return }
        guard let folderURL = resolveCloudFolderURL() else {
            syncState = .error("找不到原来的同步文件夹，请到「备份」页重新选择。")
            return
        }
        let didStart = folderURL.startAccessingSecurityScopedResource()
        defer { if didStart { folderURL.stopAccessingSecurityScopedResource() } }

        let localRaw = Self.canonicalData(for: data)
        let localHash = Self.fingerprint(localRaw)
        let remoteURL = folderURL.appendingPathComponent(Self.cloudFileName)

        do {
            if let remoteRaw = try Self.readCoordinated(remoteURL) {
                guard let remote = Self.decodeBackup(remoteRaw) else {
                    syncState = .error("云端课表文件无法识别，未自动覆盖；可到「备份」页手动选择用本机覆盖云端。")
                    return
                }
                let remoteHash = Self.fingerprint(Self.canonicalData(for: remote.data))
                let lastRemoteHash = defaults.string(forKey: DefaultsKey.lastSyncedRemoteHash)
                if remoteHash != localHash, lastRemoteHash != remoteHash {
                    syncState = .conflict
                    return
                }
            }
            try Self.writeCoordinated(localRaw, to: remoteURL)
            markSynced(hash: localHash)
        } catch {
            syncState = .error("写入同步文件夹失败：\(error.localizedDescription)")
        }
    }

    private func resolveCloudFolderURL() -> URL? {
        guard let bookmark = defaults.data(forKey: DefaultsKey.cloudBookmark) else { return nil }
        var isStale = false
        do {
            let url = try URL(
                resolvingBookmarkData: bookmark,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            if isStale,
               let refreshed = try? url.bookmarkData(
                   options: .minimalBookmark,
                   includingResourceValuesForKeys: nil,
                   relativeTo: nil
               ) {
                defaults.set(refreshed, forKey: DefaultsKey.cloudBookmark)
            }
            return url
        } catch {
            return nil
        }
    }

    private func storeCloudBookmark(_ bookmark: Data, folderName: String, hash: String) {
        let now = Date()
        defaults.set(bookmark, forKey: DefaultsKey.cloudBookmark)
        defaults.set(folderName, forKey: DefaultsKey.cloudFolderName)
        defaults.set(hash, forKey: DefaultsKey.lastSyncedLocalHash)
        defaults.set(hash, forKey: DefaultsKey.lastSyncedRemoteHash)
        defaults.set(now, forKey: DefaultsKey.lastSyncDate)
        cloudFolderName = folderName
        syncState = .synced(now)
    }

    private func markSynced(hash: String) {
        let now = Date()
        defaults.set(hash, forKey: DefaultsKey.lastSyncedLocalHash)
        defaults.set(hash, forKey: DefaultsKey.lastSyncedRemoteHash)
        defaults.set(now, forKey: DefaultsKey.lastSyncDate)
        syncState = .synced(now)
    }

    private static func readCoordinated(_ url: URL) throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var result: Data?
        var readError: Error?
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinationError) { targetURL in
            do {
                result = try Data(contentsOf: targetURL)
            } catch {
                readError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let readError { throw readError }
        return result
    }

    private static func writeCoordinated(_ data: Data, to url: URL) throws {
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinationError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: url, options: [], error: &coordinationError) { targetURL in
            do {
                try data.write(to: targetURL, options: .atomic)
            } catch {
                writeError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
    }

    // MARK: - Lookups

    func institution(for id: UUID) -> Institution? {
        data.institutions.first { $0.id == id }
    }

    func student(for id: UUID?) -> Student? {
        guard let id else { return nil }
        return data.students.first { $0.id == id }
    }

    func students(for institutionID: UUID) -> [Student] {
        data.students
            .filter { $0.institutionID == institutionID }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    /// 按归属取学生：传 nil 表示不挂靠机构的独立学生（家长直接结算）。
    func students(forAffiliation institutionID: UUID?) -> [Student] {
        guard let institutionID else { return independentStudents }
        return students(for: institutionID)
    }

    var independentStudents: [Student] {
        data.students
            .filter { $0.institutionID == nil }
            .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    var allStudents: [Student] {
        data.students.sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    func sessionCount(forStudent studentID: UUID) -> Int {
        data.sessions.filter { $0.studentID == studentID }.count
    }

    func studentCount(for institutionID: UUID) -> Int {
        data.students.filter { $0.institutionID == institutionID }.count
    }

    /// 这节课适用的每小时单价：优先学生自己的单价，其次机构兜底价。
    func hourlyRate(for session: CourseSession) -> Decimal {
        if let student = student(for: session.studentID) {
            return student.pricePerLesson
        }
        if let institutionID = session.institutionID,
           let institution = institution(for: institutionID) {
            return institution.pricePerLesson
        }
        return .zero
    }

    /// 这一节课最终显示 / 结算的金额：单节改价优先，否则按每小时单价 × 本节实际时长计算。
    func price(for session: CourseSession) -> Decimal {
        if let customPrice = session.customPrice {
            return customPrice
        }
        return ScheduleEngine.sessionPrice(
            hourlyRate: hourlyRate(for: session),
            startMinutes: session.startMinutes,
            endMinutes: session.endMinutes
        )
    }

    func colorIndex(for institutionID: UUID) -> Int {
        institution(for: institutionID)?.colorIndex ?? 0
    }

    func sessionCount(for institutionID: UUID) -> Int {
        data.sessions.filter { $0.institutionID == institutionID }.count
    }

    /// 机构下每位学生的课次、总时长与总价，用于机构卡片上的学生明细。
    /// 总价按该学生自己的每小时单价逐节折算（单节改价以改价为准），与结算页口径一致。
    func lessonStats(for institutionID: UUID) -> [StudentLessonStat] {
        let roster = students(for: institutionID)
        return roster.map { student in
            let mine = data.sessions.filter { session in
                guard session.institutionID == institutionID else { return false }
                if let studentID = session.studentID {
                    return studentID == student.id
                }
                // 旧数据没有 studentID 时按姓名归到同名学生名下。
                return session.studentName == student.name
            }
            let totalMinutes = mine.reduce(0) { $0 + max(0, $1.endMinutes - $1.startMinutes) }
            let totalPrice = mine.reduce(Decimal.zero) { total, session in
                if let customPrice = session.customPrice {
                    return total + customPrice
                }
                return total + ScheduleEngine.sessionPrice(
                    hourlyRate: student.pricePerLesson,
                    startMinutes: session.startMinutes,
                    endMinutes: session.endMinutes
                )
            }
            return StudentLessonStat(
                student: student,
                lessonCount: mine.count,
                totalMinutes: totalMinutes,
                totalPrice: totalPrice
            )
        }
    }

    func batchCount(for batchID: UUID) -> Int {
        data.sessions.filter { $0.batchID == batchID }.count
    }

    func sessions(onDateKey dateKey: String) -> [CourseSession] {
        let timetableID = data.activeTimetableID
        return data.sessions
            .filter { $0.date == dateKey && ($0.timetableID ?? timetableID) == timetableID }
            .sorted { $0.startMinutes < $1.startMinutes }
    }

    func sessions(inWeekStarting weekStart: Date, timetableID: UUID? = nil) -> [CourseSession] {
        let targetTimetableID = timetableID ?? data.activeTimetableID
        let startKey = ScheduleEngine.dateKey(from: weekStart)
        let endKey = ScheduleEngine.dateKey(from: ScheduleEngine.addDays(weekStart, 6))
        return data.sessions
            .filter {
                ($0.timetableID ?? targetTimetableID) == targetTimetableID
                    && $0.date >= startKey
                    && $0.date <= endKey
            }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date < rhs.date }
                return lhs.startMinutes < rhs.startMinutes
            }
    }

    func conflictingSession(
        date: String,
        periodID: UUID,
        excluding sessionID: UUID? = nil
    ) -> CourseSession? {
        data.sessions.first {
            $0.id != sessionID && $0.date == date && $0.periodID == periodID
        }
    }

    // MARK: - Mutations

    func saveInstitution(
        _ institution: Institution,
        students: [Student] = [],
        deletedStudentIDs: [UUID] = []
    ) {
        var next = data
        if let index = next.institutions.firstIndex(where: { $0.id == institution.id }) {
            next.institutions[index] = institution
        } else {
            next.institutions.append(institution)
        }

        let deletedSet = Set(deletedStudentIDs)
        if !deletedSet.isEmpty {
            let deletedStudents = Dictionary(
                uniqueKeysWithValues: next.students
                    .filter { deletedSet.contains($0.id) }
                    .map { ($0.id, $0) }
            )
            for index in next.sessions.indices {
                guard let sid = next.sessions[index].studentID,
                      let student = deletedStudents[sid] else { continue }
                if next.sessions[index].customPrice == nil {
                    next.sessions[index].customPrice = ScheduleEngine.sessionPrice(
                        hourlyRate: student.pricePerLesson,
                        startMinutes: next.sessions[index].startMinutes,
                        endMinutes: next.sessions[index].endMinutes
                    )
                }
                next.sessions[index].studentID = nil
            }
            next.students.removeAll { deletedSet.contains($0.id) }
        }

        for student in students where student.institutionID == institution.id {
            if let index = next.students.firstIndex(where: { $0.id == student.id }) {
                next.students[index] = student
            } else {
                next.students.append(student)
            }
            for sessionIndex in next.sessions.indices where next.sessions[sessionIndex].studentID == student.id {
                next.sessions[sessionIndex].studentName = student.name
            }
        }
        commit(next)
    }

    func saveStudent(_ student: Student) {
        var next = data
        let normalized = normalizedStudent(student)
        if let index = next.students.firstIndex(where: { $0.id == normalized.id }) {
            next.students[index] = normalized
        } else {
            next.students.append(normalized)
        }
        for sessionIndex in next.sessions.indices where next.sessions[sessionIndex].studentID == normalized.id {
            next.sessions[sessionIndex].studentName = normalized.name
            next.sessions[sessionIndex].institutionID = normalized.institutionID
        }
        commit(next)
    }

    func saveStudentAndSession(_ student: Student, session: CourseSession) {
        var next = data
        let normalized = normalizedStudent(student)
        if let index = next.students.firstIndex(where: { $0.id == normalized.id }) {
            next.students[index] = normalized
        } else {
            next.students.append(normalized)
        }
        for sessionIndex in next.sessions.indices where next.sessions[sessionIndex].studentID == normalized.id {
            next.sessions[sessionIndex].studentName = normalized.name
            next.sessions[sessionIndex].institutionID = normalized.institutionID
        }
        let prepared = normalizedSession(session, using: next)
        if let index = next.sessions.firstIndex(where: { $0.id == prepared.id }) {
            next.sessions[index] = prepared
        } else {
            next.sessions.append(prepared)
        }
        commit(next)
    }

    func saveStudentAndAddSessions(_ student: Student, sessions: [CourseSession]) {
        guard !sessions.isEmpty else { return }
        var next = data
        let normalized = normalizedStudent(student)
        if let index = next.students.firstIndex(where: { $0.id == normalized.id }) {
            next.students[index] = normalized
        } else {
            next.students.append(normalized)
        }
        for sessionIndex in next.sessions.indices where next.sessions[sessionIndex].studentID == normalized.id {
            next.sessions[sessionIndex].studentName = normalized.name
            next.sessions[sessionIndex].institutionID = normalized.institutionID
        }
        let prepared = sessions.map { normalizedSession($0, using: next) }
        next.sessions.append(contentsOf: prepared)
        commit(next)
    }

    func deleteStudent(_ id: UUID) {
        var next = data
        let student = next.students.first(where: { $0.id == id })
        for index in next.sessions.indices where next.sessions[index].studentID == id {
            if next.sessions[index].customPrice == nil, let student {
                next.sessions[index].customPrice = ScheduleEngine.sessionPrice(
                    hourlyRate: student.pricePerLesson,
                    startMinutes: next.sessions[index].startMinutes,
                    endMinutes: next.sessions[index].endMinutes
                )
            }
            next.sessions[index].studentID = nil
        }
        next.students.removeAll { $0.id == id }
        commit(next)
    }

    private func normalizedStudent(_ student: Student) -> Student {
        var result = student
        if result.institutionID == nil {
            result.privatePayday = result.privatePayday ?? .first
        } else {
            result.privatePayday = nil
        }
        return result
    }

    func deleteInstitution(_ id: UUID) {
        var next = data
        next.institutions.removeAll { $0.id == id }
        next.students.removeAll { $0.institutionID == id }
        next.sessions.removeAll { $0.institutionID == id }
        commit(next)
    }

    func saveSession(_ session: CourseSession) {
        var next = data
        let normalized = normalizedSession(session, using: next)
        if let index = next.sessions.firstIndex(where: { $0.id == normalized.id }) {
            next.sessions[index] = normalized
        } else {
            next.sessions.append(normalized)
        }
        commit(next)
    }

    func addSessions(_ sessions: [CourseSession]) {
        guard !sessions.isEmpty else { return }
        var next = data
        let prepared = sessions.map { normalizedSession($0, using: next) }
        next.sessions.append(contentsOf: prepared)
        commit(next)
    }

    func saveSessions(_ sessions: [CourseSession]) {
        guard !sessions.isEmpty else { return }
        var next = data
        for session in sessions {
            let normalized = normalizedSession(session, using: next)
            if let index = next.sessions.firstIndex(where: { $0.id == normalized.id }) {
                next.sessions[index] = normalized
            } else {
                next.sessions.append(normalized)
            }
        }
        commit(next)
    }

    func deleteSession(_ id: UUID) {
        var next = data
        next.sessions.removeAll { $0.id == id }
        commit(next)
    }

    func deleteBatch(_ batchID: UUID) {
        var next = data
        next.sessions.removeAll { $0.batchID == batchID }
        commit(next)
    }

    /// 用户续签（Sideloadly 重新安装）完成后点一下，签名倒计时从此刻重新计算 7 天。
    func markSignedNow() {
        var next = data
        next.lastSignedAt = Date()
        commit(next)
    }

    /// 打开 / 关闭“课程自动同步到系统日历”。
    func setCalendarSyncEnabled(_ enabled: Bool) {
        guard data.calendarSyncEnabled != enabled else { return }
        var next = data
        next.calendarSyncEnabled = enabled
        commit(next)
        if enabled {
            CalendarSync.scheduleSync(store: self)
        }
    }

    /// 「更多」页手动点“立即同步”时调用，返回同步的课程节数。
    func calendarSyncNow() async throws -> Int {
        try await CalendarSync.syncNow(store: self)
    }

    // MARK: - Timetables

    private func normalizedSession(_ session: CourseSession, using source: AppData) -> CourseSession {
        var result = session
        if let id = result.timetableID, source.timetables.contains(where: { $0.id == id }) {
            return result
        }
        result.timetableID = source.activeTimetableID
        return result
    }

    func updateTimetable(_ timetable: Timetable) {
        let trimmedName = timetable.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        var next = data
        guard let index = next.timetables.firstIndex(where: { $0.id == timetable.id }) else { return }
        var normalized = Self.normalizedTimetable(timetable)
        normalized.name = trimmedName
        next.timetables[index] = normalized
        commit(next)
    }

    @discardableResult
    func addTimetable(name: String, startDate: Date, endDate: Date) -> Timetable {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let range = ScheduleEngine.timetableRange(start: startDate, end: endDate)
        let timetable = Timetable(
            name: trimmedName.isEmpty ? "新假期课表" : trimmedName,
            startDate: ScheduleEngine.dateKey(from: range.startMonday),
            endDate: ScheduleEngine.dateKey(from: range.endSunday)
        )
        var next = data
        next.timetables.append(timetable)
        next.activeTimetableID = timetable.id
        commit(next)
        return timetable
    }

    private static func normalizedTimetable(_ timetable: Timetable) -> Timetable {
        let startBase = ScheduleEngine.date(fromKey: timetable.startDate) ?? Date()
        let endBase = ScheduleEngine.date(fromKey: timetable.endDate) ?? ScheduleEngine.addDays(startBase, 6)
        let range = ScheduleEngine.timetableRange(start: startBase, end: endBase)
        return Timetable(
            id: timetable.id,
            name: timetable.name,
            startDate: ScheduleEngine.dateKey(from: range.startMonday),
            endDate: ScheduleEngine.dateKey(from: range.endSunday)
        )
    }

    func setScheduleShowsPrice(_ showsPrice: Bool) {
        guard data.scheduleShowsPrice != showsPrice else { return }
        var next = data
        next.scheduleShowsPrice = showsPrice
        commit(next)
    }

    func setActiveTimetable(_ id: UUID) {
        guard data.timetables.contains(where: { $0.id == id }), data.activeTimetableID != id else { return }
        var next = data
        next.activeTimetableID = id
        commit(next)
    }

    @discardableResult
    func deleteTimetable(_ id: UUID) -> Bool {
        guard data.timetables.count > 1, data.timetables.contains(where: { $0.id == id }) else {
            return false
        }
        var next = data
        let oldActiveID = next.activeTimetableID
        next.sessions.removeAll { ($0.timetableID ?? oldActiveID) == id }
        next.timetables.removeAll { $0.id == id }
        if next.activeTimetableID == id, let fallback = next.timetables.first {
            next.activeTimetableID = fallback.id
        }
        commit(next)
        return true
    }

    func resetToSample() {
        commit(SampleData.make())
    }

    func clearAll() {
        let todayKey = ScheduleEngine.dateKey(from: ScheduleEngine.startOfWeek(for: Date()))
        let freshTimetable = Timetable.withWeeks(
            name: "我的课表",
            startDate: todayKey,
            weeks: 20
        )
        var next = data
        next.timetables = [freshTimetable]
        next.activeTimetableID = freshTimetable.id
        next.institutions = []
        next.students = []
        next.sessions = []
        next.isSampleData = false
        commit(next)
    }
}