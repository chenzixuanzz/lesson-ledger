import Foundation
import EventKit
import SwiftUI

/// 把课程同步到 iPhone 系统日历：
/// 桌面小组件（WidgetKit）在免费开发者签名下无法打包扩展，
/// 这里改用系统自带能力——把每节课写进一本专用系统日历，
/// 用户在桌面添加系统「日历」小组件后，每天自动显示当天的课，
/// 课程有变动时 App 会自动重写日历，无需用户每天操作。
enum CalendarSync {
    static let calendarTitle = "课时账本"
    static let syncWindowDays = 120

    private static var pendingWorkItem: DispatchWorkItem?
    private static var lastSyncDate: Date?
    static var lastSyncSummary: String = ""

    // MARK: - Public

    /// 数据变化后自动调用：轻微防抖，避免批量操作时反复重写日历。
    static func scheduleSync(store: AppStore) {
        pendingWorkItem?.cancel()
        let item = DispatchWorkItem {
            Task {
                try? await syncNow(store: store)
            }
        }
        pendingWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: item)
    }

    /// 立即同步全部未来课程到系统日历。返回写入的事件数。
    @discardableResult
    static func syncNow(store: AppStore) async throws -> Int {
        // 防抖：1 分钟内刚同步过就先跳过，界面手动点“立即同步”时强制执行。
        let eventStore = EKEventStore()
        var accessGranted = false
        if #available(iOS 17.0, *) {
            accessGranted = try await eventStore.requestFullAccessToEvents()
        } else {
            accessGranted = try await withCheckedThrowingContinuation { continuation in
                eventStore.requestAccess(to: .event) { granted, _ in
                    continuation.resume(returning: granted)
                }
            }
        }
        guard accessGranted else {
            lastSyncSummary = "未获得日历权限"
            throw SyncError.denied
        }

        // 日历读写放到后台线程，避免阻塞界面。
        return try await Task.detached {
            try performWrite(store: store, eventStore: eventStore)
        }.value
    }

    private static func performWrite(store: AppStore, eventStore: EKEventStore) throws -> Int {
        let calendar = try findOrCreateCalendar(store: eventStore)

        // 清掉这本日历里未来的旧事件，重新写入（保证与课表一致）。
        let now = Date()
        let horizon = Calendar.current.date(byAdding: .day, value: syncWindowDays, to: now) ?? now.addingTimeInterval(TimeInterval(syncWindowDays) * 86400)
        let predicate = eventStore.predicateForEvents(withStart: now, end: horizon, calendars: [calendar])
        for old in eventStore.events(matching: predicate) {
            try eventStore.removeEvent(old, span: .futureEvents, commit: false)
        }
        try eventStore.commit()

        // 写入未来 120 天内的课程。
        let startOfToday = Calendar.current.startOfDay(for: now)
        var count = 0
        for session in store.data.sessions {
            guard let date = ScheduleEngine.date(fromKey: session.date),
                  date >= startOfToday,
                  date <= horizon else { continue }

            let startDate = Calendar.current.date(
                byAdding: .minute,
                value: session.startMinutes,
                to: date
            ) ?? date
            let endDate = Calendar.current.date(
                byAdding: .minute,
                value: session.endMinutes,
                to: date
            ) ?? startDate

            let event = EKEvent(eventStore: eventStore)
            event.title = "\(session.studentName)"
            event.startDate = startDate
            event.endDate = endDate
            event.location = locationText(session: session, store: store)
            event.notes = "由「课时账本」自动同步"
            event.calendar = calendar
            try eventStore.save(event, span: .thisEvent, commit: false)
            count += 1
        }
        try eventStore.commit()

        lastSyncDate = now
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        let summary = "\(formatter.string(from: now)) 已同步 \(count) 节课"
        DispatchQueue.main.async {
            lastSyncSummary = summary
        }
        return count
    }

    static var isEnabledSummary: String {
        lastSyncSummary.isEmpty ? "等待同步" : lastSyncSummary
    }

    // MARK: - Calendar management

    private static func findOrCreateCalendar(store: EKEventStore) throws -> EKCalendar {
        if let existing = store.calendars(for: .event).first(where: { $0.title == calendarTitle }) {
            return existing
        }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = calendarTitle
        let source: EKSource? = store.defaultCalendarForNewEvents?.source
            ?? store.sources.first(where: { $0.sourceType == .local })
            ?? store.sources.first(where: { $0.sourceType == .calDAV })
            ?? store.sources.first(where: { $0.sourceType == .iCloud })
            ?? store.sources.first
        guard let source else {
            throw SyncError.noSource
        }
        calendar.source = source
        calendar.cgColor = UIColor(red: 0.09, green: 0.20, blue: 0.18, alpha: 1).cgColor
        try store.saveCalendar(calendar, commit: true)
        return calendar
    }

    private static func locationText(session: CourseSession, store: AppStore) -> String {
        let room = session.roomName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !room.isEmpty { return room }
        if let institutionID = session.institutionID,
           let institution = store.institution(for: institutionID) {
            return institution.name
        }
        return "私教"
    }

    enum SyncError: LocalizedError {
        case denied
        case noSource

        var errorDescription: String? {
            switch self {
            case .denied:
                return "没有日历权限。请在系统设置 → 隐私 → 日历里允许「课时账本」访问。"
            case .noSource:
                return "设备上没有可用的日历账户，请在系统「日历」App 里先添加一个账户。"
            }
        }
    }
}
