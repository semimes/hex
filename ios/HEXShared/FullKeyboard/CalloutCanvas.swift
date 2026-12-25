import UIKit

/// Where a callout's bubble is drawn (`KeyCalloutView`, `AccentCalloutView`): a bitmap only as
/// large as the bubble and its shadow.
///
/// A callout covers the whole keyboard, so its bubble can sit over any key. While the callout
/// drew the bubble itself, UIKit kept a bitmap of all of it, 4 bytes a pixel: 3.5 MB for an
/// iPhone 17 Pro's 402 x 253 pt keyboard at 3x, more with the number row, turned, or on an
/// iPad. The key pop-up's was there from the keyboard's first frame, and cleared and filled
/// again for every key pressed and let go; the accents' came with the first held key and
/// stayed. A callout now has no bitmap of its own. This view inside it is hidden until a
/// bubble shows, is placed around that bubble, and draws in the callout's coordinates, so
/// every pixel of the bubble lands where it did (about 0.3 MB for a key's pop-up).
@MainActor
final class CalloutCanvas: UIView {
    /// Draws the bubble, in the callout's coordinates.
    var draws: ((CGContext) -> Void)?
    /// Whether the bitmap is freed while nothing shows. For a bubble that shows rarely and can
    /// be wide (a row of accents); a key's pop-up keeps its small one between keys.
    var freesBitmapWhenHidden = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        contentMode = .redraw
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// Shows what `draws` draws in `rect` (the bubble, and any text that runs past it) and up to
    /// `reach` points around it (a shadow), both in `callout`'s coordinates; nil shows nothing.
    func show(_ rect: CGRect?, reach: CGFloat, in callout: UIView) {
        let placed = rect.map {
            Self.frame(around: $0, reach: reach, in: callout.bounds, scale: callout.traitCollection.displayScale)
        }
        guard let placed, !placed.isEmpty else {
            guard !isHidden else { return }
            isHidden = true
            if freesBitmapWhenHidden { layer.contents = nil }
            return
        }
        // Never animated: a pop-up shown while the keyboard animates a layout (the recording bar
        // coming or going) would slide over from the last key's place.
        if frame != placed { UIView.performWithoutAnimation { frame = placed } }
        isHidden = false
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.translateBy(x: -frame.minX, y: -frame.minY)
        draws?(context)
    }

    /// `rect` grown by `reach` on every side, cut to `bounds` as the callout's own bitmap was,
    /// with its edges moved out to whole pixels: the bubble keeps its place on the pixel grid,
    /// so it is drawn exactly as a bitmap of all of `bounds` drew it. Empty when none of it is
    /// inside `bounds`.
    nonisolated static func frame(around rect: CGRect, reach: CGFloat, in bounds: CGRect, scale: CGFloat) -> CGRect {
        let visible = rect.insetBy(dx: -reach, dy: -reach).intersection(bounds)
        guard !visible.isNull, visible.width > 0, visible.height > 0 else { return .zero }
        let scale = max(1, scale)
        let minX = (visible.minX * scale).rounded(.down) / scale
        let minY = (visible.minY * scale).rounded(.down) / scale
        let maxX = (visible.maxX * scale).rounded(.up) / scale
        let maxY = (visible.maxY * scale).rounded(.up) / scale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// How far a Core Graphics shadow can colour a pixel past the shape that casts it: twice its
    /// blur, and its offset. A callout's canvas reaches this far around its bubble.
    nonisolated static func shadowReach(blur: CGFloat, offset: CGSize) -> CGFloat {
        2 * blur + max(abs(offset.width), abs(offset.height))
    }

    /// The bytes UIKit keeps for a drawn view of `size` points at `scale`: 4 a pixel.
    nonisolated static func bitmapBytes(_ size: CGSize, scale: CGFloat) -> Int {
        Int((size.width * scale).rounded(.up)) * Int((size.height * scale).rounded(.up)) * 4
    }
}
