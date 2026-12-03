import CoreGraphics
import Foundation

public enum NotchPlacement: String, CaseIterable, Sendable {
    case auto
    case left
    case right
    case wrap

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Coexist)"
        case .left: return "Left of Notch"
        case .right: return "Right of Notch"
        case .wrap: return "Wrap Both Sides"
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
        return peerRunning ? defaultPairedSide : .wrap
    }

    public static func collapsedFrame(
        geometry: NotchGeometry,
        placement: NotchPlacement,
        leftWidth: CGFloat,
        rightWidth: CGFloat,
        concaveShoulder: CGFloat = 8,
        seamOverlap: CGFloat = 14,
        extraHeight: CGFloat = 0,
        extraOuterWidth: CGFloat = 0
    ) -> CGRect {
        let effective = placement == .auto ? .wrap : placement
        let height = geometry.notchRect.height + extraHeight
        let y = geometry.screenFrame.maxY - height

        switch effective {
        case .left:
            let wing = max(60, leftWidth)
            let width = wing + concaveShoulder + seamOverlap + extraOuterWidth
            let x = geometry.notchRect.minX - (width - seamOverlap)
            return CGRect(x: x, y: y, width: width, height: height)

        case .right:
            let wing = max(60, rightWidth)
            let width = wing + concaveShoulder + seamOverlap + extraOuterWidth
            let x = geometry.notchRect.maxX - seamOverlap
            return CGRect(x: x, y: y, width: width, height: height)

        case .wrap, .auto:
            let l = max(44, leftWidth)
            let r = max(44, rightWidth)
            let width = concaveShoulder + l + geometry.notchRect.width + r + concaveShoulder + extraOuterWidth * 2
            let x = geometry.notchRect.minX - l - concaveShoulder - extraOuterWidth
            return CGRect(x: x, y: y, width: width, height: height)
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
