import AppKit
import SwiftUI
import AIUsageCore

enum Theme {
    static let claudeAccent = Color(red: 0.878, green: 0.478, blue: 0.373) // #E07A5F
    static let agyAccent = Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA

    static let okColor = Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
    static let warnColor = Color(red: 0.984, green: 0.749, blue: 0.141) // #FBBF24
    static let critColor = Color(red: 0.973, green: 0.443, blue: 0.443) // #F87171
    static let mutedColor = Color(red: 0.580, green: 0.639, blue: 0.722) // #94A3B8

    static func claudeAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? claudeAccent : Color(red: 0.788, green: 0.337, blue: 0.235)
    }

    static func claudeBadgeText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.957, green: 0.635, blue: 0.549) : Color(red: 0.702, green: 0.259, blue: 0.161)
    }

    static func agyAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? agyAccent : Color(red: 0.145, green: 0.388, blue: 0.922)
    }

    static func agyBadgeText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.576, green: 0.773, blue: 0.992) : Color(red: 0.114, green: 0.306, blue: 0.847)
    }

    static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.065) : Color.white.opacity(0.58)
    }

    static func cardBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)
    }

    static func cardHighlight(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.22) : Color.white.opacity(0.88)
    }

    static func chipFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.085) : Color.black.opacity(0.055)
    }

    static func chipHoverFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)
    }

    static func trackFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
    }

    static func paceMarker(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.65) : Color.black.opacity(0.50)
    }

    static func errorText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.988, green: 0.647, blue: 0.647) : Color(red: 0.720, green: 0.140, blue: 0.140)
    }

    static func color(for severity: Severity, in scheme: ColorScheme = .dark) -> Color {
        switch severity {
        case .ok:
            return scheme == .dark ? okColor : Color(red: 0.020, green: 0.588, blue: 0.412)
        case .warn:
            return scheme == .dark ? warnColor : Color(red: 0.851, green: 0.467, blue: 0.024)
        case .crit:
            return scheme == .dark ? critColor : Color(red: 0.863, green: 0.149, blue: 0.149)
        case .muted:
            return scheme == .dark ? mutedColor : Color(red: 0.392, green: 0.455, blue: 0.545)
        }
    }
}

struct GlassBlurView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct VorssaintButtonStyle: ButtonStyle {
    var hoverScale: CGFloat = 1.022
    var cornerRadius: CGFloat = 7
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(Color.primary.opacity(hovering ? 0.07 : 0.0))
                    .allowsHitTesting(false)
            )
            .scaleEffect(configuration.isPressed ? 0.965 : (hovering ? hoverScale : 1.0))
            .opacity(configuration.isPressed ? 0.84 : 1.0)
            .animation(.spring(response: 0.28, dampingFraction: 0.70), value: hovering)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}
