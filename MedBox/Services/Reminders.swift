import Foundation
import UserNotifications

/// Local reminders: 30 days before a medicine expires, and on the expiry day, at 9:00.
enum Reminders {
    static func requestPermissionIfNeeded() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    @MainActor
    static func reschedule(_ meds: [Medicine]) {
        struct Item: Sendable { let id: String; let date: Date; let title: String; let body: String }
        let cal = Calendar.current
        let now = Date.now
        var items: [Item] = []
        for m in meds {
            guard let e = m.expiry else { continue }
            let day = cal.startOfDay(for: e)
            if let before = cal.date(byAdding: .day, value: -30, to: day) {
                items.append(Item(id: "\(m.id)-30", date: before, title: "\(m.name) expires in a month",
                                  body: "Check the box: it is good until \(m.expiryText)."))
            }
            items.append(Item(id: "\(m.id)-0", date: day, title: "\(m.name) expires today",
                              body: "Take it to a pharmacy for disposal and buy a new one if you still need it."))
        }
        // iOS keeps at most 64 pending reminders: keep the soonest.
        let upcoming = items
            .compactMap { i -> (Item, Date)? in
                guard let fire = cal.date(bySettingHour: 9, minute: 0, second: 0, of: i.date), fire > now else { return nil }
                return (i, fire)
            }
            .sorted { $0.1 < $1.1 }
            .prefix(60)

        let list = Array(upcoming)
        Task {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            let ours = pending.map(\.identifier).filter { $0.hasSuffix("-30") || $0.hasSuffix("-0") }
            center.removePendingNotificationRequests(withIdentifiers: ours)
            for (item, fire) in list {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            }
        }
    }
}
