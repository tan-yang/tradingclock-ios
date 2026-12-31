import SwiftUI
import UIKit
import TradingClockCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let theme = model.theme
        ZStack {
            BackgroundView(theme: theme)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(model.t("tabSettings"))
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(theme.textPrimary)
                            .padding(.horizontal, 6)
                            .padding(.top, 10)

                        AppearanceSection(theme: theme)
                            .id("appearance")
                        MarketsSection(theme: theme)
                            .id("markets")
                        LanguageSection(theme: theme)
                            .id("language")
                        NotificationsSection(theme: theme)
                            .id("notifications")
                        AboutSection(theme: theme)
                            .id("about")
                        SupportSection(theme: theme)
                            .id("support")
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 36)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
                .task {
                    // Screenshot automation only: jump to a requested section.
                    guard let target = model.shotScrollTarget else { return }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    proxy.scrollTo(target, anchor: .top)
                }
            }
        }
    }
}

// MARK: - Appearance

private struct AppearanceSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: model.t("themeTitle"), color: theme.sectionTitle)

            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 12) {
                    pickerButton(systemName: "chevron.left", label: model.t("ariaPrevTheme")) {
                        model.cycleTheme(-1)
                    }

                    HStack(spacing: 8) {
                        Text(theme.emoji)
                            .font(.system(size: 17))
                            .accessibilityHidden(true)
                        Text(model.t(theme.nameKey))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .glassEffect(.regular, in: Capsule())

                    pickerButton(systemName: "chevron.right", label: model.t("ariaNextTheme")) {
                        model.cycleTheme(1)
                    }
                }
            }

            HStack(spacing: 2) {
                ForEach(AppTheme.all) { item in
                    Button {
                        model.selectTheme(item)
                    } label: {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: item.swatch,
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 22, height: 22)
                            .padding(3)
                            .overlay(
                                Circle().stroke(
                                    item.id == theme.id ? theme.accent : theme.textTertiary.opacity(0.4),
                                    lineWidth: item.id == theme.id ? 2 : 1
                                )
                            )
                            .frame(width: 40, height: 40)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(I18n.t(model.lang, item.nameKey)))
                    .accessibilityAddTraits(item.id == theme.id ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Text(model.t("themeRowLabel"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
            }
            .padding(.horizontal, 4)
        }
    }

    private func pickerButton(systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .frame(width: 46, height: 46)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .glassEffect(.regular.interactive(), in: Circle())
    }
}

// MARK: - Visible markets

private struct MarketsSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme

    var body: some View {
        let lang = model.lang
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: model.t("settingsMarkets"), color: theme.sectionTitle)

            GlassEffectContainer(spacing: 8) {
                VStack(spacing: 0) {
                    ForEach(Array(exchanges.enumerated()), id: \.element.id) { index, exchange in
                        HStack(spacing: 12) {
                            Text(exchange.flag)
                                .font(.system(size: 20))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(I18n.exName(exchange, lang))
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(theme.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Text("\(exchange.id) · \(I18n.exTz(exchange, lang))")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(theme.textTertiary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Toggle(
                                "",
                                isOn: Binding(
                                    get: { model.settings.isVisible(exchange.id) },
                                    set: { model.setMarketVisible(exchange.id, visible: $0) }
                                )
                            )
                            .labelsHidden()
                            .tint(theme.accent)
                            .accessibilityLabel(Text(I18n.exName(exchange, lang)))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)

                        if index < exchanges.count - 1 {
                            Hairline(color: theme.divider)
                                .padding(.leading, 16)
                        }
                    }
                }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
            }

            coverageFootnote(lang: lang)
        }
    }

    @ViewBuilder
    private func coverageFootnote(lang: Lang) -> some View {
        let years = exchanges.compactMap { $0.calendarCoveredThrough }.map { String($0.prefix(4)) }
        if let year = years.min() {
            Text("\(I18n.t(lang, "calendarCoveredTo")) \(year)")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.textTertiary)
                .padding(.horizontal, 6)
        }
    }
}

// MARK: - Language

private struct LanguageSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: model.t("settingsLangTitle"), color: theme.sectionTitle)

            GlassEffectContainer(spacing: 6) {
                FlowLayout(spacing: 8) {
                    ForEach(I18n.allLangs, id: \.code) { info in
                        let selected = info.code == model.lang
                        Button {
                            model.setLanguage(info.code)
                        } label: {
                            Text(info.short)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(selected ? theme.onAccent : theme.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(height: 36)
                                .frame(minWidth: 48)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .glassEffect(chipGlass(selected: selected), in: Capsule())
                        .accessibilityLabel(Text(info.label))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 2)
            }
        }
    }

    private func chipGlass(selected: Bool) -> Glass {
        if selected {
            return .regular.tint(theme.accent).interactive()
        }
        return .regular.interactive()
    }
}

