import XCTest
@testable import TradingClockCore

final class TimeEngineTests: XCTestCase {

    // MARK: - Helpers

    private func ex(_ id: String) -> Exchange {
        guard let e = exchanges.first(where: { $0.id == id }) else {
            fatalError("unknown exchange \(id)")
        }
        return e
    }

    private func at(_ iso: String) -> Date {
        TestClock.date(iso)
    }

    private func assertPhase(_ id: String, _ iso: String, _ phase: Phase, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(MarketTime.getCurrentStatus(ex(id), now: at(iso)).phase, phase, "\(id) \(iso)", file: file, line: line)
    }

    private func assertHoliday(_ id: String, _ iso: String, file: StaticString = #filePath, line: UInt = #line) {
        let s = MarketTime.getCurrentStatus(ex(id), now: at(iso))
        XCTAssertEqual(s.phase, .closed, "\(id) \(iso)", file: file, line: line)
        XCTAssertEqual(s.reason, "holiday", "\(id) \(iso)", file: file, line: line)
    }

    private func assertTrading(_ id: String, _ iso: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(MarketTime.getCurrentStatus(ex(id), now: at(iso)).phase, .open, "\(id) \(iso)", file: file, line: line)
    }

    // MARK: - Basics

    func testFormatDurationCoversMinutesWholeHoursAndMixed() {
        XCTAssertEqual(MarketTime.formatDuration(0), "0m")
        XCTAssertEqual(MarketTime.formatDuration(45), "45m")
        XCTAssertEqual(MarketTime.formatDuration(59), "59m")
        XCTAssertEqual(MarketTime.formatDuration(60), "1h")
        XCTAssertEqual(MarketTime.formatDuration(120), "2h")
        XCTAssertEqual(MarketTime.formatDuration(61), "1h 1m")
        XCTAssertEqual(MarketTime.formatDuration(90), "1h 30m")
        XCTAssertEqual(MarketTime.formatDuration(nil), "—")
    }

    func testToLocalTimeResolvesLocalWallClockAcrossTimezonesAndDST() {
        let a = MarketTime.toLocalTime(at("2026-12-24T14:00:00+08:00"), timezone: "America/New_York")
        XCTAssertEqual(a, LocalTime(hours: 1, minutes: 0, weekday: 4))
        let b = MarketTime.toLocalTime(at("2026-07-01T09:00:00+08:00"), timezone: "America/New_York")
        XCTAssertEqual(b, LocalTime(hours: 21, minutes: 0, weekday: 2))
        let c = MarketTime.toLocalTime(at("2026-12-24T00:30:00Z"), timezone: "Asia/Tokyo")
        XCTAssertEqual(c, LocalTime(hours: 9, minutes: 30, weekday: 4))
        let d = MarketTime.toLocalTime(at("2026-12-24T14:00:00+08:00"), timezone: "Europe/London")
        XCTAssertEqual(d, LocalTime(hours: 6, minutes: 0, weekday: 4))

        assertPhase("NYSE", "2026-12-24T10:30:00-05:00", .open)
    }

    func testHKEXHalfDayClosesAt1200AndDropsAfternoonSession() {
        assertPhase("HKEX", "2026-12-24T11:00:00+08:00", .open)
        assertPhase("HKEX", "2026-12-24T12:30:00+08:00", .closed)
        assertPhase("HKEX", "2026-12-24T14:00:00+08:00", .closed)
        assertPhase("HKEX", "2026-12-24T21:00:00+08:00", .closed)
        assertPhase("HKEX", "2026-12-23T14:00:00+08:00", .open)
    }

    func testNYSEHalfDayEndIsSharedByStatusCountdownAndProgress() {
        let now = at("2026-11-27T10:00:00-05:00")
        XCTAssertEqual(MarketTime.getNextChange(ex("NYSE"), now: now).minutesLeft, 180)
        XCTAssertEqual(MarketTime.getSessionProgress(ex("NYSE"), now: now), 30.0 / 210.0, accuracy: 1e-9)
        assertPhase("NYSE", "2026-11-27T14:00:00-05:00", .closed)
    }

    func testLongHolidayFirstDayReturnsRealNextOpenNotZero() {
        let r = MarketTime.getNextChange(ex("SSE"), now: at("2026-02-17T10:00:00+08:00"))
        XCTAssertEqual(r.minutesLeft, 10050)
        XCTAssertEqual(r.nextPhase, .open)
        XCTAssertEqual(r.eventType, .open)
    }

