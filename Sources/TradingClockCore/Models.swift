import Foundation

// MARK: - Sessions

public enum SessionType: String, Sendable, Codable, CaseIterable {
    case pre, open, lunch, after, night, auction
}

public struct TradingSession: Sendable, Equatable {
    public let label: String
    public let start: String
    public let end: String
    public let type: SessionType

    public init(label: String, start: String, end: String, type: SessionType) {
        self.label = label
        self.start = start
        self.end = end
        self.type = type
    }
}

// MARK: - Holidays

public enum EquinoxSeason: String, Sendable {
    case vernal, autumnal
}

public enum HolidayRule: Sendable, Equatable {
    case fixed(month: Int, day: Int, noObserve: Bool, exchangeOnly: Bool)
    case nthWeekday(month: Int, week: Int, weekday: Int)
    case lastWeekday(month: Int, weekday: Int)
    case weekdayBefore(month: Int, day: Int, weekday: Int)
    case goodFriday
    case easterMonday
    case easterOffset(days: Int)
    case equinox(season: EquinoxSeason)
}

public struct HalfDayRule: Sendable, Equatable {
    public let month: Int
    public let day: Int
    public let close: String

    public init(month: Int, day: Int, close: String) {
        self.month = month
        self.day = day
        self.close = close
    }
}

public enum ObservationScheme: String, Sendable {
    case none
    case us
    case nextDay = "next-day"
    case jp
}

public struct HolidayCalendar: Sendable, Equatable {
    public let observed: ObservationScheme
    public let rules: [HolidayRule]
    public let fixedDays: [String]
    public let halfDays: [String: String]
    public let halfDayRules: [HalfDayRule]

    public init(
        observed: ObservationScheme = .none,
        rules: [HolidayRule] = [],
        fixedDays: [String] = [],
        halfDays: [String: String] = [:],
        halfDayRules: [HalfDayRule] = []
    ) {
        self.observed = observed
        self.rules = rules
        self.fixedDays = fixedDays
        self.halfDays = halfDays
        self.halfDayRules = halfDayRules
    }
}

// MARK: - Exchange

public struct Exchange: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let city: String
    public let country: String
    public let flag: String
    public let timezone: String
    public let localShortName: String
    public let calendarCoveredThrough: String?
    public let calendarUnknownDays: [String]
    public let names: [String: String]
    public let sessions: [TradingSession]
    public let holidays: HolidayCalendar
    public let lateOpen: [String: String]
    public let weekendSessions2027: Bool
    public let weekendClosed2027: [String]
    public let specialSessions2027: [String]
    public let tradedDays: [String]
    public let carryNightAcrossClosedDays: Bool

    public init(
        id: String,
        name: String,
        city: String,
        country: String,
        flag: String,
        timezone: String,
        localShortName: String,
        calendarCoveredThrough: String? = nil,
        calendarUnknownDays: [String] = [],
        names: [String: String] = [:],
        sessions: [TradingSession],
        holidays: HolidayCalendar = HolidayCalendar(),
        lateOpen: [String: String] = [:],
        weekendSessions2027: Bool = false,
        weekendClosed2027: [String] = [],
        specialSessions2027: [String] = [],
        tradedDays: [String] = [],
        carryNightAcrossClosedDays: Bool = false
    ) {
        self.id = id
        self.name = name
        self.city = city
        self.country = country
        self.flag = flag
        self.timezone = timezone
        self.localShortName = localShortName
        self.calendarCoveredThrough = calendarCoveredThrough
        self.calendarUnknownDays = calendarUnknownDays
        self.names = names
        self.sessions = sessions
        self.holidays = holidays
        self.lateOpen = lateOpen
        self.weekendSessions2027 = weekendSessions2027
        self.weekendClosed2027 = weekendClosed2027
        self.specialSessions2027 = specialSessions2027
        self.tradedDays = tradedDays
        self.carryNightAcrossClosedDays = carryNightAcrossClosedDays
    }
}

/// The shipped 20-exchange register, in its default display order.
public let exchanges: [Exchange] = exchangeData

public extension Exchange {
    var isCalendarRuleBased: Bool { calendarCoveredThrough == nil }
}

// MARK: - Status value types

public struct LocalParts: Equatable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int
    public let hour: Int
    public let minute: Int
    public let second: Int
}

public struct LocalTime: Equatable, Sendable {
    public let hours: Int
    public let minutes: Int
    public let weekday: Int
}

public enum Phase: String, Sendable, CaseIterable, Codable {
    case open, auction, pre, after, lunch, night, closed, unknown
}

public struct MarketStatus: Equatable, Sendable {
    public let phase: Phase
    public let reason: String?
    public let sessionLabel: String?
}

public enum MarketEventType: String, Sendable, CaseIterable, Codable {
    case open, close, lunchEnd, afterEnd, nightEnd
}

public struct NextChange: Equatable, Sendable {
    public let minutesLeft: Int?
    public let nextPhase: Phase
    public let eventType: MarketEventType?
    public let at: Date?

    public init(minutesLeft: Int?, nextPhase: Phase, eventType: MarketEventType?, at: Date?) {
        self.minutesLeft = minutesLeft
        self.nextPhase = nextPhase
        self.eventType = eventType
        self.at = at
    }
}

public struct NextOpen: Equatable, Sendable {
    public let minutesLeft: Int?
    public let at: Date?

    public init(minutesLeft: Int?, at: Date?) {
        self.minutesLeft = minutesLeft
        self.at = at
    }
}
