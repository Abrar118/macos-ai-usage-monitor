import CoreGraphics
import Foundation

public enum NotchPlacement: String, CaseIterable, Sendable {
    case auto
    case left
    case right
    case full
    case wrap

    public var displayName: String {
        switch self {
        case .auto: return "Auto (Split Notch)"
        case .left: return "Left Half of Notch"
        case .right: return "Right Half of Notch"
        case .full: return "Full Notch Width"
        case .wrap: return "Side Wings (Wrap Notch)"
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

    public static func collapsedFrame(
        geometry: NotchGeometry,
        placement: NotchPlacement,
        leftWidth: CGFloat,
        rightWidth: CGFloat,
        concaveShoulder: CGFloat = 8,
        seamOverlap: CGFloat = 14,
        chinHeight: CGFloat = 24,
        topOverlap: CGFloat = 8,
        scaleMargin: CGFloat = 6
    ) -> CGRect {
        let effective = placement == .auto ? .full : placement
        let leftHalf = floor(geometry.notchRect.width / 2)
        let rightHalf = geometry.notchRect.width - leftHalf
        let chinTotalH = topOverlap + chinHeight

        switch effective {
        case .left:
            return CGRect(
                x: geometry.notchRect.minX - scaleMargin,
                y: geometry.notchRect.minY - chinHeight - scaleMargin,
                width: leftHalf + scaleMargin,
                height: chinTotalH + scaleMargin
            )

        case .right:
            return CGRect(
                x: geometry.notchRect.minX + leftHalf,
                y: geometry.notchRect.minY - chinHeight - scaleMargin,
                width: rightHalf + scaleMargin,
                height: chinTotalH + scaleMargin
            )

        case .full, .auto:
            return CGRect(
                x: geometry.notchRect.minX - scaleMargin,
                y: geometry.notchRect.minY - chinHeight - scaleMargin,
                width: geometry.notchRect.width + scaleMargin * 2,
                height: chinTotalH + scaleMargin
            )

        case .wrap:
            let l = max(44, leftWidth)
            let r = max(44, rightWidth)
            let width = concaveShoulder + l + geometry.notchRect.width + r + concaveShoulder + scaleMargin * 2
            let x = geometry.notchRect.minX - l - concaveShoulder - scaleMargin
            let height = geometry.notchRect.height + scaleMargin
            let y = geometry.screenFrame.maxY - height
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