    func testDSTTransitionDoesNotSkewCrossDayCountdown() {
        XCTAssertEqual(MarketTime.getNextChange(ex("NYSE"), now: at("2026-03-07T12:00:00-05:00")).minutesLeft, 2670)
    }

    func testCrossMidnightNightSessionBoundariesUseAbsoluteTime() {
        let r = MarketTime.getNextChange(ex("NYSE"), now: at("2026-12-02T03:55:00-05:00"))
        XCTAssertEqual(r.minutesLeft, 5)
        XCTAssertEqual(r.nextPhase, .pre)
        XCTAssertEqual(r.eventType, .nightEnd)
    }

    func testEventTypeComesFromBoundaryNotCurrentPhase() {
        XCTAssertNil(MarketTime.getNextChange(ex("TSE"), now: at("2026-12-01T11:25:00+09:00")).eventType)
        XCTAssertEqual(MarketTime.getNextChange(ex("TSE"), now: at("2026-12-01T11:25:00+09:00")).nextPhase, .lunch)
        XCTAssertEqual(MarketTime.getNextChange(ex("TSE"), now: at("2026-12-01T12:25:00+09:00")).eventType, .lunchEnd)
        XCTAssertEqual(MarketTime.getNextChange(ex("SSE"), now: at("2026-12-01T09:20:00+08:00")).eventType, .open)
        XCTAssertEqual(MarketTime.getNextChange(ex("NYSE"), now: at("2026-12-01T15:55:00-05:00")).eventType, .close)
    }

    func testNightSessionRequiresPreviousLocalDayToBeTradingDay() {
        assertPhase("NYSE", "2026-11-30T02:00:00-05:00", .closed)
        assertPhase("NYSE", "2026-12-01T02:00:00-05:00", .night)
        assertPhase("NYSE", "2026-11-28T02:00:00-05:00", .closed)
    }

    func testFallBackRepeatResolvesToOneAbsoluteInstant() {
        let a = MarketTime.getNextOpen(ex("LSE"), now: at("2026-10-25T01:30:00+01:00"))
        let b = MarketTime.getNextOpen(ex("LSE"), now: at("2026-10-25T01:30:00+00:00"))
        XCTAssertEqual(a.at, b.at)
        XCTAssertEqual(a.at, at("2026-10-26T08:00:00+00:00"))
    }

    func testSpringForwardGapYieldsSaneFutureInstant() {
        let r = MarketTime.getNextOpen(ex("XETRA"), now: at("2026-03-29T02:30:00+01:00"))
        XCTAssertGreaterThan(r.minutesLeft ?? -1, 0)
        XCTAssertGreaterThan(r.at?.timeIntervalSince1970 ?? 0, at("2026-03-29T02:30:00+01:00").timeIntervalSince1970)
        XCTAssertEqual(r.at, at("2026-03-30T09:00:00+02:00"))
    }

