# TradingClock iOS — 实施计划（2026-12-30）

来源：`../28.tradingclock_crx`（Chrome 扩展 v1.6.1）。目标：原生 SwiftUI iOS App，使用 iOS 26
原生 Liquid Glass（`glassEffect` / `GlassEffectContainer` / 系统玻璃 Tab Bar / 工具栏），
不再用 CSS 模拟玻璃。

## 结论

- 工程目录：`~/Documents/Projects/28-a.TradingClock`
- App 名 `TradingClock`，显示名 `Trading Clock`，Bundle ID `com.yang.tradingclock`
- 最低 iOS 26.0（原生 Liquid Glass API 要求）；iPhone + iPad
- 业务逻辑进 SwiftPM 包 `TradingClockCore`（仅 Foundation，Linux 可 `swift test`）
- 构建：GitHub Actions 公共仓库 `tan-yang/tradingclock-ios`，macos-26 + Xcode 26.6 出未签名 IPA
- 版本号 1.0.0（iOS 首个版本）

## 核心（TradingClockCore）

| 文件 | 来源 | 说明 |
| --- | --- | --- |
| `Models.swift` | exchanges.js 结构 | `Exchange` / `TradingSession` / `HolidayCalendar` / `HolidayRule` |
| `ExchangeData.swift` | 生成自 `src/data/exchanges.js` | 20 家交易所，含 2025–2027 休市与半天市 |
| `TimeEngine.swift` | `src/utils/time.js` | 日期用整数 civil-day 算法；时区用 `TimeZone.secondsFromGMT` 按候选偏移解析（与 JS 同算法，DST 安全） |
| `I18n.swift` + `I18nData.swift` | `src/i18n.js` + 生成表 | 7 语言、交易所名、时区短名、通知文案；新增空态/通知权限文案 7 语言齐全 |
| `Settings.swift` | `utils/settings.js` + store | `AppSettings` + `SettingsStore`（JSON 存 UserDefaults，可注入内存实现） |
| `NotificationPlanner.swift` | `background.js` 通知逻辑 | iOS 本地通知：按未来 8 天会话边界预排（≤60 条），替代 1 分钟轮询；去重靠重排 |

测试：把 `test/time.test.js`（全部用例）、`test/i18n.test.js`、`test/settings.test.js` 移植为 XCTest，
另加 NotificationPlanner 用例；Linux 上 `swift test` 必须全绿。

## App 层（SwiftUI，iOS 26）

- `TradingClockApp.swift`：`@main`、`UNUserNotificationCenterDelegate`（前台也出横幅）、scenePhase 刷新
- `AppModel.swift`：`@Observable @MainActor`，设置/主题/语言/排序/通知权限与调度
- `Theme.swift`：6 套主题（深空/晨曦/樱粉/林雾/冰川/黑巧）背景色、强调色、时钟渐变、明暗外观
- `BackgroundView.swift`：主题渐变 + 缓慢漂移的光斑（尊重“减弱动态效果”）
- `MarketsView.swift` / `ExchangeCard.swift`：
  - 顶部日期 + 细体渐变时钟（`TimelineView` 每秒）+ “正在交易 N / M 个市场”
  - 20 张卡片：`.glassEffect(.regular, in: RoundedRectangle(...))`，整列放进 `GlassEffectContainer`
  - 状态徽章按阶段着色（开盘/竞价/盘前/盘后/午休/夜盘/休市/日历待更新），倒计时数字滚动过渡
  - 拖拽排序（`.draggable` + `.dropDestination`，落点目标卡片即换位）；隐藏市场为空态卡片 + 去设置按钮
- `SettingsView.swift`：玻璃卡片分组
  - 外观：原生玻璃 `‹ [主题] ›`（`GlassEffectContainer` + 圆形 `.glassEffect(.regular.interactive())`）+ 6 色点
  - 市场：20 行开关 + 日历覆盖年份
  - 语言：7 个玻璃胶囊（FlowLayout），选中着色
  - 通知：首次引导卡片（默认关闭）、开关、提前 1–60 分钟滑杆、5 类事件胶囊；权限被拒时提示 + 去系统设置
  - 关于：应用 / 版本（读 Bundle）/ 本地时区
  - 支持：折叠 + Ko-fi / Buy me a coffee / 官网链接
  - 不做“推荐”区：原内容是 Chrome 扩展互推，在 iOS 上没有意义
- 底部 Tab：原生 `TabView`（系统 Liquid Glass 悬浮 Tab Bar），`.tabBarMinimizeBehavior(.onScrollDown)`
- 图标：沿用扩展的时钟 + K 线母题，1024 PNG 无透明

## 基础设施

- `project.yml`（XcodeGen，iOS 26.0，Xcode 26）、`App/Info.plist`、`Assets.xcassets`（AppIcon / AccentColor / LaunchBackground）
- `.github/workflows/ios.yml`：Linux `swift test` → macOS 构建未签名 IPA（默认 macos-26 + `/Applications/Xcode_26.6.app`）
- `scripts/verify-ipa.sh`（期望 MinimumOSVersion 26.0）、`scripts/fetch-ci-logs.sh`
- 公共仓库（免费 Actions runner），推送 main 触发构建

## 验收

- [x] 1. 本地 `swift test` 全绿（96 条：时间引擎 58 / i18n 19 / 设置 9 / 通知规划 10）
- [x] 2. 本地校验 `project.yml` / 工作流 YAML / Info.plist / xcassets JSON / shell 脚本
- [x] 3. GitHub Actions 两个 Job 成功（run 52792794124，Xcode 26.6 + iPhoneOS 26.5 SDK，
      零 Swift 警告），产出 IPA 并通过 `verify-ipa.sh`（arm64、iOS 26.0、iPhone + iPad）
- [x] 4. 真机安装运行正常（用户 2026-12-31 验收）
- 备注：GitHub 托管 macOS runner 高峰会排队 15 分钟后被自动取消（0 步骤、`runner_name` 为空），
  重跑即可；功能与第一次成功构建（18c5d20）一致。
