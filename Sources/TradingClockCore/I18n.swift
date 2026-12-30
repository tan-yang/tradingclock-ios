import Foundation

public enum Lang: String, CaseIterable, Sendable, Codable {
    case en
    case zh
    case zh_TW
    case ja
    case ko
    case fr
    case de
}

public struct LangInfo: Equatable, Sendable {
    public let code: Lang
    public let label: String
    public let short: String
}

public struct WeekdayData: Equatable, Sendable {
    public let weekdays: [String]
    public let weekPrefix: String
    public let weekSuffix: String
}

public struct ActiveSummary: Equatable, Sendable {
    public let prefix: String
    public let suffix: String
}

/// Shared 7-language copy (en / zh / zh_TW / ja / ko / fr / de), ported from
/// the extension's `i18n.js`. Pure, zero-dependency, Linux-testable.
public enum I18n {

    public static let defaultLang: Lang = .en

    public static let allLangs: [LangInfo] = [
        LangInfo(code: .en, label: "English", short: "EN"),
        LangInfo(code: .zh, label: "简体中文", short: "简体"),
        LangInfo(code: .zh_TW, label: "繁體中文", short: "繁體"),
        LangInfo(code: .ja, label: "日本語", short: "日本"),
        LangInfo(code: .ko, label: "한국어", short: "한국"),
        LangInfo(code: .fr, label: "Français", short: "FR"),
        LangInfo(code: .de, label: "Deutsch", short: "DE"),
    ]

    private static let tzEn: [String: String] = [
        "SSE": "BJT", "SZSE": "BJT", "HKEX": "HKT", "TSE": "JST", "JPX": "JST",
        "KRX": "KST", "SGX": "SGT", "NSE": "IST", "ASX": "AEDT", "TWSE": "CST",
        "SET": "ICT", "NYSE": "ET", "NASDAQ": "ET", "TSX": "ET", "B3": "BRT",
        "LSE": "GMT", "XETRA": "CET", "EURONEXT": "CET", "SIX": "CET", "MOEX": "MSK",
    ]

    private static let tzZhTW: [String: String] = [
        "SSE": "北京時間", "SZSE": "北京時間", "HKEX": "香港時間", "TSE": "東京時間", "JPX": "東京時間",
        "KRX": "首爾時間", "SGX": "新加坡時間", "NSE": "印度時間", "ASX": "雪梨時間", "TWSE": "台北時間",
        "SET": "曼谷時間", "NYSE": "美東時間", "NASDAQ": "美東時間", "TSX": "美東時間", "B3": "巴西時間",
        "LSE": "倫敦時間", "XETRA": "中歐時間", "EURONEXT": "中歐時間", "SIX": "中歐時間", "MOEX": "莫斯科時間",
    ]

    /// Copy added for the iOS app (empty states, notification permission).
    static let extraTable: [String: [String: String]] = [
        "en": [
            "emptyMarketsTitle": "No markets to show",
            "emptyMarketsBody": "Turn markets back on in Settings.",
            "emptyMarketsAction": "Open Settings",
            "notifyPermissionDenied": "Notifications are turned off for Trading Clock in iOS Settings.",
            "notifyOpenSettings": "Open iOS Settings",
        ],
        "zh": [
            "emptyMarketsTitle": "还没有显示的市场",
            "emptyMarketsBody": "到设置里把想看的市场打开。",
            "emptyMarketsAction": "去设置",
            "notifyPermissionDenied": "系统里已关闭 Trading Clock 的通知权限。",
            "notifyOpenSettings": "打开系统设置",
        ],
        "zh_TW": [
            "emptyMarketsTitle": "還沒有顯示的市場",
            "emptyMarketsBody": "到設定裡把想看的市場打開。",
            "emptyMarketsAction": "去設定",
            "notifyPermissionDenied": "系統裡已關閉 Trading Clock 的通知權限。",
            "notifyOpenSettings": "開啟系統設定",
        ],
        "ja": [
            "emptyMarketsTitle": "表示中の市場がありません",
            "emptyMarketsBody": "設定で表示する市場をオンにしてください。",
            "emptyMarketsAction": "設定を開く",
            "notifyPermissionDenied": "iOSの設定で Trading Clock の通知がオフになっています。",
            "notifyOpenSettings": "iOSの設定を開く",
        ],
        "ko": [
            "emptyMarketsTitle": "표시된 시장이 없습니다",
            "emptyMarketsBody": "설정에서 표시할 시장을 켜세요.",
            "emptyMarketsAction": "설정 열기",
            "notifyPermissionDenied": "iOS 설정에서 Trading Clock 알림이 꺼져 있습니다.",
            "notifyOpenSettings": "iOS 설정 열기",
        ],
        "fr": [
            "emptyMarketsTitle": "Aucun marché affiché",
            "emptyMarketsBody": "Réactivez des marchés dans les réglages.",
            "emptyMarketsAction": "Ouvrir les réglages",
            "notifyPermissionDenied": "Les notifications de Trading Clock sont désactivées dans les réglages iOS.",
            "notifyOpenSettings": "Ouvrir les réglages iOS",
        ],
        "de": [
            "emptyMarketsTitle": "Keine Märkte sichtbar",
            "emptyMarketsBody": "Aktiviere Märkte in den Einstellungen.",
            "emptyMarketsAction": "Einstellungen öffnen",
            "notifyPermissionDenied": "Mitteilungen für Trading Clock sind in den iOS-Einstellungen ausgeschaltet.",
            "notifyOpenSettings": "iOS-Einstellungen öffnen",
        ],
    ]

