import SwiftUI
import TradingClockCore

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

struct ThemeEllipse {
    let color: Color
    let center: UnitPoint
    let radiusFactor: CGFloat
}

struct ThemeBlob {
    let color: Color
    let size: CGFloat
    let x: CGFloat
    let y: CGFloat
}

/// The six extension themes, adapted for native rendering: the background
/// palette drives the ambient gradient behind real Liquid Glass materials, and
/// `isDark` selects the system appearance so native glass and labels match.
struct AppTheme: Identifiable, Equatable {
    let id: String
    let nameKey: String
    let emoji: String
    let isDark: Bool
    let base: Color
    let ellipses: [ThemeEllipse]
    let blobs: [ThemeBlob]
    let accent: Color
    let onAccent: Color
    let clockColors: [Color]
    let swatch: [Color]
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
    let sectionTitle: Color
    let progressTrack: Color
    let divider: Color
    let chipFill: Color

    static func == (lhs: AppTheme, rhs: AppTheme) -> Bool { lhs.id == rhs.id }

    static func resolve(_ stored: String?) -> AppTheme {
        all.first { $0.id == stored } ?? .dark
    }

    static let all: [AppTheme] = [.dark, .light, .pink, .forest, .glacier, .mocha]

    // ── Deep Space ───────────────────────────────────────────────────────────
    static let dark = AppTheme(
        id: "dark", nameKey: "themeDark", emoji: "🌙", isDark: true,
        base: Color(hex: 0x060612),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0x1A0A3A), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0x0A1A3A), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
            ThemeEllipse(color: Color(hex: 0x0D1F3A), center: UnitPoint(x: 0.5, y: 0.5), radiusFactor: 0.55),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0x6366F1, opacity: 0.18), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0x22C55E, opacity: 0.12), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0xF97316, opacity: 0.10), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0x8B5CF6, opacity: 0.14), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0x818CF8),
        onAccent: .white,
        clockColors: [Color(hex: 0xE0E8FF), Color(hex: 0xA5B4FC), Color(hex: 0x818CF8)],
        swatch: [Color(hex: 0x6366F1), Color(hex: 0x8B5CF6), Color(hex: 0x22C55E)],
        textPrimary: Color(hex: 0xF0F4FF),
        textSecondary: Color(hex: 0xB4BEFF, opacity: 0.64),
        textTertiary: Color(hex: 0xB4BEFF, opacity: 0.42),
        sectionTitle: Color(hex: 0xA5B4FC, opacity: 0.78),
        progressTrack: Color.white.opacity(0.08),
        divider: Color.white.opacity(0.08),
        chipFill: Color.white.opacity(0.07)
    )

    // ── Amber Dawn ───────────────────────────────────────────────────────────
    static let light = AppTheme(
        id: "light", nameKey: "themeLight", emoji: "🌅", isDark: false,
        base: Color(hex: 0xFAF7F2),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0xF0E8D8), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0xF5EDE0), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0xC96442, opacity: 0.10), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0x22C55E, opacity: 0.07), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0xD97757, opacity: 0.08), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0xB4783C, opacity: 0.08), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0xC96442),
        onAccent: .white,
        clockColors: [Color(hex: 0x7C3A1E), Color(hex: 0xC96442), Color(hex: 0xE8845A)],
        swatch: [Color(hex: 0xC96442), Color(hex: 0xE8845A), Color(hex: 0x22C55E)],
        textPrimary: Color(hex: 0x2D2016),
        textSecondary: Color(hex: 0x644628, opacity: 0.70),
        textTertiary: Color(hex: 0x644628, opacity: 0.50),
        sectionTitle: Color(hex: 0x644628, opacity: 0.62),
        progressTrack: Color(hex: 0x644628, opacity: 0.10),
        divider: Color(hex: 0x644628, opacity: 0.10),
        chipFill: Color(hex: 0x644628, opacity: 0.06)
    )

    // ── Dusty Rose ───────────────────────────────────────────────────────────
    static let pink = AppTheme(
        id: "pink", nameKey: "themePink", emoji: "🌸", isDark: false,
        base: Color(hex: 0xF5EEF1),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0xEFE0E6), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0xF5EEF1), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0xB089A0, opacity: 0.14), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0x96728A, opacity: 0.10), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0xB089A0, opacity: 0.10), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0x8F6F86, opacity: 0.09), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0xA47C95),
        onAccent: .white,
        clockColors: [Color(hex: 0xE2C4D4), Color(hex: 0xB089A0), Color(hex: 0x8F6F86)],
        swatch: [Color(hex: 0xB089A0), Color(hex: 0x8F6F86), Color(hex: 0x22C55E)],
        textPrimary: Color(hex: 0x3F3441),
        textSecondary: Color(hex: 0x785F6E, opacity: 0.72),
        textTertiary: Color(hex: 0x785F6E, opacity: 0.52),
        sectionTitle: Color(hex: 0x8F6F86, opacity: 0.90),
        progressTrack: Color(hex: 0xB089A0, opacity: 0.18),
        divider: Color(hex: 0xB089A0, opacity: 0.16),
        chipFill: Color(hex: 0xB089A0, opacity: 0.10)
    )

    // ── Forest Mist ──────────────────────────────────────────────────────────
    static let forest = AppTheme(
        id: "forest", nameKey: "themeForest", emoji: "🌲", isDark: false,
        base: Color(hex: 0xEEF1EA),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0xE2E8DC), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0xEEF1EA), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0x7D9477, opacity: 0.14), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0x5F7A5C, opacity: 0.10), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0x7D9477, opacity: 0.10), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0x5A6E58, opacity: 0.09), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0x6B8565),
        onAccent: .white,
        clockColors: [Color(hex: 0xD6DFCD), Color(hex: 0x7D9477), Color(hex: 0x5F7A5C)],
        swatch: [Color(hex: 0x7D9477), Color(hex: 0x5F7A5C), Color(hex: 0x22C55E)],
        textPrimary: Color(hex: 0x343B32),
        textSecondary: Color(hex: 0x5A6E58, opacity: 0.74),
        textTertiary: Color(hex: 0x5A6E58, opacity: 0.52),
        sectionTitle: Color(hex: 0x5F7A5C, opacity: 0.88),
        progressTrack: Color(hex: 0x7D9477, opacity: 0.18),
        divider: Color(hex: 0x7D9477, opacity: 0.16),
        chipFill: Color(hex: 0x7D9477, opacity: 0.10)
    )

    // ── Glacier Frost ────────────────────────────────────────────────────────
    static let glacier = AppTheme(
        id: "glacier", nameKey: "themeGlacier", emoji: "🧊", isDark: false,
        base: Color(hex: 0xEEF6FB),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0xD8ECF8), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0xEEF6FB), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0x0284C7, opacity: 0.14), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0x38BDF8, opacity: 0.12), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0x0EA5E9, opacity: 0.10), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0x06B6D4, opacity: 0.10), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0x0284C7),
        onAccent: .white,
        clockColors: [Color(hex: 0x0369A1), Color(hex: 0x0284C7), Color(hex: 0x38BDF8)],
        swatch: [Color(hex: 0x0284C7), Color(hex: 0x38BDF8), Color(hex: 0x06B6D4)],
        textPrimary: Color(hex: 0x0F2942),
        textSecondary: Color(hex: 0x0F2942, opacity: 0.68),
        textTertiary: Color(hex: 0x0F2942, opacity: 0.48),
        sectionTitle: Color(hex: 0x0369A1, opacity: 0.88),
        progressTrack: Color(hex: 0x0284C7, opacity: 0.16),
        divider: Color(hex: 0x0284C7, opacity: 0.15),
        chipFill: Color(hex: 0x0284C7, opacity: 0.08)
    )

    // ── Dark Mocha ───────────────────────────────────────────────────────────
    static let mocha = AppTheme(
        id: "mocha", nameKey: "themeMocha", emoji: "☕", isDark: true,
        base: Color(hex: 0x140F0C),
        ellipses: [
            ThemeEllipse(color: Color(hex: 0x241913), center: UnitPoint(x: 0.2, y: 0.1), radiusFactor: 0.75),
            ThemeEllipse(color: Color(hex: 0x17110E), center: UnitPoint(x: 0.8, y: 0.8), radiusFactor: 0.65),
            ThemeEllipse(color: Color(hex: 0x1F140E), center: UnitPoint(x: 0.5, y: 0.5), radiusFactor: 0.55),
        ],
        blobs: [
            ThemeBlob(color: Color(hex: 0xF59E0B, opacity: 0.15), size: 400, x: 0.15, y: 0.25),
            ThemeBlob(color: Color(hex: 0xD97706, opacity: 0.12), size: 300, x: 0.85, y: 0.15),
            ThemeBlob(color: Color(hex: 0xB45309, opacity: 0.10), size: 350, x: 0.70, y: 0.75),
            ThemeBlob(color: Color(hex: 0xFBBF24, opacity: 0.10), size: 250, x: 0.30, y: 0.80),
        ],
        accent: Color(hex: 0xF59E0B),
        onAccent: Color(hex: 0x1A120B),
        clockColors: [Color(hex: 0xFEF3C7), Color(hex: 0xF59E0B), Color(hex: 0xD97706)],
        swatch: [Color(hex: 0xF59E0B), Color(hex: 0xD97706), Color(hex: 0x22C55E)],
        textPrimary: Color(hex: 0xFBF5EE),
        textSecondary: Color(hex: 0xFBF5EE, opacity: 0.64),
        textTertiary: Color(hex: 0xFBF5EE, opacity: 0.42),
        sectionTitle: Color(hex: 0xF59E0B, opacity: 0.88),
        progressTrack: Color(hex: 0xF59E0B, opacity: 0.14),
        divider: Color(hex: 0xF59E0B, opacity: 0.12),
        chipFill: Color(hex: 0xF59E0B, opacity: 0.10)
    )
}

