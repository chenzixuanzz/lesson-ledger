import Foundation
import Combine

final class AppStore: ObservableObject {
    @Published private(set) var data: AppData
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        let resolvedURL = fileURL ?? Self.defaultFileURL()
        self.fileURL = resolvedURL
        if let loaded = Self.load(from: resolvedURL) {
            self.data = loaded
        } else {
            let sample = SampleData.make()
            self.data = sample
            if !FileManager.default.fileExists(atPath: resolvedURL.path) {
                Self.write(sample, to: resolvedURL)
            }
        }
    }

    private static func defaultFileURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return docs.appendingPathComponent("lesson-ledger-data.json")
    }

    private static func load(from url: URL) -> AppData? {
        guard let raw = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppData.self, from: raw)
    }

    private static func write(_ data: AppData, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let raw = try? encoder.encode(data) else { return }
        try? raw.write(to: url, options: .atomic)
    }

    private func commit(_ newData: AppData) {
        data = newData
        Self.write(newData, to: fileURL)
    }

    // MARK: - Lookups

    func institution(for id: UUID) -> Institution? {
        data.institutions.first { $0.id == id }
    }

    func price(for session: CourseSession) -> Decimal {
        if let customPrice = session.customPrice {
            return customPrice
        }
        return institution(for: session.institutionID)?.pricePerLesson ?? .zero
    }

    func colorIndex(for institutionID: UUID) -> Int {
        institution(for: institutionID)?.colorIndex ?? 0
    }

    func sessionCount(for institutionID: UUID) -> Int {
        data.sessions.filter { $0.institutionID == institutionID }.count
    }

    func batchCount(for batchID: UUID) -> Int {
        data.sessions.filter { $0.batchID == batchID }.count
    }

    func sessions(onDateKey dateKey: String) -> [CourseSession] {
        data.sessions
            .filter { $0.date == dateKey }
            .sorted { $0.startMinutes < $1.startMinutes }
    }

    func sessions(inWeekStarting weekStart: Date) -> [CourseSession] {
        let startKey = ScheduleEngine.dateKey(from: weekStart)
        let endKey = ScheduleEngine.dateKey(from: ScheduleEngine.addDays(weekStart, 6))
        return data.sessions
            .filter { $0.date >= startKey && $0.date <= endKey }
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

    func saveInstitution(_ institution: Institution) {
        var next = data
        if let index = next.institutions.firstIndex(where: { $0.id == institution.id }) {
            next.institutions[index] = institution
        } else {
            next.institutions.append(institution)
        }
        commit(next)
    }

    func deleteInstitution(_ id: UUID) {
        var next = data
        next.institutions.removeAll { $0.id == id }
        next.sessions.removeAll { $0.institutionID == id }
        commit(next)
    }

    func saveSession(_ session: CourseSession) {
        var next = data
        if let index = next.sessions.firstIndex(where: { $0.id == session.id }) {
            next.sessions[index] = session
        } else {
            next.sessions.append(session)
        }
        commit(next)
    }

    func addSessions(_ sessions: [CourseSession]) {
        guard !sessions.isEmpty else { return }
        var next = data
        next.sessions.append(contentsOf: sessions)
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

    func updateSemester(name: String, startDate: Date, totalWeeks: Int) {
        var next = data
        next.semesterName = name
        next.semesterStart = ScheduleEngine.dateKey(from: ScheduleEngine.startOfWeek(for: startDate))
        next.totalWeeks = max(1, totalWeeks)
        commit(next)
    }

    func resetToSample() {
        commit(SampleData.make())
    }

    func clearAll() {
        var next = data
        next.institutions = []
        next.sessions = []
        next.isSampleData = false
        commit(next)
    }
}