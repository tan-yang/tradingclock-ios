import XCTest
@testable import TradingClockCore

final class NotificationPlannerTests: XCTestCase {

    private func ex(_ id: String) -> Exchange {
        guard let e = exchanges.first(where: { $0.id == id }) else { fatalError("unknown exchange \(id)") }
        return e
    }

    private func at(_ iso: String) -> Date { TestClock.date(iso) }

    private func settings(minutes: Int = 5, events: [String] = ["open"], enabled: Bool = true) -> AppSettings {
        var s = AppSettings.default
        s.notifyEnabled = enabled
        s.notifyConfigured = true
        s.notifyMinutes = minutes
        s.notifyEvents = events
        return s
    }

    func testDisabledOrNoEventsPlansNothing() {
        let now = at("2026-12-01T15:40:00-05:00")
        XCTAssertTrue(NotificationPlanner.plan(visible: [ex("NYSE")], settings: settings(enabled: false), lang: .en, now: now).isEmpty)
        XCTAssertTrue(NotificationPlanner.plan(visible: [ex("NYSE")], settings: settings(events: []), lang: .en, now: now).isEmpty)
        XCTAssertTrue(NotificationPlanner.plan(visible: [], settings: settings(events: ["close"]), lang: .en, now: now).isEmpty)
    }

    func testNYSEOpeningSoonNotificationContentInEnglish() {
        let now = at("2026-12-01T09:00:00-05:00")
        let s = settings(minutes: 5, events: ["open"])
        let plan = NotificationPlanner.plan(visible: [ex("NYSE")], settings: s, lang: .en, now: now)
        let first = plan.first
        let eventDate = at("2026-12-01T09:30:00-05:00")
        XCTAssertEqual(first?.eventDate, eventDate)
        XCTAssertEqual(first?.fireDate, at("2026-12-01T09:25:00-05:00"))
        XCTAssertEqual(first?.exchangeID, "NYSE")
        XCTAssertEqual(first?.event, .open)
        XCTAssertEqual(first?.minutesBefore, 5)
        XCTAssertEqual(first?.title, "[NYSE] Opening Soon")
        XCTAssertEqual(first?.body, "New York Stock Exchange · 5min · 09:30")
        XCTAssertEqual(first?.id, "NYSE-open-\(Int(eventDate.timeIntervalSince1970))")
    }