// MARK: - Notifications

private struct NotificationsSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        let lang = model.lang
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: model.t("notifyTitle"), color: theme.sectionTitle)

            VStack(alignment: .leading, spacing: 0) {
                if model.settings.shouldShowNotifyOnboarding {
                    onboardingCallout
                    Hairline(color: theme.divider)
                }

                if model.settings.notifyEnabled && model.notificationAuthorization == .denied {
                    deniedCallout
                    Hairline(color: theme.divider)
                }

                // Enable switch
                HStack(spacing: 12) {
                    Text(model.t("notifyEnable"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    Spacer(minLength: 8)
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { model.settings.notifyEnabled },
                            set: { newValue in
                                Task { await model.setNotifyEnabled(newValue) }
                            }
                        )
                    )
                    .labelsHidden()
                    .tint(theme.accent)
                    .accessibilityLabel(Text(model.t("notifyEnable")))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                Hairline(color: theme.divider)

                // Lead time
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(model.t("notifyMinutes"))
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(theme.textPrimary)
                        Spacer(minLength: 8)
                        Text("\(model.settings.notifyMinutes)")
                            .font(.system(size: 16, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(theme.textPrimary)
                        Text(model.t("notifyMinutesUnit"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(theme.textSecondary)
                    }
                    Slider(
                        value: Binding(
                            get: { Double(model.settings.notifyMinutes) },
                            set: { model.setNotifyMinutes(Int($0.rounded())) }
                        ),
                        in: 1...60,
                        step: 1,
                        onEditingChanged: { editing in
                            if !editing {
                                Task { await model.rescheduleNotifications() }
                            }
                        }
                    )
                    .tint(theme.accent)
                    .accessibilityLabel(Text(model.t("notifyMinutes")))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                Hairline(color: theme.divider)

                // Events
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.t("notifyEvents"))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(theme.textPrimary)
                    FlowLayout(spacing: 8) {
                        ForEach(MarketEventType.allCases, id: \.self) { event in
                            eventChip(event, lang: lang)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)

                Hairline(color: theme.divider)

                Text(model.t("notifyHint"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.textTertiary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
    }

    private var onboardingCallout: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("notifyOnboardTitle"))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
            Button {
                Task { await model.completeOnboarding() }
            } label: {
                Text(model.t("notifyOnboardBtn"))
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(theme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private var deniedCallout: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.t("notifyPermissionDenied"))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Text(model.t("notifyOpenSettings"))
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .tint(theme.accent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    private func eventChip(_ event: MarketEventType, lang: Lang) -> some View {
        let on = model.settings.notifyEvents.contains(event.rawValue)
        return Button {
            model.toggleEvent(event)
        } label: {
            HStack(spacing: 4) {
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(I18n.t(lang, "eventLabels.\(event.rawValue)"))
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(on ? theme.accent : theme.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(on ? theme.accent.opacity(theme.isDark ? 0.22 : 0.16) : theme.chipFill)
            )
            .overlay(
                Capsule().stroke(
                    on ? theme.accent.opacity(0.55) : theme.divider,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - About

private struct AboutSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme

    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(text: model.t("settingsAbout"), color: theme.sectionTitle)
            VStack(spacing: 0) {
                row(label: model.t("aboutApp"), value: model.t("aboutAppVal"))
                Hairline(color: theme.divider)
                row(label: model.t("aboutVer"), value: appVersion)
                Hairline(color: theme.divider)
                row(label: model.t("aboutTz"), value: TimeZone.current.identifier)
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        }
    }

    private func row(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(theme.textPrimary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(theme.textSecondary)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Support

private struct SupportSection: View {
    @Environment(AppModel.self) private var model
    let theme: AppTheme
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.snappy(duration: 0.3)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    SectionTitle(text: model.t("supportTitle"), color: theme.sectionTitle)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(theme.textTertiary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                        .padding(.trailing, 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(model.t("supportTitle")))

            if expanded {
                VStack(alignment: .leading, spacing: 12) {
                    Text(model.t("supportNote").replacingOccurrences(of: "<br>", with: "\n"))
                        .font(.system(size: 13, weight: .regular))
                        .lineSpacing(5)
                        .foregroundStyle(theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    supportLink(title: model.t("altKofi"), urlString: "https://ko-fi.com/P8P52326FP")
                    supportLink(title: model.t("altBmc"), urlString: "https://buymeacoffee.com/pedrito")
                    supportLink(title: model.t("altWebsite"), urlString: "https://www.380747.xyz")
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard()
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func supportLink(title: String, urlString: String) -> some View {
        if let url = URL(string: urlString) {
            Link(destination: url) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 12, weight: .bold))
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.accent)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(theme.accent.opacity(theme.isDark ? 0.14 : 0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(theme.accent.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }
}
