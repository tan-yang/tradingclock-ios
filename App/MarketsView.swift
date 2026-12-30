import CoreTransferable
import SwiftUI
import TradingClockCore

struct MarketsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let theme = model.theme
        ZStack {
            BackgroundView(theme: theme)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                MarketsContent(now: context.date, theme: theme)
            }
        }
    }
}

private struct MarketsContent: View {
    @Environment(AppModel.self) private var model
    let now: Date
    let theme: AppTheme

    var body: some View {
        let visible = model.visibleExchanges
        let active = visible.reduce(0) { count, ex in
            let phase = MarketTime.getCurrentStatus(ex, now: now).phase
            return count + ((phase == .open || phase == .auction) ? 1 : 0)
        }
        ScrollView {
            VStack(spacing: 16) {
                header(active: active, total: visible.count)
                if visible.isEmpty {
                    EmptyMarketsCard(theme: theme)
                } else {
                    GlassEffectContainer(spacing: 8) {
                        VStack(spacing: 12) {
                            ForEach(visible) { exchange in
                                ExchangeCard(exchange: exchange, now: now, theme: theme)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private func header(active: Int, total: Int) -> some View {
        let lang = model.lang
        let summary = I18n.activeSummary(lang)
        let summaryPrefix = Text(summary.prefix).foregroundStyle(theme.textSecondary)
        let summaryCount = Text("\(active)").foregroundStyle(theme.accent).fontWeight(.semibold)
        let summaryRest = Text(" / \(total)\(summary.suffix)").foregroundStyle(theme.textSecondary)
        return VStack(spacing: 4) {
            Text(headerDate(lang: lang).uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.1)
                .foregroundStyle(theme.textSecondary)
            Text(headerTime)
                .font(.system(size: 62, weight: .thin))
                .monospacedDigit()
                .foregroundStyle(
                    LinearGradient(colors: theme.clockColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            Text("\(summaryPrefix)\(summaryCount)\(summaryRest)")
                .font(.system(size: 13, weight: .medium))
                .tracking(0.3)
        }
        .padding(.bottom, 4)
        .accessibilityElement(children: .combine)
    }

    private var headerTime: String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        return String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    private func headerDate(lang: Lang) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day, .weekday], from: now)
        let wd = I18n.weekdayData(lang)
        let index = (c.weekday ?? 1) - 1
        let weekday = wd.weekdays.indices.contains(index) ? wd.weekdays[index] : ""
        return String(
            format: "%d · %02d/%02d %@%@%@",
            c.year ?? 0, c.month ?? 0, c.day ?? 0, wd.weekPrefix, weekday, wd.weekSuffix
        )
    }
}

// MARK: - Exchange card

private struct ExchangeCard: View {
    @Environment(AppModel.self) private var model
    let exchange: Exchange
    let now: Date
    let theme: AppTheme
    @State private var isTargeted = false

    var body: some View {
        let lang = model.lang
        let status = MarketTime.getCurrentStatus(exchange, now: now)
        let progress = MarketTime.getSessionProgress(exchange, now: now)
        let change = MarketTime.getNextChange(exchange, now: now)
        let local = MarketTime.toLocalTime(now, timezone: exchange.timezone)
        let style = phaseStyle(status.phase, isDark: theme.isDark)
        let info = infoParts(change: change, status: status, phase: status.phase, lang: lang)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(theme.textTertiary)
                    .frame(width: 20, height: 24, alignment: .leading)
                    .accessibilityHidden(true)
                Text(exchange.flag)
                    .font(.system(size: 22))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(I18n.exName(exchange, lang))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .minimumScaleFactor(0.85)
                    Text("\(exchange.id) · \(I18n.exTz(exchange, lang))")
                        .font(.system(size: 11, weight: .medium))
                        .tracking(0.4)
                        .foregroundStyle(theme.textTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                badge(phase: status.phase, style: style, lang: lang)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                infoText(info, theme: theme)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Text("\(I18n.exTz(exchange, lang)) \(I18n.timeFmt(local.hours, local.minutes))")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.textTertiary)
                    .lineLimit(1)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(theme.progressTrack)
                    Capsule()
                        .fill(LinearGradient(colors: style.barColors, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(progress > 0 ? 3 : 0, proxy.size.width * CGFloat(progress)))
                }
            }
            .frame(height: 3)
            .animation(.easeInOut(duration: 0.6), value: progress)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .opacity(status.phase == .closed ? (theme.isDark ? 0.64 : 0.76) : 1)
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(theme.accent.opacity(0.8), lineWidth: 1.5)
            }
        }
        .draggable(exchange.id)
        .dropDestination(for: String.self) { items, _ in
            guard let dragged = items.first else { return false }
            withAnimation(.snappy(duration: 0.32)) {
                model.moveExchange(dragged, onto: exchange.id)
            }
            return true
        } isTargeted: { targeted in
            isTargeted = targeted
        }
        .accessibilityElement(children: .combine)
    }

    private func badge(phase: Phase, style: PhaseStyle, lang: Lang) -> some View {
        Text(I18n.t(lang, "phase.\(phase.rawValue)"))
            .font(.system(size: 10, weight: .bold))
            .tracking(0.5)
            .foregroundStyle(style.color)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(style.badgeFill))
            .overlay(Capsule().stroke(style.badgeStroke, lineWidth: 1))
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
    }

    private func infoParts(change: NextChange, status: MarketStatus, phase: Phase, lang: Lang) -> (String, String?) {
        guard let minutes = change.minutesLeft else {
            return (I18n.t(lang, "calendarPending"), nil)
        }
        let duration = MarketTime.formatDuration(minutes)
        if phase == .closed {
            let reason: String
            if status.reason == "weekend" || status.reason == "holiday" {
                reason = status.reason ?? "after-hours"
            } else {
                reason = "after-hours"
            }
            return ("\(I18n.t(lang, "closedReason.\(reason)")) · \(I18n.t(lang, "toOpen")) ", duration)
        }
        if phase == .lunch {
            return ("\(I18n.t(lang, "lunchLabel")) ", duration)
        }
        let actionKey = (phase == .pre || phase == .auction) ? "toOpen" : "toClose"
        return ("\(I18n.t(lang, actionKey)) ", duration)
    }

    @ViewBuilder
    private func infoText(_ parts: (String, String?), theme: AppTheme) -> some View {
        if let duration = parts.1 {
            Text("\(Text(parts.0).foregroundStyle(theme.textSecondary))\(Text(duration).foregroundStyle(theme.textPrimary).fontWeight(.semibold))")
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.25), value: duration)
        } else {
            Text(parts.0)
                .foregroundStyle(theme.textSecondary)
        }
    }
}

// MARK: - Empty state

private struct EmptyMarketsCard: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "eye.slash")
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(theme.textSecondary)
            Text(model.t("emptyMarketsTitle"))
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Text(model.t("emptyMarketsBody"))
                .font(.system(size: 14))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.center)
            Button {
                model.openSettings()
            } label: {
                Text(model.t("emptyMarketsAction"))
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 6)
            }
            .buttonStyle(.glassProminent)
            .tint(theme.accent)
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .glassCard()
    }
}
