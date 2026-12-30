import XCTest
@testable import TradingClockCore

final class I18nTests: XCTestCase {

    func testLangsIsTheSevenLanguageRegisterAndDefaultIsEn() {
        XCTAssertEqual(I18n.allLangs, [
            LangInfo(code: .en, label: "English", short: "EN"),
            LangInfo(code: .zh, label: "简体中文", short: "简体"),
            LangInfo(code: .zh_TW, label: "繁體中文", short: "繁體"),
            LangInfo(code: .ja, label: "日本語", short: "日本"),
            LangInfo(code: .ko, label: "한국어", short: "한국"),
            LangInfo(code: .fr, label: "Français", short: "FR"),
            LangInfo(code: .de, label: "Deutsch", short: "DE"),
        ])
        XCTAssertEqual(I18n.defaultLang, .en)
    }

    func testLangsShortLabelsAreTwoCharNativeAbbreviationsUniquePerLanguage() {
        for l in I18n.allLangs {
            XCTAssertEqual(l.short.count, 2, "\(l.code) short label must be 2 chars")
        }
        XCTAssertEqual(Set(I18n.allLangs.map(\.short)).count, I18n.allLangs.count)
    }

    func testTReturnsAccurateLocalizedStrings() {
        XCTAssertEqual(I18n.t(.ko, "toOpen"), "개장까지")
        XCTAssertEqual(I18n.t(.zh_TW, "toOpen"), "距開盤")
        XCTAssertEqual(I18n.t(.fr, "toOpen"), "Ouvre dans")
        XCTAssertEqual(I18n.t(.de, "toOpen"), "Öffnet in")
        XCTAssertEqual(I18n.t(.zh, "toOpen"), "距开盘")
        XCTAssertEqual(I18n.t(.en, "toOpen"), "Opens in")
    }

    func testUnknownLanguageFallsBackToEn() {
        XCTAssertEqual(I18n.t("it", "toOpen"), I18n.t(.en, "toOpen"))
        XCTAssertEqual(I18n.t("es", "tabMarkets"), I18n.t(.en, "tabMarkets"))
    }

    func testMissingKeyReturnsKeyStringItself() {
        XCTAssertEqual(I18n.t(.en, "__nope__"), "__nope__")
        XCTAssertEqual(I18n.t(.fr, "__missing_key__"), "__missing_key__")
    }

    func testDotPathLookupWalksNestedObjectsAcrossLanguages() {
        XCTAssertEqual(I18n.t(.ja, "notifyEventLabels.open"), "まもなく開場")
        XCTAssertEqual(I18n.t(.ko, "eventLabels.lunchEnd"), "점심 종료")
        XCTAssertEqual(I18n.t(.zh, "phase.auction"), "集合竞价")
        XCTAssertEqual(I18n.t(.zh_TW, "phase.auction"), "集合競價")
        XCTAssertEqual(I18n.t(.fr, "notifyEventLabels.close"), "Clôture imminente")
        XCTAssertEqual(I18n.t(.de, "notifyEventLabels.open"), "Öffnet in Kürze")
    }

    func testExNameFallbackChainAndMultiLanguageSupport() {
        let nyse = Exchange(
            id: "NYSE", name: "纽约证券交易所", city: "New York", country: "US", flag: "🇺🇸",
            timezone: "America/New_York", localShortName: "美东时间",
            names: ["zh_TW": "紐約證券交易所"], sessions: []
        )
        XCTAssertEqual(I18n.exName(nyse, .zh), "纽约证券交易所")
        XCTAssertEqual(I18n.exName(nyse, .zh_TW), "紐約證券交易所")
        XCTAssertEqual(I18n.exName(nyse, .de), "New York NYSE")

        let lse = Exchange(
            id: "LSE", name: "伦敦证券交易所", city: "London", country: "GB", flag: "🇬🇧",
            timezone: "Europe/London", localShortName: "伦敦时间",
            names: ["fr": "Bourse de Londres"], sessions: []
        )
        XCTAssertEqual(I18n.exName(lse, .fr), "Bourse de Londres")

        let custom = Exchange(
            id: "CUSTOM", name: "自定义交易所", city: "CustomCity", country: "XX", flag: "🏳️",
            timezone: "UTC", localShortName: "UTC", sessions: []
        )
        XCTAssertEqual(I18n.exName(custom, .de), "CustomCity CUSTOM")
    }