    func testNYSEClosingSoonNotificationFireDateAndBody() {
        let now = at("2026-12-01T15:40:00-05:00")
        let plan = NotificationPlanner.plan(visible: [ex("NYSE")], settings: settings(minutes: 5, events: ["close"]), lang: .en, now: now)
        let first = plan.first
        XCTAssertEqual(first?.event, .close)
        XCTAssertEqual(first?.eventDate, at("2026-12-01T16:00:00-05:00"))
        XCTAssertEqual(first?.fireDate, at("2026-12-01T15:55:00-05:00"))
        XCTAssertEqual(first?.title, "[NYSE] Closing Soon")
        XCTAssertEqual(first?.body, "New York Stock Exchange · 5min · 16:00")
        // Next day's regular close is scheduled too, and nothing fires before `now`.
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > now })
        XCTAssertTrue(plan.contains { $0.eventDate == at("2026-12-02T16:00:00-05:00") })
    }

    func testLunchBoundaryIsNotAnOpenEventButLunchEndIs() {
        // TSE: 09:00–11:30 open, 11:30–12:30 lunch, 12:30–15:30 open.
        let now = at("2026-12-01T10:00:00+09:00")
        let openPlan = NotificationPlanner.plan(visible: [ex("TSE")], settings: settings(minutes: 5, events: ["open"]), lang: .ja, now: now)
        XCTAssertFalse(openPlan.contains { $0.eventDate == at("2026-12-01T11:30:00+09:00") }, "lunch start must not notify as open")
        let nextMorning = openPlan.first { $0.eventDate == at("2026-12-02T09:00:00+09:00") }
        XCTAssertNotNil(nextMorning)
        XCTAssertEqual(nextMorning?.fireDate, at("2026-12-02T08:55:00+09:00"))
        XCTAssertEqual(nextMorning?.title, "[TSE] まもなく開場")
        XCTAssertEqual(nextMorning?.body, "東京証券取引所 · 5分後 · 09:00")

        let lunchNow = at("2026-12-01T11:45:00+09:00")
        let lunchPlan = NotificationPlanner.plan(visible: [ex("TSE")], settings: settings(minutes: 5, events: ["lunchEnd"]), lang: .zh, now: lunchNow)
        XCTAssertEqual(lunchPlan.first?.event, .lunchEnd)
        XCTAssertEqual(lunchPlan.first?.eventDate, at("2026-12-01T12:30:00+09:00"))
        XCTAssertEqual(lunchPlan.first?.fireDate, at("2026-12-01T12:25:00+09:00"))
        XCTAssertEqual(lunchPlan.first?.title, "[TSE] 午休即将结束")
        XCTAssertEqual(lunchPlan.first?.body, "东京证券交易所 · 5分钟后12:30")
    }

    func testSSEAuctionTargetsOpenAndCountsAsActive() {
        let now = at("2026-12-01T09:20:00+08:00")
        let plan = NotificationPlanner.plan(visible: [ex("SSE")], settings: settings(minutes: 15, events: ["open"]), lang: .zh, now: now)
        // 09:30 open exists (auction targets it), but its 09:15 fire time has
        // already passed, so the first planned reminder is the next trading day.
        XCTAssertFalse(plan.contains { $0.eventDate == at("2026-12-01T09:30:00+08:00") })
        XCTAssertEqual(plan.first?.event, .open)
        XCTAssertEqual(plan.first?.eventDate, at("2026-12-02T09:30:00+08:00"))
        XCTAssertEqual(plan.first?.fireDate, at("2026-12-02T09:15:00+08:00"))
        XCTAssertEqual(plan.first?.title, "[SSE] 即将开盘")
        XCTAssertEqual(plan.first?.body, "上海证券交易所 · 15分钟后09:30")
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > now })
        // Auction still counts as an active market.
        XCTAssertEqual(NotificationPlanner.activeCount([ex("SSE")], now: now), 1)
    }

    func testNightEndNotificationCrossesMidnight() {
        let now = at("2026-12-02T03:50:00-05:00")
        let plan = NotificationPlanner.plan(visible: [ex("NYSE")], settings: settings(minutes: 5, events: ["nightEnd"]), lang: .en, now: now)
        XCTAssertEqual(plan.first?.event, .nightEnd)
        XCTAssertEqual(plan.first?.eventDate, at("2026-12-02T04:00:00-05:00"))
        XCTAssertEqual(plan.first?.fireDate, at("2026-12-02T03:55:00-05:00"))
        XCTAssertEqual(plan.first?.title, "[NYSE] Night Session Ending")
        XCTAssertEqual(plan.first?.body, "New York Stock Exchange · 5min · 04:00")
    }

    func testHalfDayCloseUsesEarlyCloseTime() {
        // HKEX 2026-12-24 is a half day: morning session ends at 12:00, no afternoon.
        let now = at("2026-12-24T11:30:00+08:00")
        let plan = NotificationPlanner.plan(visible: [ex("HKEX")], settings: settings(minutes: 10, events: ["close", "lunchEnd"]), lang: .en, now: now)
        XCTAssertEqual(plan.first?.event, .close)
        XCTAssertEqual(plan.first?.eventDate, at("2026-12-24T12:00:00+08:00"))
        XCTAssertEqual(plan.first?.fireDate, at("2026-12-24T11:50:00+08:00"))
        XCTAssertFalse(plan.contains { $0.eventDate == at("2026-12-24T12:00:00+08:00") && $0.event == .lunchEnd })
    }

    func testPlanIsSortedUniqueAndCappedAtSixty() {
        let now = at("2026-12-01T12:00:00Z")
        let s = settings(minutes: 15, events: MarketEventType.allCases.map(\.rawValue))
        let plan = NotificationPlanner.plan(visible: exchanges, settings: s, lang: .en, now: now)
        XCTAssertEqual(plan.count, NotificationPlanner.maxPending)
        XCTAssertEqual(plan.count, 60)
        XCTAssertEqual(Set(plan.map(\.id)).count, plan.count)
        XCTAssertEqual(plan.map(\.fireDate), plan.map(\.fireDate).sorted())
        XCTAssertTrue(plan.allSatisfy { $0.fireDate > now && $0.eventDate > $0.fireDate })
        XCTAssertTrue(plan.allSatisfy { $0.minutesBefore == 15 })
        XCTAssertTrue(plan.allSatisfy { $0.id.hasPrefix("\($0.exchangeID)-\($0.event.rawValue)-") })
        XCTAssertTrue(plan.allSatisfy { $0.title.hasPrefix("[\($0.exchangeID)] ") })

        let small = NotificationPlanner.plan(visible: exchanges, settings: s, lang: .en, now: now, limit: 10)
        XCTAssertEqual(small.count, 10)
        XCTAssertEqual(small.map(\.id), Array(plan.prefix(10)).map(\.id))
    }

    func testPlanOnlyCoversVisibleExchanges() {
        let now = at("2026-12-01T12:00:00Z")
        let s = settings(minutes: 15, events: MarketEventType.allCases.map(\.rawValue))
        let visible = [ex("NYSE"), ex("HKEX")]
        let plan = NotificationPlanner.plan(visible: visible, settings: s, lang: .en, now: now)
        XCTAssertFalse(plan.isEmpty)
        XCTAssertTrue(plan.allSatisfy { ["NYSE", "HKEX"].contains($0.exchangeID) })
    }

    func testActiveCountCountsOpenAndAuctionOnly() {
        let now = at("2026-12-01T15:00:00Z") // 10:00 New York, 15:00 London, 23:00 Tokyo, 23:00 Hong Kong
        XCTAssertEqual(NotificationPlanner.activeCount([ex("NYSE"), ex("NASDAQ"), ex("LSE"), ex("TSE"), ex("HKEX")], now: now), 3)
        let late = at("2026-12-01T22:00:00Z") // 17:00 New York (after-hours), 22:00 London (closed)
        XCTAssertEqual(NotificationPlanner.activeCount([ex("NYSE"), ex("LSE")], now: late), 0)
    }
}
