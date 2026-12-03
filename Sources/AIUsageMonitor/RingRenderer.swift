import AppKit
import AIUsageCore

enum RingRenderer {
    private static func nsColor(for severity: Severity) -> NSColor {
        switch severity {
        case .ok: return NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0)
        case .warn: return NSColor(red: 0.984, green: 0.749, blue: 0.141, alpha: 1.0)
        case .crit: return NSColor(red: 0.973, green: 0.443, blue: 0.443, alpha: 1.0)
        case .muted: return NSColor(red: 0.580, green: 0.639, blue: 0.722, alpha: 0.75)
        }
    }

    static func ringImage(percent: Int, severity: Severity, size: CGFloat = 14) -> NSImage {
        let clamped = max(0, min(100, percent))
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let lineWidth: CGFloat = 2.2
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = max(2, min(rect.width, rect.height) / 2 - lineWidth / 2 - 0.5)

            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = lineWidth
            NSColor.white.withAlphaComponent(0.18).setStroke()
            track.stroke()

            if clamped > 0 {
                let startDeg: CGFloat = 90
                let sweepDeg = CGFloat(clamped) / 100.0 * 360.0
                let fill = NSBezierPath()
                fill.appendArc(
                    withCenter: center,
                    radius: radius,
                    startAngle: startDeg,
                    endAngle: startDeg - sweepDeg,
                    clockwise: true
                )
                fill.lineWidth = lineWidth
                fill.lineCapStyle = .round
                nsColor(for: severity).setStroke()
                fill.stroke()
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    static func claudeIcon(size: CGFloat = 13) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let color = NSColor(red: 0.878, green: 0.478, blue: 0.373, alpha: 1.0)
            color.setFill()
            let cx = rect.midX
            let cy = rect.midY
            let rayLen = rect.height * 0.86
            let rayW: CGFloat = 1.5

            for deg in stride(from: 0.0, to: 180.0, by: 30.0) {
                let ctx = NSGraphicsContext.current?.cgContext
                ctx?.saveGState()
                ctx?.translateBy(x: cx, y: cy)
                ctx?.rotate(by: CGFloat(deg * .pi / 180.0))
                let r = NSRect(x: -rayW / 2, y: -rayLen / 2, width: rayW, height: rayLen)
                NSBezierPath(roundedRect: r, xRadius: rayW / 2, yRadius: rayW / 2).fill()
                ctx?.restoreGState()
            }
            return true
        }
        img.isTemplate = false
        return img
    }

    static func agyIcon(size: CGFloat = 13) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let color = NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0)
            color.setFill()
            let w = rect.width
            let h = rect.height
            let cx = w * 0.48
            let cy = h * 0.48
            let outer = min(w, h) * 0.42
            let inner = outer * 0.34

            let path = NSBezierPath()
            path.move(to: NSPoint(x: cx, y: cy + outer))
            path.line(to: NSPoint(x: cx + inner, y: cy + inner))
            path.line(to: NSPoint(x: cx + outer, y: cy))
            path.line(to: NSPoint(x: cx + inner, y: cy - inner))
            path.line(to: NSPoint(x: cx, y: cy - outer))
            path.line(to: NSPoint(x: cx - inner, y: cy - inner))
            path.line(to: NSPoint(x: cx - outer, y: cy))
            path.line(to: NSPoint(x: cx - inner, y: cy + inner))
            path.close()
            path.fill()

            let dotR: CGFloat = 1.15
            let dotRect = NSRect(x: w * 0.80 - dotR, y: h * 0.80 - dotR, width: dotR * 2, height: dotR * 2)
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        img.isTemplate = false
        return img
    }

    static func dotImage(color: NSColor, size: CGFloat = 7) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        img.isTemplate = false
        return img
    }

    static func menuBarStatusIcon(severity: Severity, hasBusyAgents: Bool, size: CGFloat = 16) -> NSImage {
        let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let lineWidth: CGFloat = 1.9
            let center = NSPoint(x: rect.midX, y: rect.midY)
            let radius = min(rect.width, rect.height) / 2 - lineWidth / 2 - 1.0

            let ring = NSBezierPath()
            ring.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            ring.lineWidth = lineWidth
            nsColor(for: severity).setStroke()
            ring.stroke()

            let outer = radius * 0.62
            let inner = outer * 0.34
            let spark = NSBezierPath()
            spark.move(to: NSPoint(x: center.x, y: center.y + outer))
            spark.line(to: NSPoint(x: center.x + inner, y: center.y + inner))
            spark.line(to: NSPoint(x: center.x + outer, y: center.y))
            spark.line(to: NSPoint(x: center.x + inner, y: center.y - inner))
            spark.line(to: NSPoint(x: center.x, y: center.y - outer))
            spark.line(to: NSPoint(x: center.x - inner, y: center.y - inner))
            spark.line(to: NSPoint(x: center.x - outer, y: center.y))
            spark.line(to: NSPoint(x: center.x - inner, y: center.y + inner))
            spark.close()
            NSColor(red: 0.376, green: 0.647, blue: 0.980, alpha: 1.0).setFill()
            spark.fill()

            if hasBusyAgents {
                let dotSize: CGFloat = 4.5
                let dotRect = NSRect(
                    x: rect.maxX - dotSize - 0.3,
                    y: rect.maxY - dotSize - 0.3,
                    width: dotSize,
                    height: dotSize
                )
                NSColor(red: 0.204, green: 0.827, blue: 0.600, alpha: 1.0).setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}
