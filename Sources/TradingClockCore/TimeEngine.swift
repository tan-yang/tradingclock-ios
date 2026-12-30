import Foundation

/// Exchange time engine — a line-for-line port of the Chrome extension's
/// `utils/time.js`. All arithmetic runs on absolute instants (epoch ms).
/// Wall-clock times are resolved through a candidate-offset set, so DST gaps
/// and repeated hours are unambiguous.
public enum MarketTime {

    // MARK: - Caches

    private final class Caches {
        private let lock = NSLock()
        private var timeZones: [String: TimeZone] = [:]
        private var resolved: [String: [Int: Set<String>]] = [:]

        func timeZone(_ id: String) -> TimeZone {
            lock.lock()
            defer { lock.unlock() }
            if let tz = timeZones[id] { return tz }
            let tz = TimeZone(identifier: id) ?? TimeZone(identifier: "UTC")!
            timeZones[id] = tz
            return tz
        }

        func resolvedHolidays(exchangeID: String, year: Int) -> Set<String>? {
            lock.lock()
            defer { lock.unlock() }
            return resolved[exchangeID]?[year]
        }

        func storeResolvedHolidays(_ set: Set<String>, exchangeID: String, year: Int) {
            lock.lock()
            defer { lock.unlock() }
            resolved[exchangeID, default: [:]][year] = set
        }
    }

    private static let caches = Caches()

    // MARK: - Civil date arithmetic

    private static func pad2(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }

