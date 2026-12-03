import SwiftUI
import AIUsageCore

enum Theme {
    static let claudeAccent = Color(red: 0.878, green: 0.478, blue: 0.373) // #E07A5F
    static let claudeBadgeText = Color(red: 0.957, green: 0.635, blue: 0.549)
    static let agyAccent = Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA
    static let agyBadgeText = Color(red: 0.576, green: 0.773, blue: 0.992)

    static let okColor = Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
    static let warnColor = Color(red: 0.984, green: 0.749, blue: 0.141) // #FBBF24
    static let critColor = Color(red: 0.973, green: 0.443, blue: 0.443) // #F87171
    static let mutedColor = Color(red: 0.580, green: 0.639, blue: 0.722) // #94A3B8

    static let cardFill = Color.white.opacity(0.055)
    static let cardBorder = Color.white.opacity(0.10)
    static let chipFill = Color.white.opacity(0.07)

    static func color(for severity: Severity) -> Color {
        switch severity {
        case .ok: return okColor
        case .warn: return warnColor
        case .crit: return critColor
        case .muted: return mutedColor
        }
    }
}