    func testExTzZhZhTWOtherwiseTzEnLabelElseTimezone() {
        let sse = Exchange(
            id: "SSE", name: "上海证券交易所", city: "Shanghai", country: "CN", flag: "🇨🇳",
            timezone: "Asia/Shanghai", localShortName: "北京时间", sessions: []
        )
        XCTAssertEqual(I18n.exTz(sse, .zh), "北京时间")
        XCTAssertEqual(I18n.exTz(sse, .zh_TW), "北京時間")
        XCTAssertEqual(I18n.exTz(sse, .ja), "BJT")
        XCTAssertEqual(I18n.exTz(sse, .fr), "BJT")
        XCTAssertEqual(I18n.exTz(sse, .de), "BJT")
        let unknown = Exchange(
            id: "UNKNOWN", name: "X", city: "X", country: "XX", flag: "🏳️",
            timezone: "UTC", localShortName: "X", sessions: []
        )
        XCTAssertEqual(I18n.exTz(unknown, .en), "UTC")
    }

    func testNormalizeHandlesStandardLocaleTags() {
        XCTAssertEqual(I18n.normalize("ja-JP"), .ja)
        XCTAssertEqual(I18n.normalize("zh-CN"), .zh)
        XCTAssertEqual(I18n.normalize("zh-TW"), .zh_TW)
        XCTAssertEqual(I18n.normalize("zh-HK"), .zh_TW)
        XCTAssertEqual(I18n.normalize("zh-Hant-TW"), .zh_TW)
        XCTAssertEqual(I18n.normalize("ko-KR"), .ko)
        XCTAssertEqual(I18n.normalize("fr-FR"), .fr)
        XCTAssertEqual(I18n.normalize("fr-CA"), .fr)
        XCTAssertEqual(I18n.normalize("de-DE"), .de)
        XCTAssertEqual(I18n.normalize("de-AT"), .de)
        XCTAssertEqual(I18n.normalize("en-US"), .en)
        XCTAssertEqual(I18n.normalize("it-IT"), .en)
    }

    func testDetectAndGetLang() {
        XCTAssertTrue(Lang.allCases.contains(I18n.detect()))
        XCTAssertEqual(I18n.detect(preferred: ["zh-Hant-HK", "en-US"]), .zh_TW)
        XCTAssertEqual(I18n.getLang(stored: "ja"), .ja)
        XCTAssertEqual(I18n.getLang(stored: "zh_TW"), .zh_TW)
        XCTAssertEqual(I18n.getLang(stored: "zh-TW"), .zh_TW)
        XCTAssertEqual(I18n.getLang(stored: "fr"), .fr)
        XCTAssertEqual(I18n.getLang(stored: "de"), .de)
        XCTAssertEqual(I18n.getLang(stored: "xx"), .en)
        XCTAssertEqual(I18n.getLang(stored: nil, preferred: ["ja-JP"]), .ja)
        XCTAssertTrue(Lang.allCases.contains(I18n.getLang(stored: nil)))
    }

    func testWeekdayDataHasSevenWeekdaysForAllSevenLanguages() {
        for lang in Lang.allCases {
            XCTAssertEqual(I18n.weekdayData(lang).weekdays.count, 7, "lang=\(lang)")
        }
        XCTAssertEqual(I18n.weekdayData(.ko).weekPrefix, "(")
        XCTAssertEqual(I18n.weekdayData(.ko).weekSuffix, ")")
        XCTAssertEqual(I18n.weekdayData(.ja).weekPrefix, "")
        XCTAssertEqual(I18n.weekdayData(.ja).weekSuffix, "曜")
        XCTAssertEqual(I18n.weekdayData(.ja).weekdays[2], "火")
        XCTAssertEqual(I18n.weekdayData(.zh).weekPrefix, "周")
        XCTAssertEqual(I18n.weekdayData(.zh_TW).weekPrefix, "週")
        XCTAssertEqual(I18n.weekdayData(.en).weekPrefix, "")
        XCTAssertEqual(I18n.weekdayData(.fr).weekPrefix, "")
        XCTAssertEqual(I18n.weekdayData(.de).weekPrefix, "")
    }

    private func activeText(_ lang: Lang, _ active: Int, _ total: Int) -> String {
        let s = I18n.activeSummary(lang)
        return "\(s.prefix)\(active) / \(total)\(s.suffix)"
    }