    /// Days since 1970-01-01 for a proleptic Gregorian date. Normalises month
    /// overflow (month 13 → January of the next year), matching `Date.UTC`.
    static func dayNumberOf(_ y0: Int, _ m0: Int, _ d: Int) -> Int {
        var y = y0
        var m = m0
        let zeroBased = m - 1
        let carry = floorDiv(zeroBased, 12)
        y += carry
        m = zeroBased - carry * 12 + 1

        let yy = y - (m <= 2 ? 1 : 0)
        let era = (yy >= 0 ? yy : yy - 399) / 400
        let yoe = yy - era * 400
        let mp = m + (m > 2 ? -3 : 9)
        let doy = (153 * mp + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// Inverse of `dayNumberOf`.
    static func dayFields(_ dayNum: Int) -> (y: Int, mo: Int, d: Int) {
        let z = dayNum + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp + (mp < 10 ? 3 : -9)
        return (y + (m <= 2 ? 1 : 0), m, d)
    }

    private static func floorDiv(_ a: Int, _ b: Int) -> Int {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    private static func floorDiv64(_ a: Int64, _ b: Int64) -> Int64 {
        let q = a / b
        let r = a % b
        return (r != 0 && ((r < 0) != (b < 0))) ? q - 1 : q
    }

    /// 0 = Sunday … 6 = Saturday (1970-01-01 was a Thursday).
    static func weekdayOf(_ dayNum: Int) -> Int {
        let w = (dayNum + 4) % 7
        return w >= 0 ? w : w + 7
    }

    static func dsOfDayNum(_ dayNum: Int) -> String {
        let f = dayFields(dayNum)
        return "\(f.y)-\(pad2(f.mo))-\(pad2(f.d))"
    }

    static func dayNumOfDs(_ ds: String) -> Int {
        let parts = ds.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else {
            return 0
        }
        return dayNumberOf(y, m, d)
    }

    // MARK: - Timezone primitives

    private static func instantMs(_ date: Date) -> Double {
        date.timeIntervalSince1970 * 1000.0
    }

    private static func date(ms: Double) -> Date {
        Date(timeIntervalSince1970: ms / 1000.0)
    }

    private static func localParts(_ ms: Double, _ tz: TimeZone) -> LocalParts {
        let epochSec = Int64(Foundation.floor(ms / 1000.0))
        let offset = Int64(tz.secondsFromGMT(for: Date(timeIntervalSince1970: Double(epochSec))))
        let local = epochSec + offset
        let day = Int(floorDiv64(local, 86400))
        let secOfDay = Int(local - Int64(day) * 86400)
        let f = dayFields(day)
        return LocalParts(
            year: f.y,
            month: f.mo,
            day: f.d,
            hour: secOfDay / 3600,
            minute: (secOfDay % 3600) / 60,
            second: secOfDay % 60
        )
    }

    /// Numeric calendar fields of an instant in a timezone.
    public static func localParts(_ date: Date, timezone: String) -> LocalParts {
        localParts(instantMs(date), caches.timeZone(timezone))
    }

    /// Absolute instant of a wall-clock time in `tz`, resolved by candidate set.
    /// - one match → that instant;
    /// - two matches (fall-back repeat) → the earlier instant;
    /// - no match (spring-forward gap) → the post-gap instant.
    public static func zonedToInstant(_ year: Int, _ month: Int, _ day: Int, _ wallMin: Int, _ tz: String) -> Date {
        date(ms: zonedToInstantMs(year, month, day, wallMin, caches.timeZone(tz)))
    }

    private static func zonedToInstantMs(_ year: Int, _ month: Int, _ day: Int, _ wallMin: Int, _ tz: TimeZone) -> Double {
        let base = Double(dayNumberOf(year, month, day)) * 86400000.0 + Double(wallMin) * 60000.0
        var offsets = Set<Int64>()
        for delta in [0.0, -6.0 * 3600000.0, 6.0 * 3600000.0] {
            offsets.insert(Int64(tz.secondsFromGMT(for: Date(timeIntervalSince1970: (base + delta) / 1000.0))))
        }

        var matches: [Double] = []
        var after: [(t: Double, wall: Int)] = []
        for offsetSec in offsets {
            let t = base - Double(offsetSec) * 1000.0
            let p = localParts(t, tz)
            if p.year == year && p.month == month && p.day == day && p.hour * 60 + p.minute == wallMin {
                matches.append(t)
            } else if p.year == year && p.month == month && p.day == day {
                after.append((t, p.hour * 60 + p.minute))
            }
        }
        if matches.count == 1 { return matches[0] }
        if matches.count >= 2 { return matches.min()! }
        let postGap = after.filter { $0.wall > wallMin }
        if let best = postGap.min(by: { $0.wall < $1.wall }) { return best.t }
        let fallbackOffset = Int64(tz.secondsFromGMT(for: Date(timeIntervalSince1970: base / 1000.0)))
        return base - Double(fallbackOffset) * 1000.0
    }

    public static func toLocalTime(_ date: Date, timezone: String) -> LocalTime {
        let p = localParts(date, timezone: timezone)
        let weekday = weekdayOf(dayNumberOf(p.year, p.month, p.day))
        return LocalTime(hours: p.hour, minutes: p.minute, weekday: weekday)
    }

    // MARK: - Holiday calendar

    private static let equinoxA: [Double] = [485, 203, 199, 182, 156, 136, 77, 74, 70, 58, 52, 50, 45, 44, 29, 18, 17, 16, 14, 12, 12, 12, 9, 8]
    private static let equinoxB: [Double] = [324.96, 337.23, 342.08, 27.85, 73.14, 171.52, 222.54, 296.72, 243.58, 119.81, 297.17, 21.02, 247.54, 325.15, 60.93, 155.12, 288.79, 198.04, 199.76, 95.39, 287.11, 320.81, 227.73, 15.45]
    private static let equinoxC: [Double] = [1934.136, 32964.467, 20.186, 445267.112, 45036.886, 22518.443, 65928.934, 3034.906, 9037.513, 33718.147, 150.678, 2281.226, 29929.562, 31555.956, 4443.417, 67555.328, 4562.452, 62894.029, 31436.921, 14577.848, 31931.756, 34777.259, 1222.114, 16859.074]

    private static func easterDayNum(_ y: Int) -> Int {
        let a = y % 19, b = y / 100, c = y % 100
        let d = b / 4, e = b % 4, f = (b + 8) / 25
        let g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let mo = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return dayNumberOf(y, mo, day)
    }

    private static func nthWeekdayDayNum(_ y: Int, _ mo: Int, _ n: Int, _ weekday: Int) -> Int {
        let first = dayNumberOf(y, mo, 1)
        let diff = (weekday - weekdayOf(first) + 7) % 7
        return first + diff + (n - 1) * 7
    }

    private static func lastWeekdayDayNum(_ y: Int, _ mo: Int, _ weekday: Int) -> Int {
        let last = dayNumberOf(y, mo + 1, 1) - 1
        let diff = (weekdayOf(last) - weekday + 7) % 7
        return last - diff
    }

    private static func equinoxDayNum(_ y: Int, _ season: EquinoxSeason, _ tz: TimeZone) -> Int {
        let year = (Double(y) - 2000.0) / 1000.0
        let spring = season == .vernal
        let j0 = spring
            ? 2451623.80984 + 365242.37404 * year + 0.05169 * pow(year, 2) - 0.00411 * pow(year, 3) - 0.00057 * pow(year, 4)
            : 2451810.21715 + 365242.01767 * year - 0.11575 * pow(year, 2) + 0.00337 * pow(year, 3) + 0.00078 * pow(year, 4)
        let t = (j0 - 2451545.0) / 36525.0
        let w = (35999.373 * t - 2.47) * Double.pi / 180.0
        let dL = 1.0 + 0.0334 * cos(w) + 0.0007 * cos(2.0 * w)
        var s = 0.0
        for i in 0..<24 {
            s += equinoxA[i] * cos((equinoxB[i] + equinoxC[i] * t) * Double.pi / 180.0)
        }
        let jde = j0 + 0.00001 * s / dL
        let instant = ((jde - 69.184 / 86400.0 - 2440587.5) * 86400000.0).rounded()
        let p = localParts(instant, tz)
        return dayNumberOf(p.year, p.month, p.day)
    }

    private static func ruleDates(_ rule: HolidayRule, _ y: Int, _ tz: TimeZone) -> [String] {
        switch rule {
        case let .fixed(month, day, _, _):
            return ["\(y)-\(pad2(month))-\(pad2(day))"]
        case let .nthWeekday(month, week, weekday):
            return [dsOfDayNum(nthWeekdayDayNum(y, month, week, weekday))]
        case let .lastWeekday(month, weekday):
            return [dsOfDayNum(lastWeekdayDayNum(y, month, weekday))]
        case let .weekdayBefore(month, day, weekday):
            let dn = dayNumberOf(y, month, day)
            let raw = (weekdayOf(dn) - weekday + 7) % 7
            let diff = raw == 0 ? 7 : raw
            return [dsOfDayNum(dn - diff)]
        case .goodFriday:
            return [dsOfDayNum(easterDayNum(y) - 2)]
        case .easterMonday:
            return [dsOfDayNum(easterDayNum(y) + 1)]
        case let .easterOffset(days):
            return [dsOfDayNum(easterDayNum(y) + days)]
        case let .equinox(season):
            let dn = equinoxDayNum(y, season, tz)
            return dayFields(dn).y == y ? [dsOfDayNum(dn)] : []
        }
    }

    private static func nextFreeWeekday(_ start: Int, _ taken: Set<String>) -> Int {
        var dn = start
        repeat {
            dn += 1
        } while weekdayOf(dn) == 0 || weekdayOf(dn) == 6 || taken.contains(dsOfDayNum(dn))
        return dn
    }

    /// Resolved holiday dates (exchange-local, including exchange-only closures
    /// and observation) for one exchange year, memoised per (exchange, year).
    private static func resolvedHolidays(_ exchange: Exchange, _ y: Int) -> Set<String> {
        if let cached = caches.resolvedHolidays(exchangeID: exchange.id, year: y) {
            return cached
        }
        let set = resolveYear(exchange, y)
        caches.storeResolvedHolidays(set, exchangeID: exchange.id, year: y)
        return set
    }

    private static func resolveYear(_ exchange: Exchange, _ y: Int) -> Set<String> {
        let h = exchange.holidays
        let tz = caches.timeZone(exchange.timezone)
        let observed = h.observed

        var closures = Set<String>()
        var statutory: [String] = []
        var noShift: [String] = []
        for rule in h.rules {
            if case let .fixed(month, day, noObserve, exchangeOnly) = rule {
                if exchangeOnly {
                    closures.insert("\(y)-\(pad2(month))-\(pad2(day))")
                    continue
                }
                if observed == .us && noObserve {
                    noShift.append("\(y)-\(pad2(month))-\(pad2(day))")
                    continue
                }
            }
            statutory.append(contentsOf: ruleDates(rule, y, tz))
        }
        statutory.sort()

        var final = closures
        if observed == .none {
            for ds in statutory { final.insert(ds) }
            return final
        }
        if observed == .us {
            for ds in noShift { final.insert(ds) }
            for ds in statutory {
                let dn = dayNumOfDs(ds)
                let wd = weekdayOf(dn)
                if wd == 6 {
                    final.insert(dsOfDayNum(dn - 1)) // Saturday → preceding Friday
                } else if wd == 0 {
                    final.insert(dsOfDayNum(dn + 1)) // Sunday → following Monday
                } else {
                    final.insert(ds)
                }
            }
            return final
        }

        // 'next-day' (UK/CA) and 'jp': weekend statutory dates move to the next
        // free weekday — jp shifts Sundays only, next-day also Saturdays.
        // Placed substitutes join `taken` so later moves scan past them.
        var taken = Set(statutory)
        for ds in statutory {
            let dn = dayNumOfDs(ds)
            let wd = weekdayOf(dn)
            let weekend = observed == .jp ? wd == 0 : (wd == 0 || wd == 6)
            if !weekend {
                final.insert(ds)
                continue
            }
            let target = dsOfDayNum(nextFreeWeekday(dn, taken))
            taken.insert(target)
            final.insert(target)
        }

        if observed == .jp {
            // 国民の休日: a single weekday whose neighbours are BOTH statutory
            // holidays (placed substitutes count; a Sunday neighbour alone does
            // not, and exchange closures never do).
            let first = dayNumberOf(y, 1, 1)
            let last = dayNumberOf(y, 12, 31)
            var dn = first
            while dn <= last {
                let wd = weekdayOf(dn)
                if wd != 0 && wd != 6 {
                    let ds = dsOfDayNum(dn)
                    if !final.contains(ds) && taken.contains(dsOfDayNum(dn - 1)) && taken.contains(dsOfDayNum(dn + 1)) {
                        final.insert(ds)
                    }
                }
                dn += 1
            }
        }
        return final
    }

    private static func isHolidayOn(_ exchange: Exchange, _ y: Int, _ mo: Int, _ d: Int) -> Bool {
        let ds = "\(y)-\(pad2(mo))-\(pad2(d))"
        if exchange.tradedDays.contains(ds) { return false }
        if exchange.holidays.fixedDays.contains(ds) { return true }
        return resolvedHolidays(exchange, y).contains(ds)
    }

    public static func isHoliday(_ exchange: Exchange, now: Date = Date()) -> Bool {
        let p = localParts(now, timezone: exchange.timezone)
        return isHolidayOn(exchange, p.year, p.month, p.day)
    }

    private static func coversDayNum(_ exchange: Exchange, _ dayNum: Int) -> Bool {
        let f = dayFields(dayNum)
        let ds = "\(f.y)-\(pad2(f.mo))-\(pad2(f.d))"
        if exchange.calendarUnknownDays.contains(ds) { return false }
        guard let through = exchange.calendarCoveredThrough else { return true }
        return ds <= through
    }

    /// Whether the shipped calendar covers the exchange-local date of `now`.
    public static func calendarCoversDate(_ exchange: Exchange, now: Date = Date()) -> Bool {
        let p = localParts(now, timezone: exchange.timezone)
        return coversDayNum(exchange, dayNumberOf(p.year, p.month, p.day))
    }

    private static func halfDayCloseOn(_ exchange: Exchange, _ y: Int, _ mo: Int, _ d: Int) -> String? {
        let ds = "\(y)-\(pad2(mo))-\(pad2(d))"
        if let specific = exchange.holidays.halfDays[ds] { return specific }
        for rule in exchange.holidays.halfDayRules where rule.month == mo && rule.day == d {
            return rule.close
        }
        return nil
    }

    public static func getHalfDayClose(_ exchange: Exchange, now: Date = Date()) -> String? {
        let p = localParts(now, timezone: exchange.timezone)
        return halfDayCloseOn(exchange, p.year, p.month, p.day)
    }

    public static func isHalfDay(_ exchange: Exchange, now: Date = Date()) -> Bool {
        getHalfDayClose(exchange, now: now) != nil
    }

    // MARK: - Session windows as absolute instants

    private static func toMinutes(_ hhmm: String) -> Int {
        let parts = hhmm.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return 0 }
        return h * 60 + m
    }

    private static func mapTypeToPhase(_ type: SessionType) -> Phase {
        switch type {
        case .pre: return .pre
        case .open: return .open
        case .lunch: return .lunch
        case .after: return .after
        case .night: return .night
        case .auction: return .auction
        }
    }

    private struct SessionWindow {
        let session: TradingSession
        let startInstant: Double
        let endInstant: Double
        let startDayNum: Int
        let endDayNum: Int
        let endWall: Int
    }

    /// Exchange-specific sessions and weekend availability for an exchange-local date.
    private static func sessionsOn(_ exchange: Exchange, _ dayNum: Int) -> [TradingSession] {
        let ds = dsOfDayNum(dayNum)
        let wd = weekdayOf(dayNum)
        let weekend = wd == 0 || wd == 6
        if exchange.weekendSessions2027 && ds.hasPrefix("2027-") {
            let weekendOpen = weekend && !exchange.weekendClosed2027.contains(ds) && ds != "2027-02-20"
            let special = exchange.specialSessions2027.contains(ds)
            if weekendOpen || special {
                return [TradingSession(label: "盘中", start: "09:50", end: "19:00", type: .open)]
            }
        }
        return exchange.sessions
    }

    private static func weekendClosed(_ exchange: Exchange, _ dayNum: Int) -> Bool {
        let wd = weekdayOf(dayNum)
        if wd != 0 && wd != 6 { return false }
        let ds = dsOfDayNum(dayNum)
        return !(exchange.weekendSessions2027 && ds.hasPrefix("2027-") && !exchange.weekendClosed2027.contains(ds))
    }

    private static func lateOpenMinOn(_ exchange: Exchange, _ y: Int, _ mo: Int, _ d: Int) -> Int? {
        let key = "\(y)-\(pad2(mo))-\(pad2(d))"
        guard let hhmm = exchange.lateOpen[key] else { return nil }
        return toMinutes(hhmm)
    }

    /// Effective start minute of `session` on a local day, or nil when the day's
    /// late open drops it.
    private static func effectiveStartMin(_ exchange: Exchange, _ session: TradingSession, _ y: Int, _ mo: Int, _ d: Int) -> Int? {
        let startMin = toMinutes(session.start)
        guard let lateMin = lateOpenMinOn(exchange, y, mo, d), startMin < lateMin else { return startMin }
        if session.type == .pre || session.type == .auction { return nil }
        if session.type != .open { return startMin }
        var firstOpen: TradingSession?
        for s in exchange.sessions where s.type == .open {
            if firstOpen == nil || toMinutes(s.start) < toMinutes(firstOpen!.start) { firstOpen = s }
        }
        if firstOpen != session { return nil } // only the first open moves
        return toMinutes(session.end) > lateMin ? lateMin : nil
    }

    private static func sessionWindowOn(_ exchange: Exchange, _ session: TradingSession, _ dayNum: Int) -> SessionWindow? {
        let tz = caches.timeZone(exchange.timezone)
        let f = dayFields(dayNum)
        guard let startMin = effectiveStartMin(exchange, session, f.y, f.mo, f.d) else { return nil }
        let endMin = toMinutes(session.end)

        var endWall = endMin
        if let closeStr = halfDayCloseOn(exchange, f.y, f.mo, f.d), (session.type == .open || session.type == .lunch) {
            let closeMin = toMinutes(closeStr)
            if startMin >= closeMin { return nil }
            if session.type == .open { endWall = min(endMin, closeMin) }
        }

        let startInstant = zonedToInstantMs(f.y, f.mo, f.d, startMin, tz)
        let endDayNum = endMin <= startMin ? dayNum + 1 : dayNum
        let ef = dayFields(endDayNum)
        let endInstant = zonedToInstantMs(ef.y, ef.mo, ef.d, endWall, tz)
        return SessionWindow(
            session: session,
            startInstant: startInstant,
            endInstant: endInstant,
            startDayNum: dayNum,
            endDayNum: endDayNum,
            endWall: endWall
        )
    }

    private static func currentWindowOn(_ exchange: Exchange, _ dayNum: Int, _ instant: Double) -> SessionWindow? {
        // A cross-midnight session belongs to the day it started; reach back only
        // when that previous local day actually traded (weekday + holiday).
        let pf = dayFields(dayNum - 1)
        let prevTrades = !weekendClosed(exchange, dayNum - 1) && !isHolidayOn(exchange, pf.y, pf.mo, pf.d)

        for s in sessionsOn(exchange, dayNum - 1) {
            if toMinutes(s.end) > toMinutes(s.start) { continue }
            if !prevTrades { continue }
            if let w = sessionWindowOn(exchange, s, dayNum - 1), instant >= w.startInstant && instant < w.endInstant {
                return w
            }
        }
        for s in sessionsOn(exchange, dayNum) {
            if let w = sessionWindowOn(exchange, s, dayNum), instant >= w.startInstant && instant < w.endInstant {
                return w
            }
        }
        return nil
    }

    private static func statusAndWindow(_ exchange: Exchange, _ now: Date) -> (status: MarketStatus, win: SessionWindow?) {
        let instant = instantMs(now)
        let p = localParts(now, timezone: exchange.timezone)
        let num = dayNumberOf(p.year, p.month, p.day)

        if !coversDayNum(exchange, num) {
            return (MarketStatus(phase: .unknown, reason: "calendar", sessionLabel: nil), nil)
        }
        let carried = currentWindowOn(exchange, num, instant)
        if exchange.carryNightAcrossClosedDays, let carried, carried.startDayNum < num {
            return (MarketStatus(phase: mapTypeToPhase(carried.session.type), reason: nil, sessionLabel: carried.session.label), carried)
        }
        if weekendClosed(exchange, num) {
            return (MarketStatus(phase: .closed, reason: "weekend", sessionLabel: nil), nil)
        }
        if isHolidayOn(exchange, p.year, p.month, p.day) {
            return (MarketStatus(phase: .closed, reason: "holiday", sessionLabel: nil), nil)
        }
        let win = currentWindowOn(exchange, num, instant)
        if let win {
            return (MarketStatus(phase: mapTypeToPhase(win.session.type), reason: nil, sessionLabel: win.session.label), win)
        }
        return (MarketStatus(phase: .closed, reason: "after-hours", sessionLabel: nil), nil)
    }

    public static func getCurrentStatus(_ exchange: Exchange, now: Date = Date()) -> MarketStatus {
        statusAndWindow(exchange, now).status
    }

    // MARK: - Boundary enumeration (notifications)

    /// All session start/end instants (epoch ms) for an exchange from the local
    /// day before `now` through `horizonDays` ahead. Used by the notification
    /// planner to probe every phase boundary.
    static func sessionBoundariesMs(_ exchange: Exchange, from now: Date, horizonDays: Int) -> [Double] {
        let p = localParts(now, timezone: exchange.timezone)
        let today = dayNumberOf(p.year, p.month, p.day)
        let end = instantMs(now) + Double(horizonDays + 2) * 86400000.0
        var set = Set<Int64>()
        for day in (today - 1)...(today + horizonDays + 2) {
            for s in sessionsOn(exchange, day) {
                guard let w = sessionWindowOn(exchange, s, day) else { continue }
                if w.startInstant <= end { set.insert(Int64(w.startInstant.rounded())) }
                if w.endInstant <= end { set.insert(Int64(w.endInstant.rounded())) }
            }
        }
        return set.map { Double($0) }.sorted()
    }

    // MARK: - Next-open scan

    private static func firstOpenStartOn(_ exchange: Exchange, _ dayNum: Int) -> Double? {
        let opens = sessionsOn(exchange, dayNum)
            .filter { $0.type == .open }
            .sorted { toMinutes($0.start) < toMinutes($1.start) }
        for s in opens {
            if let w = sessionWindowOn(exchange, s, dayNum) { return w.startInstant }
        }
        return nil
    }

    private static func nextOpenStart(_ exchange: Exchange, _ now: Date) -> (minutesLeft: Int, atMs: Double)? {
        let instant = instantMs(now)
        let p = localParts(now, timezone: exchange.timezone)
        let num = dayNumberOf(p.year, p.month, p.day)
        for i in 0...14 {
            let dayNum = num + i
            if !coversDayNum(exchange, dayNum) { return nil }
            if weekendClosed(exchange, dayNum) { continue }
            let opens = sessionsOn(exchange, dayNum)
                .filter { $0.type == .open }
                .sorted { toMinutes($0.start) < toMinutes($1.start) }
            let f = dayFields(dayNum)
            if isHolidayOn(exchange, f.y, f.mo, f.d) { continue }
            for s in opens {
                guard let w = sessionWindowOn(exchange, s, dayNum) else { continue }
                if w.startInstant <= instant { continue }
                let minutes = Int(((w.startInstant - instant) / 60000.0).rounded())
                return (minutes, w.startInstant)
            }
        }
        return nil
    }

    public static func getNextOpen(_ exchange: Exchange, now: Date = Date()) -> NextOpen {
        guard let next = nextOpenStart(exchange, now) else { return NextOpen(minutesLeft: nil, at: nil) }
        return NextOpen(minutesLeft: next.minutesLeft, at: date(ms: next.atMs))
    }

    private static func pack(_ atMs: Double, _ now: Date, _ nextPhase: Phase, _ eventType: MarketEventType?) -> NextChange {
        let minutes = Int(((atMs - instantMs(now)) / 60000.0).rounded())
        return NextChange(minutesLeft: minutes, nextPhase: nextPhase, eventType: eventType, at: date(ms: atMs))
    }

    /// Countdown to the next phase boundary, computed on absolute instants.
    /// In a session the target is that session's end (pre/auction target the
    /// day's first open start); otherwise the next regular open start, scanned
    /// up to 14 local days ahead.
    public static func getNextChange(_ exchange: Exchange, now: Date = Date()) -> NextChange {
        let instant = instantMs(now)
        let (_, win) = statusAndWindow(exchange, now)

        if let win {
            let type = win.session.type
            if type == .pre || type == .auction {
                if let target = firstOpenStartOn(exchange, win.startDayNum), target > instant {
                    return pack(target, now, .open, .open)
                }
                // no open start left today — fall through to the day scan
            } else {
                var nextPhase: Phase = .closed
                for s in sessionsOn(exchange, win.endDayNum) where toMinutes(s.start) == win.endWall {
                    if sessionWindowOn(exchange, s, win.endDayNum) == nil { continue }
                    nextPhase = mapTypeToPhase(s.type)
                    break
                }
                // Event type comes from the session type; an open session that
                // runs straight into lunch has no notification event.
                let eventType: MarketEventType?
                switch type {
                case .open: eventType = nextPhase == .lunch ? nil : .close
                case .lunch: eventType = .lunchEnd
                case .after: eventType = .afterEnd
                case .night, .pre, .auction: eventType = .nightEnd
                }
                return pack(win.endInstant, now, nextPhase, eventType)
            }
        }

        guard let next = nextOpenStart(exchange, now) else {
            return NextChange(minutesLeft: nil, nextPhase: .unknown, eventType: nil, at: nil)
        }
        return NextChange(
            minutesLeft: next.minutesLeft,
            nextPhase: .open,
            eventType: .open,
            at: date(ms: next.atMs)
        )
    }

    public static func formatDuration(_ mins: Int?) -> String {
        guard let mins else { return "—" }
        if mins < 60 { return "\(mins)m" }
        let h = mins / 60
        let m = mins % 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    /// Progress 0–1 within the current session window (0 if closed).
    public static func getSessionProgress(_ exchange: Exchange, now: Date = Date()) -> Double {
        let (_, win) = statusAndWindow(exchange, now)
        guard let win else { return 0 }
        let total = win.endInstant - win.startInstant
        if total <= 0 { return 0 }
        return min(1, max(0, (instantMs(now) - win.startInstant) / total))
    }
}