// MARK: - Phase colours

struct PhaseStyle {
    let color: Color
    let badgeFill: Color
    let badgeStroke: Color
    let barColors: [Color]
}

/// Badge / accent-line / progress-fill colours per trading phase, adapted for
/// dark and light glass so text stays legible on both.
func phaseStyle(_ phase: Phase, isDark: Bool) -> PhaseStyle {
    let green = Color(hex: 0x22C55E)
    let amber = Color(hex: 0xF59E0B)
    let orange = Color(hex: 0xF97316)
    let gray = Color(hex: 0x6B7280)
    let violet = Color(hex: 0x8B5CF6)
    let slate = Color(hex: 0x64748B)

    switch phase {
    case .open:
        return isDark
            ? PhaseStyle(color: Color(hex: 0x4ADE80), badgeFill: green.opacity(0.18), badgeStroke: green.opacity(0.32), barColors: [Color(hex: 0x16A34A), Color(hex: 0x4ADE80)])
            : PhaseStyle(color: Color(hex: 0x15803D), badgeFill: green.opacity(0.16), badgeStroke: green.opacity(0.36), barColors: [Color(hex: 0x16A34A), green])
    case .auction, .pre:
        return isDark
            ? PhaseStyle(color: Color(hex: 0xFBBF24), badgeFill: amber.opacity(0.18), badgeStroke: amber.opacity(0.32), barColors: [Color(hex: 0xD97706), Color(hex: 0xFBBF24)])
            : PhaseStyle(color: Color(hex: 0xB45309), badgeFill: amber.opacity(0.18), badgeStroke: amber.opacity(0.38), barColors: [Color(hex: 0xD97706), Color(hex: 0xFBBF24)])
    case .after:
        return isDark
            ? PhaseStyle(color: Color(hex: 0xFB923C), badgeFill: orange.opacity(0.18), badgeStroke: orange.opacity(0.32), barColors: [Color(hex: 0xEA580C), Color(hex: 0xFB923C)])
            : PhaseStyle(color: Color(hex: 0xC2410C), badgeFill: orange.opacity(0.16), badgeStroke: orange.opacity(0.34), barColors: [Color(hex: 0xEA580C), Color(hex: 0xFB923C)])
    case .lunch:
        return isDark
            ? PhaseStyle(color: Color(hex: 0x9CA3AF), badgeFill: gray.opacity(0.18), badgeStroke: gray.opacity(0.32), barColors: [gray, Color(hex: 0x9CA3AF)])
            : PhaseStyle(color: Color(hex: 0x4B5563), badgeFill: gray.opacity(0.14), badgeStroke: gray.opacity(0.30), barColors: [gray, Color(hex: 0x9CA3AF)])
    case .night:
        return isDark
            ? PhaseStyle(color: Color(hex: 0xA78BFA), badgeFill: violet.opacity(0.18), badgeStroke: violet.opacity(0.32), barColors: [Color(hex: 0x7C3AED), Color(hex: 0xA78BFA)])
            : PhaseStyle(color: Color(hex: 0x6D28D9), badgeFill: violet.opacity(0.14), badgeStroke: violet.opacity(0.32), barColors: [Color(hex: 0x7C3AED), Color(hex: 0xA78BFA)])
    case .closed:
        return isDark
            ? PhaseStyle(color: Color(hex: 0x94A3B8), badgeFill: Color(hex: 0x334155, opacity: 0.30), badgeStroke: Color(hex: 0x334155, opacity: 0.55), barColors: [Color(hex: 0x475569), Color(hex: 0x64748B)])
            : PhaseStyle(color: Color(hex: 0x475569), badgeFill: slate.opacity(0.12), badgeStroke: slate.opacity(0.26), barColors: [Color(hex: 0x94A3B8), slate])
    case .unknown:
        return isDark
            ? PhaseStyle(color: Color(hex: 0x9CA3AF), badgeFill: gray.opacity(0.18), badgeStroke: gray.opacity(0.32), barColors: [gray, Color(hex: 0x9CA3AF)])
            : PhaseStyle(color: Color(hex: 0x4B5563), badgeFill: gray.opacity(0.14), badgeStroke: gray.opacity(0.30), barColors: [gray, Color(hex: 0x9CA3AF)])
    }
}
