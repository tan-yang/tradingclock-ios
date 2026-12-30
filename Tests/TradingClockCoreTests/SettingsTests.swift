import XCTest
@testable import TradingClockCore

final class SettingsTests: XCTestCase {

    func testNewInstallsAreSilentAndOnlyRemindOnOpen() {
        let d = AppSettings.default
        XCTAssertFalse(d.notifyEnabled)
        XCTAssertEqual(d.notifyEvents, ["open"])
        XCTAssertTrue(d.hidden.isEmpty)
        XCTAssertNil(d.lang)
        XCTAssertNil(d.order)
        XCTAssertNil(d.theme)
        XCTAssertEqual(d.notifyMinutes, 5)
        XCTAssertTrue(d.shouldShowNotifyOnboarding)
    }

    func testOnboardingShowsOnlyBeforeUserHasDecided() {
        let storage = InMemoryStorage()
        let store = SettingsStore(storage: storage)
        XCTAssertTrue(store.settings.shouldShowNotifyOnboarding)

        // Toggling the switch on (or off) records a decision.
        store.update { $0.notifyEnabled = true; $0.notifyConfigured = true }
        XCTAssertEqual(store.settings.notifyEnabled, true)
        XCTAssertFalse(store.settings.shouldShowNotifyOnboarding)

        let reloaded = SettingsStore(storage: storage)
        XCTAssertFalse(reloaded.settings.shouldShowNotifyOnboarding)
        XCTAssertEqual(reloaded.settings.notifyEvents, ["open"])
    }

    func testSanitizeClampsMinutesAndFiltersUnknownEvents() {
        let storage = InMemoryStorage()
        let store = SettingsStore(storage: storage)
        store.update {
            $0.notifyMinutes = 999
            $0.notifyEvents = ["open", "bogus", "open", "close"]
        }
        XCTAssertEqual(store.settings.notifyMinutes, 60)
        XCTAssertEqual(store.settings.notifyEvents, ["open", "close"])

        store.update { $0.notifyMinutes = -4 }
        XCTAssertEqual(store.settings.notifyMinutes, 1)
    }

    func testPersistenceRoundTrip() {
        let storage = InMemoryStorage()
        let store = SettingsStore(storage: storage)
        store.update {
            $0.order = ["NYSE", "SSE"]
            $0.hidden = ["NASDAQ"]
            $0.theme = "mocha"
            $0.lang = "ja"
            $0.notifyEnabled = true
            $0.notifyMinutes = 15
            $0.notifyEvents = ["open", "close"]
        }
        let reloaded = SettingsStore(storage: storage)
        XCTAssertEqual(reloaded.settings.order, ["NYSE", "SSE"])
        XCTAssertEqual(reloaded.settings.hidden, ["NASDAQ"])
        XCTAssertEqual(reloaded.settings.theme, "mocha")
        XCTAssertEqual(reloaded.settings.lang, "ja")
        XCTAssertTrue(reloaded.settings.notifyEnabled)
        XCTAssertTrue(reloaded.settings.notifyConfigured)
        XCTAssertEqual(reloaded.settings.notifyMinutes, 15)
        XCTAssertEqual(reloaded.settings.notifyEvents, ["open", "close"])
    }

    func testCorruptStorageFallsBackToDefaults() {
        let storage = InMemoryStorage()
        storage.set(Data("not json".utf8), forKey: SettingsStore.storageKey)
        let store = SettingsStore(storage: storage)
        XCTAssertEqual(store.settings, .default)
    }

    func testPartialJSONDecodesMissingFieldsFromDefaults() throws {
        let json = #"{"hidden":["SSE"],"notifyMinutes":12}"#
        let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.hidden, ["SSE"])
        XCTAssertEqual(decoded.notifyMinutes, 12)
        XCTAssertEqual(decoded.notifyEvents, ["open"])
        XCTAssertFalse(decoded.notifyEnabled)
        XCTAssertFalse(decoded.notifyConfigured)
        XCTAssertNil(decoded.order)
    }

    func testOrderRepairsMissingExchangesAndFiltersHidden() {
        let allIDs = exchanges.map(\.id)
        var s = AppSettings.default
        XCTAssertEqual(s.repairedOrder(allIDs: allIDs), allIDs)

        s.order = ["NYSE", "SSE"]
        let repaired = s.repairedOrder(allIDs: allIDs)
        XCTAssertEqual(Array(repaired.prefix(2)), ["NYSE", "SSE"])
        XCTAssertEqual(repaired.count, allIDs.count)
        XCTAssertEqual(Set(repaired), Set(allIDs))

        s.hidden = ["NASDAQ"]
        let visible = s.visibleExchanges().map(\.id)
        XCTAssertEqual(Array(visible.prefix(2)), ["NYSE", "SSE"])
        XCTAssertFalse(visible.contains("NASDAQ"))
        XCTAssertEqual(visible.count, allIDs.count - 1)
    }

    func testHidingThenShowingRestoresPositionUntilReordered() {
        let allIDs = exchanges.map(\.id)
        var s = AppSettings.default
        s.setVisible(false, id: "NYSE", allIDs: allIDs)
        XCTAssertFalse(s.visibleExchanges().contains { $0.id == "NYSE" })
        s.setVisible(true, id: "NYSE", allIDs: allIDs)
        XCTAssertEqual(s.visibleExchanges().first?.id, "NYSE")
        XCTAssertEqual(s.visibleExchanges().count, allIDs.count)

        // After a drag the order only contains visible markets; showing a
        // previously hidden market appends it to the end (extension parity).
        s.setVisible(false, id: "NASDAQ", allIDs: allIDs)
        s.moveVisible(id: "SSE", onto: "NYSE")
        s.setVisible(true, id: "NASDAQ", allIDs: allIDs)
        XCTAssertEqual(s.visibleExchanges().last?.id, "NASDAQ")
        XCTAssertEqual(s.visibleExchanges().count, allIDs.count)
    }

    func testMoveVisibleReordersAndKeepsHiddenAtEnd() {
        let allIDs = exchanges.map(\.id)
        var s = AppSettings.default
        s.setVisible(false, id: "NASDAQ", allIDs: allIDs)
        s.moveVisible(id: "SSE", onto: "NYSE")
        let visible = s.visibleExchanges().map(\.id)
        XCTAssertEqual(Array(visible.prefix(2)), ["SSE", "NYSE"])
        XCTAssertEqual(s.order?.last, "NASDAQ")
        XCTAssertEqual(viewportCount(s), allIDs.count)
    }

    private func viewportCount(_ s: AppSettings) -> Int {
        s.repairedOrder(allIDs: exchanges.map(\.id)).count
    }
}
