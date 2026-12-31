import Foundation
import TradingClockCore

/// App Store 截图自动化开关。只在模拟器用启动参数显式传入时生效
/// （`xcrun simctl launch ... -TCScene settings -TCTheme glacier -TCLang zh`），
/// 真实用户不会命中这条路径；覆盖项一律不写回设置存储。
struct ShotConfig {
    let scene: String?
    let theme: String?
    let lang: String?
    let only: [String]?
    let scroll: String?

    static func read(from defaults: UserDefaults = .standard) -> ShotConfig? {
        let scene = defaults.string(forKey: "TCScene")
        let theme = defaults.string(forKey: "TCTheme")
        let lang = defaults.string(forKey: "TCLang")
        let only = defaults.string(forKey: "TCOnly")
        let scroll = defaults.string(forKey: "TCScroll")
        guard scene != nil || theme != nil || lang != nil || only != nil || scroll != nil else {
            return nil
        }
        let onlyIDs = only?
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return ShotConfig(
            scene: scene,
            theme: theme,
            lang: lang,
            only: onlyIDs?.isEmpty == false ? onlyIDs : nil,
            scroll: scroll
        )
    }

    /// Applies shot overrides to an in-memory copy of the settings.
    func applying(to input: AppSettings) -> AppSettings {
        var s = input
        if let theme { s.theme = theme }
        if let lang { s.lang = lang }
        if let only {
            s.hidden = exchanges.map(\.id).filter { !only.contains($0) }
        }
        return s
    }
}
