import AppKit
import CoreGraphics
import Foundation

/// Four small black bezel wedges — one per screen corner — drawn as vectors.
/// The curve is a circular quarter arc (single cubic Bézier, control handle
/// 0.5522847498·r), radius is fixed and configurable, no panel probing.
final class CornerOverlayView: NSView {
    var radius: CGFloat = 0
    var color: NSColor = .black

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext, radius > 1 else { return }
        context.setFillColor(color.cgColor)
        let bounds = self.bounds

        // Bottom-left wedge: region outside a quarter circle of radius r.
        let k = radius * 0.5522847498
        let wedge = CGMutablePath()
        wedge.move(to: CGPoint(x: 0, y: radius))
        wedge.addLine(to: CGPoint(x: 0, y: 0))
        wedge.addLine(to: CGPoint(x: radius, y: 0))
        wedge.addCurve(to: CGPoint(x: 0, y: radius),
                       control1: CGPoint(x: k, y: 0),
                       control2: CGPoint(x: 0, y: k))
        wedge.closeSubpath()

        context.addPath(wedge)
        var right = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: bounds.width, ty: 0)
        if let p = wedge.copy(using: &right) { context.addPath(p) }
        var top = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
        if let p = wedge.copy(using: &top) { context.addPath(p) }
        var topRight = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: bounds.width, ty: bounds.height)
        if let p = wedge.copy(using: &topRight) { context.addPath(p) }
        context.fillPath(using: .winding)
    }
}