    func testActiveTemplatesMatchExtensionOutput() {
        XCTAssertEqual(activeText(.en, 3, 5), "3 / 5 markets trading")
        XCTAssertEqual(activeText(.zh, 3, 5), "正在交易 3 / 5 个市场")
        XCTAssertEqual(activeText(.zh_TW, 3, 5), "正在交易 3 / 5 個市場")
        XCTAssertEqual(activeText(.ja, 3, 5), "3 / 5 市場が取引中")
        XCTAssertEqual(activeText(.ko, 3, 5), "거래 중 3 / 5 시장")
        XCTAssertEqual(activeText(.fr, 3, 5), "3 / 5 marchés ouverts")
        XCTAssertEqual(activeText(.de, 3, 5), "3 / 5 Märkte geöffnet")
    }

    func testTEventMapsToNotifyEventLabelsForAllLanguages() {
        XCTAssertEqual(I18n.tEvent(.en, .open), "Opening Soon")
        XCTAssertEqual(I18n.tEvent(.zh, .close), "即将收盘")
        XCTAssertEqual(I18n.tEvent(.zh_TW, .close), "即將收盤")
        XCTAssertEqual(I18n.tEvent(.ja, .lunchEnd), "昼休みまもなく終了")
        XCTAssertEqual(I18n.tEvent(.ko, .nightEnd), "야간 곧 종료")
        XCTAssertEqual(I18n.tEvent(.fr, .open), "Ouverture imminente")
        XCTAssertEqual(I18n.tEvent(.de, .open), "Öffnet in Kürze")
    }

    func testBodyPrefixFormatsCorrectlyAcrossLanguages() {
        XCTAssertEqual(I18n.bodyPrefix(.en, minutes: 5), "5min · ")
        XCTAssertEqual(I18n.bodyPrefix(.zh, minutes: 5), "5分钟后")
        XCTAssertEqual(I18n.bodyPrefix(.zh_TW, minutes: 5), "5分鐘後")
        XCTAssertEqual(I18n.bodyPrefix(.ja, minutes: 5), "5分後 · ")
        XCTAssertEqual(I18n.bodyPrefix(.ko, minutes: 5), "5분 후 · ")
        XCTAssertEqual(I18n.bodyPrefix(.fr, minutes: 5), "Dans 5 min · ")
        XCTAssertEqual(I18n.bodyPrefix(.de, minutes: 5), "In 5 Min. · ")
        XCTAssertEqual(I18n.bodyPrefix(.fr, minutes: 0), "Imminent · ")
        XCTAssertEqual(I18n.bodyPrefix(.de, minutes: 0), "In Kürze · ")
    }

    func testThemeNamesDefinedAcrossAllSevenLanguages() {
        let themes = ["themeDark", "themeLight", "themePink", "themeForest", "themeGlacier", "themeMocha"]
        for lang in Lang.allCases {
            for th in themes {
                let name = I18n.t(lang, th)
                XCTAssertTrue(!name.isEmpty && name != th, "Missing \(th) in \(lang)")
            }
        }
        XCTAssertEqual(I18n.t(.zh, "themeGlacier"), "冰川")
        XCTAssertEqual(I18n.t(.zh, "themeMocha"), "黑巧")
        XCTAssertEqual(I18n.t(.en, "themeGlacier"), "Glacier Frost")
        XCTAssertEqual(I18n.t(.en, "themeMocha"), "Dark Mocha")
        XCTAssertEqual(I18n.t(.ja, "themeDark"), "宵の深空")
        XCTAssertEqual(I18n.t(.ja, "themePink"), "桜霞")
        XCTAssertEqual(I18n.t(.ja, "themeMocha"), "深煎りモカ")
        XCTAssertEqual(I18n.t(.ko, "themeDark"), "깊은 우주")
        XCTAssertEqual(I18n.t(.ko, "themeLight"), "호박빛 여명")
        XCTAssertEqual(I18n.t(.ko, "themeForest"), "숲속의 안개")
        XCTAssertEqual(I18n.t(.fr, "themeGlacier"), "Glacier Givré")
        XCTAssertEqual(I18n.t(.fr, "themeMocha"), "Moka Noir")
        XCTAssertEqual(I18n.t(.de, "themeDark"), "Tiefer Kosmos")
        XCTAssertEqual(I18n.t(.de, "themeGlacier"), "Gletscher Frost")
        XCTAssertEqual(I18n.t(.de, "themePink"), "Zartes Altrosa")
    }