    func testNYSEBoundaryTablePinsPhaseEventAndArithmetic() {
        let t1600 = at("2026-12-01T16:00:00-05:00")
        let close = MarketTime.getNextChange(ex("NYSE"), now: t1600)
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("NYSE"), now: t1600).phase, .after)
        XCTAssertEqual(close.nextPhase, .night)
        XCTAssertEqual(close.eventType, .afterEnd)
        XCTAssertEqual(close.at, at("2026-12-01T20:00:00-05:00"))
        XCTAssertEqual(close.at, Date(timeIntervalSince1970: t1600.timeIntervalSince1970 + Double(close.minutesLeft ?? 0) * 60))

        let t2000 = at("2026-12-01T20:00:00-05:00")
        let afterEnd = MarketTime.getNextChange(ex("NYSE"), now: t2000)
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("NYSE"), now: t2000).phase, .night)
        XCTAssertEqual(afterEnd.nextPhase, .pre)
        XCTAssertEqual(afterEnd.eventType, .nightEnd)
        XCTAssertEqual(afterEnd.at, at("2026-12-02T04:00:00-05:00"))
        XCTAssertEqual(afterEnd.at, Date(timeIntervalSince1970: t2000.timeIntervalSince1970 + Double(afterEnd.minutesLeft ?? 0) * 60))

        let t0400 = at("2026-12-02T04:00:00-05:00")
        let nightEnd = MarketTime.getNextChange(ex("NYSE"), now: t0400)
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("NYSE"), now: t0400).phase, .pre)
        XCTAssertEqual(nightEnd.nextPhase, .open)
        XCTAssertEqual(nightEnd.eventType, .open)
        XCTAssertEqual(nightEnd.at, at("2026-12-02T09:30:00-05:00"))
        XCTAssertEqual(nightEnd.at, Date(timeIntervalSince1970: t0400.timeIntervalSince1970 + Double(nightEnd.minutesLeft ?? 0) * 60))
    }

    func testZonedToInstantMapsSpringForwardGapToPostGapInstant() {
        let gap = MarketTime.zonedToInstant(2026, 3, 8, 150, "America/New_York")
        XCTAssertEqual(gap, at("2026-03-08T07:30:00Z"))
        let p = MarketTime.localParts(gap, timezone: "America/New_York")
        XCTAssertEqual([p.month, p.day, p.hour, p.minute], [3, 8, 3, 30])

        let bgap = MarketTime.zonedToInstant(2026, 3, 29, 150, "Europe/Berlin")
        XCTAssertEqual(bgap, at("2026-03-29T01:30:00Z"))
        let bp = MarketTime.localParts(bgap, timezone: "Europe/Berlin")
        XCTAssertEqual([bp.month, bp.day, bp.hour, bp.minute], [3, 29, 3, 30])
    }

    func testZonedToInstantResolvesFallBackRepeatToEarlierOccurrence() {
        let repeatInstant = MarketTime.zonedToInstant(2026, 10, 25, 90, "Europe/London")
        XCTAssertEqual(repeatInstant, at("2026-10-25T00:30:00Z"))
    }

    func testZonedToInstantRoundTripsOrdinaryWallTimes() {
        let ordinary = MarketTime.zonedToInstant(2026, 12, 1, 570, "America/New_York")
        XCTAssertEqual(ordinary, at("2026-12-01T14:30:00Z"))
        let p = MarketTime.localParts(ordinary, timezone: "America/New_York")
        XCTAssertEqual([p.month, p.day, p.hour, p.minute], [12, 1, 9, 30])
    }

    func testDatesBeyondCalendarCoverageAreUnknownNeverOpen() {
        let s = MarketTime.getCurrentStatus(ex("NSE"), now: at("2028-01-04T10:00:00+05:30"))
        XCTAssertEqual(s.phase, .unknown)
        XCTAssertEqual(s.reason, "calendar")
        XCTAssertNil(MarketTime.getNextChange(ex("NSE"), now: at("2027-12-31T22:00:00+05:30")).minutesLeft)
    }

    func testCalendarCoversDateIsInclusiveAndJudgedOnExchangeLocalDate() {
        XCTAssertTrue(MarketTime.calendarCoversDate(ex("NSE"), now: at("2027-12-31T23:00:00+05:30")))
        XCTAssertFalse(MarketTime.calendarCoversDate(ex("NSE"), now: at("2028-01-01T00:00:00+05:30")))
        XCTAssertTrue(MarketTime.calendarCoversDate(ex("NYSE"), now: at("2027-01-01T03:00:00+00:00")))
    }

    func testUncoveredDaysYieldNoOpenNoCountdownAndNoProgress() {
        let now = at("2028-06-15T10:00:00+05:30")
        XCTAssertEqual(MarketTime.getNextOpen(ex("NSE"), now: now), NextOpen(minutesLeft: nil, at: nil))
        XCTAssertEqual(
            MarketTime.getNextChange(ex("NSE"), now: now),
            NextChange(minutesLeft: nil, nextPhase: .unknown, eventType: nil, at: nil)
        )
        XCTAssertEqual(MarketTime.getSessionProgress(ex("NSE"), now: now), 0)
        XCTAssertNil(MarketTime.getNextChange(ex("NSE"), now: at("2027-12-31T22:00:00+05:30")).minutesLeft)
    }

    func testDeclaredCoverageIsNeverBehindShippedData() {
        for e in exchanges {
            guard let covered = e.calendarCoveredThrough else { continue }
            let dates = (e.holidays.fixedDays + Array(e.holidays.halfDays.keys)).sorted()
            if let last = dates.last {
                XCTAssertLessThanOrEqual(last, covered, "\(e.id) ships data past coverage")
            }
        }
    }

    func testUSFixedHolidaysObserveExchangeRuleNewYearDoesNot() {
        assertPhase("NYSE", "2026-07-03T10:00:00-04:00", .closed)
        assertPhase("NYSE", "2027-06-18T10:00:00-04:00", .closed)
        assertPhase("NYSE", "2027-07-05T10:00:00-04:00", .closed)
        assertPhase("NYSE", "2027-12-24T10:00:00-05:00", .closed)
        assertPhase("NYSE", "2027-12-31T10:00:00-05:00", .open)
        let r = MarketTime.getNextChange(ex("NYSE"), now: at("2027-11-26T10:00:00-05:00"))
        XCTAssertEqual(r.minutesLeft, 180)
        XCTAssertEqual(r.eventType, .close)
    }

    func testUKSubstitutesCollideIntoTwoConsecutiveDays() {
        assertPhase("LSE", "2027-03-26T10:00:00+00:00", .closed)
        assertPhase("LSE", "2027-03-29T10:00:00+01:00", .closed)
        assertPhase("LSE", "2027-05-03T10:00:00+01:00", .closed)
        assertPhase("LSE", "2027-05-31T10:00:00+01:00", .closed)
        assertPhase("LSE", "2027-08-30T10:00:00+01:00", .closed)
        assertPhase("LSE", "2027-12-27T10:00:00+00:00", .closed)
        assertPhase("LSE", "2027-12-28T10:00:00+00:00", .closed)
        assertPhase("LSE", "2027-12-29T10:00:00+00:00", .open)
    }

    func testCanadaVictoriaDayPrecedesMay25AndChristmasSubstitutesStack() {
        assertPhase("TSX", "2026-05-18T10:00:00-04:00", .closed)
        assertPhase("TSX", "2026-05-25T10:00:00-04:00", .open)
        assertPhase("TSX", "2027-12-27T10:00:00-05:00", .closed)
        assertPhase("TSX", "2027-12-28T10:00:00-05:00", .closed)
    }

    func testTSXTradesRemembranceDayAndClosesAt1300OnChristmasEve() {
        assertPhase("TSX", "2026-11-11T10:00:00-05:00", .open)
        assertPhase("TSX", "2026-12-24T12:30:00-05:00", .open)
        XCTAssertEqual(MarketTime.getNextChange(ex("TSX"), now: at("2026-12-24T12:30:00-05:00")).minutesLeft, 30)
        assertPhase("TSX", "2026-12-24T13:30:00-05:00", .closed)
        assertPhase("TSX", "2027-12-24T13:30:00-05:00", .closed)
        assertPhase("TSX", "2026-05-18T10:00:00-04:00", .closed)
        assertPhase("TSX", "2026-12-28T10:00:00-05:00", .closed)
        assertPhase("TSX", "2027-12-27T10:00:00-05:00", .closed)
        assertPhase("TSX", "2027-12-28T10:00:00-05:00", .closed)
    }

    func testUSHalfDaysEndAt1300AndObserveIndependenceDay() {
        for id in ["NYSE", "NASDAQ"] {
            assertPhase(id, "2027-11-26T12:30:00-05:00", .open)
            assertPhase(id, "2027-11-26T13:30:00-05:00", .closed)
            assertPhase(id, "2026-07-03T10:00:00-04:00", .closed)
        }
    }

    func testLSEAndTSECloseOnRuleDrivenBankHolidays() {
        assertPhase("LSE", "2026-05-04T10:00:00+01:00", .closed)
        assertPhase("LSE", "2026-05-25T10:00:00+01:00", .closed)
        assertPhase("LSE", "2026-08-31T10:00:00+01:00", .closed)
        assertPhase("LSE", "2026-12-28T10:00:00+00:00", .closed)
        assertPhase("TSE", "2026-01-02T10:00:00+09:00", .closed)
        assertPhase("TSE", "2026-12-31T10:00:00+09:00", .closed)
    }

    func testJapanSubstitutesSundaysNotSaturdaysAndHonoursCitizensHolidays() {
        assertPhase("TSE", "2026-05-06T10:00:00+09:00", .closed)
        assertPhase("TSE", "2026-09-22T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-03-22T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-05-06T10:00:00+09:00", .open)
        assertPhase("TSE", "2028-03-20T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-01-11T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-12-31T10:00:00+09:00", .closed)
    }

    func testJapanCitizensHolidaysNeedTwoStatutoryNeighboursNotSunday() {
        assertPhase("TSE", "2025-05-06T10:00:00+09:00", .closed)
        assertPhase("TSE", "2025-11-24T10:00:00+09:00", .closed)
        assertPhase("TSE", "2025-02-24T10:00:00+09:00", .closed)
        assertPhase("TSE", "2026-09-22T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-03-22T10:00:00+09:00", .closed)
        assertPhase("TSE", "2025-02-10T10:00:00+09:00", .open)
        assertPhase("TSE", "2025-04-28T10:00:00+09:00", .open)
        assertPhase("TSE", "2025-09-22T10:00:00+09:00", .open)
        assertPhase("TSE", "2026-08-10T10:00:00+09:00", .open)
        assertPhase("TSE", "2026-11-02T10:00:00+09:00", .open)
    }

    func testGermanyKeepsItsOwnClosuresWithoutSubstitution() {
        assertPhase("XETRA", "2027-03-26T10:00:00+01:00", .closed)
        assertPhase("XETRA", "2027-03-29T10:00:00+02:00", .closed)
        assertPhase("XETRA", "2027-12-24T10:00:00+01:00", .closed)
        assertPhase("XETRA", "2027-12-31T10:00:00+01:00", .closed)
        assertPhase("XETRA", "2027-10-04T10:00:00+02:00", .open)
    }

    func testEquinoxDatesFollowAstronomicalFormulaInJST() {
        assertPhase("TSE", "2025-03-20T10:00:00+09:00", .closed)
        assertPhase("TSE", "2026-03-20T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-03-21T10:00:00+09:00", .closed)
        assertPhase("TSE", "2025-09-23T10:00:00+09:00", .closed)
        assertPhase("TSE", "2026-09-23T10:00:00+09:00", .closed)
        assertPhase("TSE", "2027-09-23T10:00:00+09:00", .closed)
        assertPhase("TSE", "2028-09-22T10:00:00+09:00", .closed)
    }

    func testCN2026ClosuresFollowStateCouncilSchedule() {
        for id in ["SSE", "SZSE"] {
            assertHoliday(id, "2026-01-02T10:00:00+08:00")
            assertHoliday(id, "2026-02-16T10:00:00+08:00")
            assertHoliday(id, "2026-09-25T10:00:00+08:00")
            assertTrading(id, "2026-02-24T10:00:00+08:00")
            assertTrading(id, "2026-10-08T10:00:00+08:00")
        }
    }

    func testCN2027ClosuresFollowStateCouncilSchedule() {
        for id in ["SSE", "SZSE"] {
            assertHoliday(id, "2027-01-01T10:00:00+08:00")
            assertHoliday(id, "2027-02-08T10:00:00+08:00")
            assertHoliday(id, "2027-10-04T10:00:00+08:00")
        }
        assertTrading("SSE", "2027-02-15T10:00:00+08:00")
        assertTrading("SZSE", "2027-02-15T10:00:00+08:00")
    }

    func testHKEX2026FollowsGazettedGeneralHolidays() {
        assertHoliday("HKEX", "2026-04-07T10:00:00+08:00")
        assertHoliday("HKEX", "2026-06-19T10:00:00+08:00")
        assertTrading("HKEX", "2026-02-20T10:00:00+08:00")
    }

    func testTWSE2026FollowsExchangeHolidaySchedule() {
        assertHoliday("TWSE", "2026-02-12T10:00:00+08:00")
        assertHoliday("TWSE", "2026-09-28T10:00:00+08:00")
        assertHoliday("TWSE", "2026-12-25T10:00:00+08:00")
        assertTrading("TWSE", "2026-02-23T10:00:00+08:00")
    }

    func testASX2026FollowsStatutoryHolidayCalendar() {
        assertTrading("ASX", "2026-01-27T10:00:00+11:00")
        assertTrading("ASX", "2026-04-07T10:00:00+10:00")
        assertTrading("ASX", "2026-10-05T10:00:00+11:00")
        assertHoliday("ASX", "2026-12-28T10:00:00+11:00")
    }

    func testASX2027FollowsPublishedCalendar() {
        assertHoliday("ASX", "2027-03-29T10:00:00+10:00")
        assertHoliday("ASX", "2027-06-14T10:00:00+10:00")
        assertHoliday("ASX", "2027-12-27T10:00:00+11:00")
        assertHoliday("ASX", "2027-12-28T10:00:00+11:00")
        assertTrading("ASX", "2027-04-26T10:00:00+10:00")
    }

    func testASXChristmasEveHalfDayClosesAt1410() {
        let now = at("2026-12-24T13:00:00+11:00")
        XCTAssertEqual(MarketTime.getNextChange(ex("ASX"), now: now).minutesLeft, 70)
        XCTAssertEqual(MarketTime.getSessionProgress(ex("ASX"), now: now), 180.0 / 250.0, accuracy: 1e-9)
        assertPhase("ASX", "2026-12-24T14:10:00+11:00", .closed)
        assertPhase("ASX", "2026-12-23T14:10:00+11:00", .open)
    }

    func testSGX2026FollowsMOMPublicHolidayTable() {
        assertHoliday("SGX", "2026-05-27T10:00:00+08:00")
        assertTrading("SGX", "2026-03-20T10:00:00+08:00")
    }

    func testSGX2027FollowsMOMPublicHolidayTable() {
        assertHoliday("SGX", "2027-05-17T10:00:00+08:00")
        assertTrading("SGX", "2027-05-18T10:00:00+08:00")
    }

    func testNSE2026FollowsOfficialTradingHolidayAPI() {
        assertHoliday("NSE", "2026-01-15T10:00:00+05:30")
        assertTrading("NSE", "2026-04-06T10:00:00+05:30")
    }

    func testHKEX2027HalfDayOnLunarNewYearEveClosesAt1200() {
        assertPhase("HKEX", "2027-02-05T11:00:00+08:00", .open)
        assertPhase("HKEX", "2027-02-05T12:00:00+08:00", .closed)
        assertPhase("HKEX", "2027-02-05T14:00:00+08:00", .closed)
    }

    func testTWSE2027FollowsExchangeHolidaySchedule() {
        assertHoliday("TWSE", "2027-02-04T10:00:00+08:00")
        assertTrading("TWSE", "2027-02-11T10:00:00+08:00")
    }

    func testKRX2026FollowsOfficialExchangeCalendar() {
        assertTrading("KRX", "2026-02-19T10:00:00+09:00")
        assertHoliday("KRX", "2026-07-17T10:00:00+09:00")
    }

    func testKRX2027FollowsOfficialExchangeCalendar() {
        assertHoliday("KRX", "2027-09-15T10:00:00+09:00")
    }

    func testSET2026FollowsOfficialExchangeCalendar() {
        assertHoliday("SET", "2026-01-02T10:00:00+07:00")
        assertTrading("SET", "2026-05-11T10:00:00+07:00")
        assertTrading("SET", "2026-07-06T10:00:00+07:00")
    }

    func testSET2027FollowsOfficialExchangeCalendar() {
        assertHoliday("SET", "2027-05-20T10:00:00+07:00")
    }

    func testWrittenCalendarsAreAscendingUniqueRealDates() {
        let regex = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}$")
        for e in exchanges {
            let dates = e.holidays.fixedDays
            for (i, s) in dates.enumerated() {
                let range = NSRange(s.startIndex..., in: s)
                XCTAssertNotNil(regex.firstMatch(in: s, range: range), "\(e.id) \(s)")
                let parts = s.split(separator: "-").compactMap { Int($0) }
                XCTAssertEqual(parts.count, 3, "\(e.id) \(s)")
                if parts.count == 3 {
                    let dn = MarketTime.dayNumberOf(parts[0], parts[1], parts[2])
                    let f = MarketTime.dayFields(dn)
                    XCTAssertEqual([f.y, f.mo, f.d], parts, "\(e.id) invalid date \(s)")
                }
                if i > 0 {
                    XCTAssertLessThan(dates[i - 1], s, "\(e.id) out of order at \(s)")
                }
            }
        }
    }

    func testNoTableShipsDataPastDeclaredCoverage() {
        for e in exchanges {
            guard let covered = e.calendarCoveredThrough else { continue }
            let dates = (e.holidays.fixedDays + Array(e.holidays.halfDays.keys)).sorted()
            if let last = dates.last {
                XCTAssertLessThanOrEqual(last, covered, "\(e.id) ships data past coverage")
            }
        }
        let covers2027: Set<String> = ["ASX", "HKEX", "TWSE", "SGX", "KRX", "SET", "SSE", "SZSE", "B3", "NSE", "MOEX", "JPX"]
        for e in exchanges {
            guard let covered = e.calendarCoveredThrough else { continue }
            let latest = covers2027.contains(e.id) ? "2027-12-31" : "2026-12-31"
            XCTAssertLessThanOrEqual(covered, latest, "\(e.id) claims \(covered)")
        }
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("NSE"), now: at("2027-10-29T10:00:00+05:30")).phase, .unknown)
    }

    func testMOEXTradesOnStatutoryHolidaysListedInTradedDays() {
        assertTrading("MOEX", "2026-05-01T10:30:00+03:00")
        assertTrading("MOEX", "2026-02-23T10:30:00+03:00")
        assertTrading("MOEX", "2026-06-12T10:30:00+03:00")
        assertTrading("MOEX", "2026-11-04T10:30:00+03:00")
        assertTrading("MOEX", "2026-04-30T10:30:00+03:00")
    }

    func testB3LateOpenKeepsMarketClosedUntil1300() {
        let early = at("2026-02-18T11:00:00-03:00")
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("B3"), now: early).phase, .closed)
        let next = MarketTime.getNextChange(ex("B3"), now: early)
        XCTAssertEqual(next.minutesLeft, 120)
        XCTAssertEqual(next.nextPhase, .open)
        XCTAssertEqual(next.eventType, .open)
        XCTAssertEqual(next.at, at("2026-02-18T13:00:00-03:00"))
        XCTAssertEqual(MarketTime.getNextOpen(ex("B3"), now: early).minutesLeft, 120)
        assertPhase("B3", "2026-02-18T13:00:00-03:00", .open)
        XCTAssertEqual(MarketTime.getSessionProgress(ex("B3"), now: at("2026-02-18T13:30:00-03:00")), 30.0 / 270.0, accuracy: 1e-9)
        assertPhase("B3", "2026-02-19T10:30:00-03:00", .open)
    }

    func testB32027FollowsExchangeHolidayOficio() {
        assertHoliday("B3", "2027-02-08T10:30:00-03:00")
        assertHoliday("B3", "2027-02-09T10:30:00-03:00")
        assertHoliday("B3", "2027-03-26T10:30:00-03:00")
        assertHoliday("B3", "2027-05-27T10:30:00-03:00")
        assertHoliday("B3", "2027-12-24T10:30:00-03:00")
        assertHoliday("B3", "2027-12-31T10:30:00-03:00")
        assertTrading("B3", "2027-01-04T10:30:00-03:00")
    }

    func testB32027LateOpenKeepsMarketClosedUntil1300() {
        let early = at("2027-02-10T11:00:00-03:00")
        XCTAssertEqual(MarketTime.getCurrentStatus(ex("B3"), now: early).phase, .closed)
        let next = MarketTime.getNextChange(ex("B3"), now: early)
        XCTAssertEqual(next.minutesLeft, 120)
        XCTAssertEqual(next.nextPhase, .open)
        XCTAssertEqual(next.eventType, .open)
        XCTAssertEqual(next.at, at("2027-02-10T13:00:00-03:00"))
        assertPhase("B3", "2027-02-10T13:00:00-03:00", .open)
    }

    func testB3YearEndDaysAreFullClosuresNotHalfDays() {
        assertHoliday("B3", "2026-12-24T10:30:00-03:00")
        assertHoliday("B3", "2026-12-31T10:30:00-03:00")
        assertHoliday("B3", "2025-12-31T10:30:00-03:00")
        XCTAssertTrue(ex("B3").holidays.halfDays.isEmpty)
    }

    func testEuronextYearEndDaysAreHalfDaysClosingAt1405() {
        assertPhase("EURONEXT", "2026-12-24T13:00:00+01:00", .open)
        XCTAssertEqual(MarketTime.getNextChange(ex("EURONEXT"), now: at("2026-12-24T13:00:00+01:00")).minutesLeft, 65)
        assertPhase("EURONEXT", "2026-12-24T14:30:00+01:00", .closed)
        assertPhase("EURONEXT", "2026-12-31T13:30:00+01:00", .open)
        assertPhase("EURONEXT", "2027-12-24T13:00:00+01:00", .open)
        XCTAssertEqual(ex("EURONEXT").holidays.halfDayRules, [
            HalfDayRule(month: 12, day: 24, close: "14:05"),
            HalfDayRule(month: 12, day: 31, close: "14:05"),
        ])
    }

    func testEuronextRegressionAscensionWhitMondayAndJulyTrade() {
        assertTrading("EURONEXT", "2026-05-14T10:00:00+02:00")
        assertTrading("EURONEXT", "2026-05-25T10:00:00+02:00")
        assertTrading("EURONEXT", "2026-07-14T10:00:00+02:00")
        assertTrading("EURONEXT", "2026-05-08T10:00:00+02:00")
    }

    func testEuronextRegressionFullDayClosuresStayClosed() {
        assertHoliday("EURONEXT", "2026-04-03T10:00:00+02:00")
        assertHoliday("EURONEXT", "2026-04-06T10:00:00+02:00")
        assertHoliday("EURONEXT", "2026-05-01T10:00:00+02:00")
    }

    func testLateOpenDropsPreAndAuctionSessionsAndLeavesLunchAfterUntouched() {
        let synthetic = Exchange(
            id: "SYN-LATE",
            name: "Synthetic",
            city: "UTC",
            country: "XX",
            flag: "🏳️",
            timezone: "UTC",
            localShortName: "UTC",
            sessions: [
                TradingSession(label: "盘前", start: "08:00", end: "09:00", type: .pre),
                TradingSession(label: "集合竞价", start: "09:00", end: "09:30", type: .auction),
                TradingSession(label: "盘中", start: "09:30", end: "12:00", type: .open),
                TradingSession(label: "午休", start: "12:00", end: "13:00", type: .lunch),
                TradingSession(label: "盘后", start: "13:00", end: "16:00", type: .after),
            ],
            holidays: HolidayCalendar(),
            lateOpen: ["2026-06-10": "11:00"]
        )
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T08:30:00+00:00")).phase, .closed)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T09:10:00+00:00")).phase, .closed)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T10:30:00+00:00")).phase, .closed)
        XCTAssertEqual(MarketTime.getNextChange(synthetic, now: at("2026-06-10T10:30:00+00:00")).minutesLeft, 30)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T11:00:00+00:00")).phase, .open)
        XCTAssertEqual(MarketTime.getNextChange(synthetic, now: at("2026-06-10T11:00:00+00:00")).minutesLeft, 60)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T12:30:00+00:00")).phase, .lunch)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-10T13:30:00+00:00")).phase, .after)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-09T08:30:00+00:00")).phase, .pre)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-09T09:10:00+00:00")).phase, .auction)
        XCTAssertEqual(MarketTime.getCurrentStatus(synthetic, now: at("2026-06-09T09:40:00+00:00")).phase, .open)
    }

    func testSIXClosesForAscensionAndWhitMondayYearEndStaysFullClosure() {
        assertHoliday("SIX", "2026-05-14T10:00:00+02:00")
        assertHoliday("SIX", "2026-05-25T10:00:00+02:00")
        assertHoliday("SIX", "2027-05-06T10:00:00+02:00")
        assertHoliday("SIX", "2027-05-17T10:00:00+02:00")
        assertTrading("SIX", "2026-05-13T10:00:00+02:00")
        assertHoliday("SIX", "2026-12-24T10:00:00+01:00")
    }

    func test2027ExchangeCalendarsIncludeSpecialSessionsAndPendingHours() {
        for date in ["01-26", "03-10", "03-22", "03-26", "04-14", "04-15", "04-19", "05-17", "06-16"] {
            assertPhase("NSE", "2027-\(date)T10:00:00+05:30", .closed)
        }
        assertPhase("NSE", "2027-10-29T10:00:00+05:30", .unknown)
        XCTAssertNil(MarketTime.getNextOpen(ex("NSE"), now: at("2027-10-28T16:00:00+05:30")).at)
        assertPhase("SGX", "2027-02-04T12:30:00+08:00", .lunch)
        for date in ["02-05", "12-24", "12-31"] {
            assertPhase("SGX", "2027-\(date)T11:59:00+08:00", .open)
            assertPhase("SGX", "2027-\(date)T12:00:00+08:00", .closed)
        }
        assertPhase("LSE", "2027-12-31T12:30:00+00:00", .closed)
        assertPhase("XETRA", "2025-10-03T10:00:00+02:00", .open)
        assertPhase("MOEX", "2027-01-07T09:49:00+03:00", .closed)
        assertPhase("MOEX", "2027-01-07T09:50:00+03:00", .open)
        assertPhase("MOEX", "2027-01-07T19:00:00+03:00", .closed)
        assertPhase("MOEX", "2027-01-09T10:00:00+03:00", .open)
        assertPhase("MOEX", "2027-02-06T10:00:00+03:00", .closed)
        assertPhase("MOEX", "2027-02-20T09:55:00+03:00", .closed)
        assertPhase("MOEX", "2027-12-31T10:00:00+03:00", .closed)
        assertPhase("JPX", "2027-05-03T09:00:00+09:00", .open)
        assertPhase("JPX", "2027-09-20T09:00:00+09:00", .closed)
        assertPhase("JPX", "2027-01-16T02:00:00+09:00", .night)
        assertPhase("JPX", "2027-01-16T06:00:00+09:00", .closed)
    }
}

/// Shared ISO-8601 parser for tests (`2026-12-24T14:00:00+08:00`).
enum TestClock {
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func date(_ iso: String, file: StaticString = #filePath, line: UInt = #line) -> Date {
        guard let d = formatter.date(from: iso) else {
            XCTFail("invalid ISO date: \(iso)", file: file, line: line)
            return Date(timeIntervalSince1970: 0)
        }
        return d
    }
}
