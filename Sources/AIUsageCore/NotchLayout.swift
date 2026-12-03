import CoreGraphics
import Foundation

public enum NotchPlacement: String, CaseIterable, Sendable {
    case auto
    case left
    case right
    case full

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Share Notch)"
        case .left: return "Left of Notch"
        case .right: return "Right of Notch"
        case .full: return "Both Sides of Notch"
        }
    }
}

public struct NotchGeometry: Equatable, Sendable {
    public let screenFrame: CGRect
    public let notchRect: CGRect

    public init(screenFrame: CGRect, notchRect: CGRect) {
        self.screenFrame = screenFrame
        self.notchRect = notchRect
    }
}

public enum NotchLayoutCalculator {
    public static func resolveEffectivePlacement(
        preference: NotchPlacement,
        peerRunning: Bool,
        defaultPairedSide: NotchPlacement
    ) -> NotchPlacement {
        guard preference == .auto else { return preference }
        return peerRunning ? defaultPairedSide : .full
    }

    /// Island (collapsed or expanded): exactly notch-height, flush with the top of the screen (never
    /// below the notch). Spills sideways into the menu bar by the measured wing widths.
    /// `.left` / `.right` own one half of the notch plus one wing so two apps can share it.
    public static func islandFrame(
        geometry: NotchGeometry,
        placement: NotchPlacement,
        leftWidth: CGFloat,
        rightWidth: CGFloat,
        minWing: CGFloat = 44
    ) -> CGRect {
        let notch = geometry.notchRect
        let leftHalf = floor(notch.width / 2)
        let rightHalf = notch.width - leftHalf
        let l = max(minWing, leftWidth)
        let r = max(minWing, rightWidth)
        let y = geometry.screenFrame.maxY - notch.height

        switch placement {
        case .left:
            return CGRect(x: notch.minX - l, y: y, width: l + leftHalf, height: notch.height)
        case .right:
            return CGRect(x: notch.minX + leftHalf, y: y, width: rightHalf + r, height: notch.height)
        case .full, .auto:
            return CGRect(x: notch.minX - l, y: y, width: l + notch.width + r, height: notch.height)
        }
    }

    public static func expandedFrame(
        geometry: NotchGeometry,
        contentWidth: CGFloat,
        contentHeight: CGFloat,
        shadowMargin: CGFloat = 16
    ) -> CGRect {
        let width = contentWidth + shadowMargin * 2
        let maxAllowedHeight = max(geometry.notchRect.height + 80, geometry.screenFrame.height - 60)
        let height = min(maxAllowedHeight, geometry.notchRect.height + contentHeight + shadowMargin)
        let rawX = round(geometry.notchRect.midX - width / 2)
        let clampedX = max(geometry.screenFrame.minX, min(geometry.screenFrame.maxX - width, rawX))
        let y = geometry.screenFrame.maxY - height
        return CGRect(x: clampedX, y: y, width: width, height: height)
    }
}
