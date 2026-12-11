// Bridge between AppKit geometry and the Faber engine.
//
// The engine (core/src/*.fab) is compiled by `faber build --target swift`
// into build/gen/TesseraCore.swift. Each Faber module becomes a Swift
// namespace named after its file: Geometry, Layouts, Hotkeys, Actions.

import CoreGraphics

enum Engine {
    static func faber(_ r: CGRect) -> Geometry.Rect {
        Geometry.rect(Double(r.origin.x), Double(r.origin.y), Double(r.width), Double(r.height))
    }

    static func cg(_ r: Geometry.Rect) -> CGRect {
        CGRect(x: r.x, y: r.y, width: r.w, height: r.h).integral
    }

    /// The action catalogue, in display order.
    static let actions: [Actions.Action] = Actions.actions()

    /// Group names, in display order.
    static let groups: [String] = Actions.groups()

    static func action(_ id: String) -> Actions.Action? {
        Actions.find_action(id)
    }

    static func snap(_ id: String, area: CGRect, window: CGRect, gap: Double) -> CGRect {
        cg(Layouts.snap(id, faber(area), faber(window), gap))
    }

    static func tile(_ layout: String, area: CGRect, count: Int, gap: Double, mainRatio: Double) -> [CGRect] {
        Layouts.tile(layout, faber(area), count, gap, mainRatio).map(cg)
    }

    static func translate(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect {
        cg(Geometry.translate(faber(window), faber(from), faber(to)))
    }
}
