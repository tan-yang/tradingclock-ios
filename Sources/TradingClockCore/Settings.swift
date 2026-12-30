import Foundation

// MARK: - Storage

public protocol KeyValueStorage: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
}

/// In-memory storage for tests and previews.
public final class InMemoryStorage: KeyValueStorage {
    private var map: [String: Data] = [:]

    public init() {}

    public func data(forKey key: String) -> Data? { map[key] }

    public func set(_ data: Data?, forKey key: String) {
        map[key] = data
    }
}

// MARK: - Settings model

/// User settings, mirroring the extension's `DEFAULTS` registry:
/// reminders start silent and only fire on `open` once enabled.
public struct AppSettings: Equatable, Codable, Sendable {
    public var order: [String]?
    public var hidden: [String]
    public var theme: String?
    public var lang: String?
    public var notifyEnabled: Bool
    /// True once the user has made any notification choice; hides the first-run prompt.
    public var notifyConfigured: Bool
    public var notifyMinutes: Int
    public var notifyEvents: [String]

    public static let `default` = AppSettings(
        order: nil,
        hidden: [],
        theme: nil,
        lang: nil,
        notifyEnabled: false,
        notifyConfigured: false,
        notifyMinutes: 5,
        notifyEvents: [MarketEventType.open.rawValue]
    )

    public init(
        order: [String]? = nil,
        hidden: [String] = [],
        theme: String? = nil,
        lang: String? = nil,
        notifyEnabled: Bool = false,
        notifyConfigured: Bool = false,
        notifyMinutes: Int = 5,
        notifyEvents: [String] = [MarketEventType.open.rawValue]
    ) {
        self.order = order
        self.hidden = hidden
        self.theme = theme
        self.lang = lang
        self.notifyEnabled = notifyEnabled
        self.notifyConfigured = notifyConfigured
        self.notifyMinutes = notifyMinutes
        self.notifyEvents = notifyEvents
    }

    private enum CodingKeys: String, CodingKey {
        case order, hidden, theme, lang, notifyEnabled, notifyConfigured, notifyMinutes, notifyEvents
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings.default
        self.order = try c.decodeIfPresent([String].self, forKey: .order)
        self.hidden = try c.decodeIfPresent([String].self, forKey: .hidden) ?? d.hidden
        self.theme = try c.decodeIfPresent(String.self, forKey: .theme)
        self.lang = try c.decodeIfPresent(String.self, forKey: .lang)
        self.notifyEnabled = try c.decodeIfPresent(Bool.self, forKey: .notifyEnabled) ?? d.notifyEnabled
        self.notifyConfigured = try c.decodeIfPresent(Bool.self, forKey: .notifyConfigured) ?? d.notifyConfigured
        self.notifyMinutes = try c.decodeIfPresent(Int.self, forKey: .notifyMinutes) ?? d.notifyMinutes
        self.notifyEvents = try c.decodeIfPresent([String].self, forKey: .notifyEvents) ?? d.notifyEvents
    }
}

// MARK: - Ordering and visibility helpers

public extension AppSettings {
    var hiddenSet: Set<String> { Set(hidden) }

    /// Stored order with any unknown-to-order exchange ids appended (repair).
    func repairedOrder(allIDs: [String]) -> [String] {
        var result = order ?? []
        let known = Set(result)
        let missing = allIDs.filter { !known.contains($0) }
        result.append(contentsOf: missing)
        return result
    }

    /// Visible exchanges in display order.
    func visibleExchanges(_ all: [Exchange] = exchanges) -> [Exchange] {
        let allIDs = all.map(\.id)
        let hiddenIDs = hiddenSet
        let map = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        return repairedOrder(allIDs: allIDs)
            .compactMap { map[$0] }
            .filter { !hiddenIDs.contains($0.id) }
    }

    func isVisible(_ id: String) -> Bool {
        !hiddenSet.contains(id)
    }

    /// Show or hide one market. Newly shown markets join the end of the order
    /// (extension behaviour: `order = unique(order + allIDs)`).
    mutating func setVisible(_ visible: Bool, id: String, allIDs: [String]) {
        if visible {
            hidden.removeAll { $0 == id }
        } else if !hidden.contains(id) {
            hidden.append(id)
        }
        var merged = repairedOrder(allIDs: allIDs)
        var seen = Set<String>()
        merged = merged.filter { seen.insert($0).inserted }
        order = merged
    }

    /// Move the dragged market onto the target market's position. The resulting
    /// order is the new visible sequence followed by the hidden ids, matching
    /// the extension (which rebuilds order from the visible card DOM).
    mutating func moveVisible(id: String, onto targetID: String, all: [Exchange] = exchanges) {
        guard id != targetID else { return }
        let allIDs = all.map(\.id)
        var visibleIDs = visibleExchanges(all).map(\.id)
        guard let from = visibleIDs.firstIndex(of: id),
              let to = visibleIDs.firstIndex(of: targetID) else { return }
        let moved = visibleIDs.remove(at: from)
        visibleIDs.insert(moved, at: min(to, visibleIDs.count))
        let visibleSet = Set(visibleIDs)
        let hiddenIDs = repairedOrder(allIDs: allIDs).filter { !visibleSet.contains($0) }
        var seen = Set<String>()
        order = (visibleIDs + hiddenIDs).filter { seen.insert($0).inserted }
    }

    /// First-run prompt stays until the user makes any notification choice.
    var shouldShowNotifyOnboarding: Bool { !notifyConfigured }
}

// MARK: - Store

/// Single JSON blob in UserDefaults (or an injected store).
public final class SettingsStore {
    public static let storageKey = "tradingclock.settings.v1"

    private let storage: KeyValueStorage
    public private(set) var settings: AppSettings
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(storage: KeyValueStorage) {
        self.storage = storage
        if let data = storage.data(forKey: Self.storageKey),
           let decoded = try? decoder.decode(AppSettings.self, from: data) {
            self.settings = Self.sanitized(decoded)
        } else {
            self.settings = .default
        }
    }

    @discardableResult
    public func update(_ mutate: (inout AppSettings) -> Void) -> AppSettings {
        var next = settings
        mutate(&next)
        settings = Self.sanitized(next)
        save()
        return settings
    }

    private func save() {
        guard let data = try? encoder.encode(settings) else { return }
        storage.set(data, forKey: Self.storageKey)
    }

    static func sanitized(_ input: AppSettings) -> AppSettings {
        var out = input
        let validEvents = Set(MarketEventType.allCases.map(\.rawValue))
        var seen = Set<String>()
        out.notifyEvents = out.notifyEvents.filter { validEvents.contains($0) && seen.insert($0).inserted }
        out.notifyMinutes = min(60, max(1, out.notifyMinutes))
        if out.notifyEnabled { out.notifyConfigured = true }
        return out
    }
}