    func testAllTwentyExchangesHaveFiveLocalizedNames() {
        XCTAssertEqual(exchanges.count, 20)
        for e in exchanges {
            for code in ["ja", "ko", "zh_TW", "fr", "de"] {
                XCTAssertNotNil(e.names[code], "\(e.id) missing \(code)")
                XCTAssertFalse(e.names[code]?.isEmpty ?? true, "\(e.id) empty \(code)")
            }
        }
    }

    func testCalendarCoverageKeysExactStringsInAllLanguages() {
        let expected: [Lang: [String: String]] = [
            .en: ["phase.unknown": "No data", "calendarPending": "Calendar not up to date", "calendarCoveredTo": "Calendar covers through"],
            .zh: ["phase.unknown": "日历待更新", "calendarPending": "日历待更新", "calendarCoveredTo": "日历覆盖至"],
            .zh_TW: ["phase.unknown": "日曆待更新", "calendarPending": "日曆待更新", "calendarCoveredTo": "日曆覆蓋至"],
            .ja: ["phase.unknown": "カレンダー未更新", "calendarPending": "カレンダー未更新", "calendarCoveredTo": "カレンダー対応"],
            .ko: ["phase.unknown": "캘린더 미갱신", "calendarPending": "캘린더 갱신 필요", "calendarCoveredTo": "캘린더 적용"],
            .fr: ["phase.unknown": "Calendrier à mettre à jour", "calendarPending": "Calendrier non à jour", "calendarCoveredTo": "Calendrier jusqu’à"],
            .de: ["phase.unknown": "Kalender ausstehend", "calendarPending": "Kalender nicht aktuell", "calendarCoveredTo": "Kalender bis"],
        ]
        for lang in Lang.allCases {
            for (key, value) in expected[lang] ?? [:] {
                XCTAssertEqual(I18n.t(lang, key), value, "\(lang) \(key)")
                XCTAssertEqual(I18n.t(lang, key), I18n.t(lang, key).trimmingCharacters(in: .whitespacesAndNewlines))
                XCTAssertFalse(I18n.t(lang, key).isEmpty)
                XCTAssertNotEqual(I18n.t(lang, key), key)
            }
        }
    }

    func testNotificationOnboardingKeysExistWithExactStringsAndAllDiffer() {
        let expected: [Lang: [String: String]] = [
            .en: ["notifyOnboardTitle": "Reminders are off by default", "notifyOnboardBtn": "Turn on reminders"],
            .zh: ["notifyOnboardTitle": "默认不发送通知", "notifyOnboardBtn": "开启提醒"],
            .zh_TW: ["notifyOnboardTitle": "預設不發送通知", "notifyOnboardBtn": "開啟提醒"],
            .ja: ["notifyOnboardTitle": "通知は初期状態でオフです", "notifyOnboardBtn": "通知をオンにする"],
            .ko: ["notifyOnboardTitle": "알림은 기본적으로 꺼져 있습니다", "notifyOnboardBtn": "알림 켜기"],
            .fr: ["notifyOnboardTitle": "Notifications désactivées par défaut", "notifyOnboardBtn": "Activer les rappels"],
            .de: ["notifyOnboardTitle": "Benachrichtigungen standardmäßig aus", "notifyOnboardBtn": "Erinnerungen aktivieren"],
        ]
        let keys = ["notifyOnboardTitle", "notifyOnboardBtn"]
        for lang in Lang.allCases {
            for key in keys {
                XCTAssertEqual(I18n.t(lang, key), expected[lang]?[key], "\(lang) \(key)")
            }
        }
        for key in keys {
            let values = Set(Lang.allCases.map { I18n.t($0, key) })
            XCTAssertEqual(values.count, Lang.allCases.count, "\(key) must differ per language")
        }
    }

    func testExtraIOSStringsExistInEveryLanguage() {
        let keys = ["emptyMarketsTitle", "emptyMarketsBody", "emptyMarketsAction", "notifyPermissionDenied", "notifyOpenSettings"]
        for key in keys {
            let values = Set(Lang.allCases.map { I18n.t($0, key) })
            XCTAssertEqual(values.count, Lang.allCases.count, "\(key) must be translated in every language")
            for lang in Lang.allCases {
                let v = I18n.t(lang, key)
                XCTAssertFalse(v.isEmpty)
                XCTAssertNotEqual(v, key)
            }
        }
    }
}
