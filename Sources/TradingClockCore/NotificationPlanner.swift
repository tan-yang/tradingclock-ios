import Foundation

/// One local notification to be scheduled with UNUserNotificationCenter.
public struct PlannedNotification: Equatable, Sendable {
    public let id: String
    public let exchangeID: String
    public let event: MarketEventType
    public let fireDate: Date
    public let eventDate: Date
    public let minutesBefore: Int
    public let title: String
    public let body: String
}

/// iOS has no 1-minute background tick like `chrome.alarms`, so reminders are
/// pre-scheduled from the deterministic session calendar. Re-planning replaces
/// the whole pending set: dedup is implicit, and every boundary gets exactly
/// one notification per event type.
public enum NotificationPlanner {

    public static let defaultHorizonDays = 8
    /// UNUserNotificationCenter keeps at most 64 pending requests per app.
    public static let maxPending = 60

    /// Upcoming reminders for visible markets, sorted by fire date.
    public static func plan(
        visible: [Exchange],
        settings: AppSettings,
        lang: Lang,
        now: Date = Date(),
        horizonDays: Int = defaultHorizonDays,
        limit: Int = maxPending
    ) -> [PlannedNotification] {
        guard settings.notifyEnabled else { return [] }
        let minutesBefore = min(60, max(1, settings.notifyMinutes))
        let enabled = Set(settings.notifyEvents.compactMap { MarketEventType(rawValue: $0) })
        guard !enabled.isEmpty else { return [] }

        let instantMs = now.timeIntervalSince1970 * 1000.0
        let horizonEndMs = instantMs + Double(horizonDays) * 86400000.0
        var planned: [PlannedNotification] = []
        var seen = Set<String>()

        for ex in visible {
            for boundaryMs in MarketTime.sessionBoundariesMs(ex, from: now, horizonDays: horizonDays) {
                guard boundaryMs > instantMs, boundaryMs <= horizonEndMs else { continue }
                // Probe one second before the boundary: getNextChange tells us
                // which event (if any) that boundary actually emits.
                let probe = Date(timeIntervalSince1970: (boundaryMs - 1000.0) / 1000.0)
                let change = MarketTime.getNextChange(ex, now: probe)
                guard let at = change.at,
                      abs(at.timeIntervalSince1970 * 1000.0 - boundaryMs) < 500.0,
                      let event = change.eventType,
                      enabled.contains(event) else { continue }

                let fireMs = boundaryMs - Double(minutesBefore) * 60000.0
                guard fireMs > instantMs else { continue }

                let dedup = "\(ex.id)-\(event.rawValue)-\(Int64((boundaryMs / 1000.0).rounded()))"
                guard seen.insert(dedup).inserted else { continue }

                let eventDate = Date(timeIntervalSince1970: boundaryMs / 1000.0)
                let local = MarketTime.toLocalTime(eventDate, timezone: ex.timezone)
                let title = "[\(ex.id)] \(I18n.tEvent(lang, event))"
                let body = "\(I18n.exName(ex, lang)) · \(I18n.bodyPrefix(lang, minutes: minutesBefore))\(I18n.timeFmt(local.hours, local.minutes))"

                planned.append(PlannedNotification(
                    id: dedup,
                    exchangeID: ex.id,
                    event: event,
                    fireDate: Date(timeIntervalSince1970: fireMs / 1000.0),
                    eventDate: eventDate,
                    minutesBefore: minutesBefore,
                    title: title,
                    body: body
                ))
            }
        }

        planned.sort { a, b in
            if a.fireDate != b.fireDate { return a.fireDate < b.fireDate }
            return a.id < b.id
        }
        return Array(planned.prefix(max(0, limit)))
    }

    /// Number of visible markets currently trading (open or in auction) —
    /// drives the app icon badge.
    public static func activeCount(_ visible: [Exchange], now: Date = Date()) -> Int {
        visible.reduce(0) { count, ex in
            let phase = MarketTime.getCurrentStatus(ex, now: now).phase
            return count + ((phase == .open || phase == .auction) ? 1 : 0)
        }
    }
}
