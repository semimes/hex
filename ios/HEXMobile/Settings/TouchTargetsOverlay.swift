import SwiftUI
import UIKit

/// Drawn over a preview's letters (`KeyboardPreview.showsTouchTargets`), from the keyboard's own
/// state rather than a model of it: a dot where Adaptive touch learned you hit each letter, with
/// a line from the key's middle, and, while Shift key targets moves the keys' tap areas, each
/// point where a tap now types the neighbouring letter, asked of `FullKeyboardEngine.personalKey`
/// point by point. Only Settings draws it; the keyboard never does.
@MainActor
final class TouchTargetsOverlay: UIView {
    private let engine: FullKeyboardEngine
    /// One sample per point: finer than a finger, and the strips are a few points wide.
    private static let step: CGFloat = 1

    init(engine: FullKeyboardEngine) {
        self.engine = engine
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isAccessibilityElement = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// What the last drawing showed, so a key press that changes nothing here draws nothing.
    private struct Drawn: Equatable {
        var layoutRevision: Int
        var layer: KeyboardLayer
        var hitOffsets: [Character: CGVector]
        var learned: [Character: CGVector]
        var size: CGSize
    }
    private var drawn: Drawn?

    /// Redraws when the keys, their page or what was learned changed.
    func refresh() {
        let now = Drawn(
            layoutRevision: engine.layoutRevision,
            layer: engine.layerState.layer,
            hitOffsets: engine.hitOffsets,
            learned: engine.adaptiveTouch?.offsets(for: engine.layout) ?? [:],
            size: bounds.size
        )
        guard now != drawn else { return }
        drawn = now
        setNeedsDisplay()
    }

    private static func letter(of key: KeyboardKey) -> Character? {
        guard !key.isNumberRow, let c = key.character, c.count == 1, let letter = c.first, letter.isLetter else { return nil }
        return letter
    }

    override func draw(_ rect: CGRect) {
        guard engine.layerState.layer == .letters, let context = UIGraphicsGetCurrentContext() else { return }
        let layout = engine.layout
        let letters = layout.keys.filter { Self.letter(of: $0) != nil }
        guard !letters.isEmpty else { return }
        let accent = UIColor(HexTheme.warmMic)

        // Shift key targets: where a tap types the letter next door.
        if !engine.hitOffsets.isEmpty {
            let area = letters.reduce(CGRect.null) { $0.union($1.hitFrame) }
            context.setFillColor(accent.withAlphaComponent(0.55).cgColor)
            var y = area.minY
            while y < area.maxY {
                var runStart: CGFloat?
                var x = area.minX
                while x <= area.maxX {
                    let point = CGPoint(x: x + Self.step / 2, y: y + Self.step / 2)
                    let moved = layout.hitTest(point).flatMap { stock in
                        Self.letter(of: stock) == nil ? nil : engine.personalKey(at: point, stock: stock)
                    } != nil
                    if moved, runStart == nil { runStart = x }
                    if !moved || x + Self.step > area.maxX, let start = runStart {
                        context.fill(CGRect(x: start, y: y, width: (moved ? x + Self.step : x) - start, height: Self.step))
                        runStart = nil
                    }
                    x += Self.step
                }
                y += Self.step
            }
        }

        // Adaptive touch: where you hit each letter, which autocorrect reads in place of its middle.
        let learned = engine.adaptiveTouch?.offsets(for: layout) ?? [:]
        let dot: CGFloat = 5
        context.setStrokeColor(accent.cgColor)
        context.setFillColor(accent.cgColor)
        context.setLineWidth(1.5)
        context.setLineCap(.round)
        for key in letters {
            guard let letter = Self.letter(of: key), let offset = learned[letter] else { continue }
            let middle = CGPoint(x: key.frame.midX, y: key.frame.midY)
            let hit = CGPoint(x: middle.x + offset.dx, y: middle.y + offset.dy)
            context.move(to: middle)
            context.addLine(to: hit)
            context.strokePath()
            context.fillEllipse(in: CGRect(x: hit.x - dot / 2, y: hit.y - dot / 2, width: dot, height: dot))
        }
    }
}