    // MARK: - Language resolution

    /// Pure normalization of standard locale tags ('zh-TW', 'zh-HK', 'fr-FR', …).
    public static func normalize(_ input: String?) -> Lang {
        let str = (input ?? "").lowercased().replacingOccurrences(of: "_", with: "-")
        if str == "zh-tw" || str == "zh-hk" || str == "zh-mo" || str.hasPrefix("zh-hant") {
            return .zh_TW
        }
        if str.hasPrefix("zh") { return .zh }
        if str.hasPrefix("ja") { return .ja }
        if str.hasPrefix("ko") { return .ko }
        if str.hasPrefix("fr") { return .fr }
        if str.hasPrefix("de") { return .de }
        return defaultLang
    }

    /// Resolve any input to a known language code (JS `pickLang`).
    static func pick(_ raw: String?) -> Lang {
        guard let raw, !raw.isEmpty else { return defaultLang }
        if let exact = Lang(rawValue: raw) { return exact }
        return normalize(raw)
    }

    public static func detect(preferred: [String] = Locale.preferredLanguages) -> Lang {
        normalize(preferred.first ?? "en")
    }

    public static func getLang(stored: String?, preferred: [String] = Locale.preferredLanguages) -> Lang {
        if let stored { return pick(stored) }
        return detect(preferred: preferred)
    }

    // MARK: - Lookup

    /// Dot-path lookup with fallback chain: lang → en → key itself.
    public static func t(_ lang: Lang, _ key: String) -> String {
        if let value = table[lang.rawValue]?[key] { return value }
        if let value = extraTable[lang.rawValue]?[key] { return value }
        if let value = table["en"]?[key] ?? extraTable["en"]?[key] { return value }
        return key
    }

    /// String-code overload, mirroring the JS API (unknown codes fall back to en).
    public static func t(_ langCode: String, _ key: String) -> String {
        t(pick(langCode), key)
    }

    public static func weekdayData(_ lang: Lang) -> WeekdayData {
        WeekdayData(
            weekdays: arrayTable["weekdays"]?[lang.rawValue] ?? arrayTable["weekdays"]?["en"] ?? [],
            weekPrefix: t(lang, "weekPrefix"),
            weekSuffix: t(lang, "weekSuffix")
        )
    }

    public static func exName(_ ex: Exchange, _ lang: Lang) -> String {
        if lang == .zh { return ex.name }
        if let localized = ex.names[lang.rawValue], !localized.isEmpty { return localized }
        return "\(ex.city) \(ex.id)"
    }

    public static func exTz(_ ex: Exchange, _ lang: Lang) -> String {
        if lang == .zh { return ex.localShortName }
        if lang == .zh_TW {
            if let v = tzZhTW[ex.id], !v.isEmpty { return v }
            if !ex.localShortName.isEmpty { return ex.localShortName }
            if let v = tzEn[ex.id], !v.isEmpty { return v }
            return ex.timezone
        }
        if let v = tzEn[ex.id], !v.isEmpty { return v }
        return ex.timezone
    }

    public static func activeSummary(_ lang: Lang) -> ActiveSummary {
        let tpl = activeTemplates[lang.rawValue] ?? activeTemplates["en"] ?? (prefix: "", suffix: "")
        return ActiveSummary(prefix: tpl.prefix, suffix: tpl.suffix)
    }

    /// Notification-title helper: `notifyEventLabels.<type>`.
    public static func tEvent(_ lang: Lang, _ type: MarketEventType) -> String {
        t(lang, "notifyEventLabels.\(type.rawValue)")
    }

    /// Notification body prefix: "5min · " style lead-in before the event time.
    public static func bodyPrefix(_ lang: Lang, minutes: Int) -> String {
        switch lang {
        case .en:
            return minutes > 0 ? "\(minutes)min · " : ""
        case .zh:
            return minutes > 0 ? "\(minutes)分钟后" : "即将"
        case .zh_TW:
            return minutes > 0 ? "\(minutes)分鐘後" : "即將"
        case .ja:
            return minutes > 0 ? "\(minutes)分後 · " : "まもなく"
        case .ko:
            return minutes > 0 ? "\(minutes)분 후 · " : "곧"
        case .fr:
            return minutes > 0 ? "Dans \(minutes) min · " : "Imminent · "
        case .de:
            return minutes > 0 ? "In \(minutes) Min. · " : "In Kürze · "
        }
    }

    public static func timeFmt(_ h: Int, _ m: Int) -> String {
        let hh = h < 10 ? "0\(h)" : "\(h)"
        let mm = m < 10 ? "0\(m)" : "\(m)"
        return "\(hh):\(mm)"
    }
}
