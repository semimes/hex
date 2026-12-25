import UIKit
import XCTest
@testable import HEX

/// The key pop-up and a held key's accents each draw in a bitmap the size of their bubble
/// (`CalloutCanvas`), where each drew in one the size of the keyboard: the same pixels in the
/// same place, and a small part of the memory.
@MainActor
final class CalloutCanvasTests: XCTestCase {
    /// An iPhone 17 Pro's keyboard, upright.
    private let keyboard = CGRect(x: 0, y: 0, width: 402, height: 253)

    /// The box, in points, of the pixels `draw` leaves at least `alpha` opaque in a 3x bitmap
    /// of `size`; nil when it leaves none.
    private func inkBounds(_ size: CGSize, alpha: UInt8, _ draw: (CGContext) -> Void) throws -> CGRect? {
        let width = Int(size.width * 3)
        let height = Int(size.height * 3)
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        // UIKit's coordinates: the origin at the top left, in points.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 3, y: -3)
        draw(context)
        let pixels = try XCTUnwrap(context.data).bindMemory(to: UInt8.self, capacity: width * height * 4)
        var minX = width, minY = height, maxX = -1, maxY = -1
        for y in 0..<height {
            for x in 0..<width where pixels[(y * width + x) * 4 + 3] >= alpha {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX >= 0 else { return nil }
        return CGRect(x: CGFloat(minX) / 3, y: CGFloat(minY) / 3, width: CGFloat(maxX - minX + 1) / 3, height: CGFloat(maxY - minY + 1) / 3)
    }

    private func assertDrawn(_ drawn: CGRect, at expected: CGRect, _ what: String, line: UInt = #line) {
        for (a, b, edge) in [(drawn.minX, expected.minX, "left"), (drawn.maxX, expected.maxX, "right"),
                             (drawn.minY, expected.minY, "top"), (drawn.maxY, expected.maxY, "bottom")] {
            XCTAssertEqual(a, b, accuracy: 0.7, "\(what): \(edge) edge \(drawn) vs \(expected)", line: line)
        }
    }

    // MARK: - Where the canvas goes

    /// The bubble and its shadow's reach, with the edges moved out to whole pixels, so the
    /// bubble keeps its place on the pixel grid.
    func testTheCanvasCoversTheBubbleAndItsShadowOnWholePixels() {
        let bubble = CGRect(x: 100.2, y: 60.5, width: 57.3, height: 65)
        let frame = CalloutCanvas.frame(around: bubble, reach: 13, in: keyboard, scale: 3)
        // Left 87.2 pt is pixel 261.6, so 261; right 170.5 pt is 511.5, so 512.
        XCTAssertEqual(frame.minX, 261.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(frame.maxX, 512.0 / 3, accuracy: 1e-9)
        // Top 47.5 pt is pixel 142.5, so 142; bottom 138.5 pt is 415.5, so 416.
        XCTAssertEqual(frame.minY, 142.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(frame.maxY, 416.0 / 3, accuracy: 1e-9)
        XCTAssertTrue(frame.contains(bubble.insetBy(dx: -13, dy: -13)))

        // At 1x the same bubble's edges go out to whole points.
        let coarse = CalloutCanvas.frame(around: bubble, reach: 13, in: keyboard, scale: 1)
        XCTAssertEqual(coarse, CGRect(x: 87, y: 47, width: 84, height: 92))
        // A view not in a window yet may report no scale: whole points, never a division by zero.
        XCTAssertEqual(CalloutCanvas.frame(around: bubble, reach: 13, in: keyboard, scale: 0), coarse)
    }

    /// A callout drew nothing outside itself, and the canvas doesn't either: row 1's bubble
    /// starts at the keyboard's top, and an edge key's shadow stops at the side.
    func testTheCanvasStopsAtTheCalloutsEdges() {
        let corner = CalloutCanvas.frame(around: CGRect(x: 0, y: 0, width: 57, height: 50), reach: 13, in: keyboard, scale: 2)
        XCTAssertEqual(corner, CGRect(x: 0, y: 0, width: 70, height: 63))
        let far = CalloutCanvas.frame(around: CGRect(x: 345, y: 200, width: 57, height: 50), reach: 13, in: keyboard, scale: 2)
        XCTAssertEqual(far, CGRect(x: 332, y: 187, width: 70, height: 66))
    }

    func testThereIsNoCanvasOutsideTheCalloutOrBeforeItIsLaidOut() {
        XCTAssertEqual(CalloutCanvas.frame(around: CGRect(x: 500, y: 300, width: 50, height: 50), reach: 13, in: keyboard, scale: 3), .zero)
        XCTAssertEqual(CalloutCanvas.frame(around: CGRect(x: 100, y: 60, width: 57, height: 65), reach: 13, in: .zero, scale: 3), .zero)
    }

    func testAShadowReachesTwiceItsBlurAndItsOffset() {
        XCTAssertEqual(CalloutCanvas.shadowReach(blur: 6, offset: CGSize(width: 0, height: 1)), 13)
        XCTAssertEqual(CalloutCanvas.shadowReach(blur: 10, offset: CGSize(width: -4, height: 3)), 24)
        XCTAssertEqual(CalloutCanvas.shadowReach(blur: 0, offset: .zero), 0)
    }

    // MARK: - The key pop-up

    /// Nothing is drawn, or kept, until a key is pressed; a pressed key's bubble is drawn
    /// where the layout puts it, in under a tenth of the keyboard-sized bitmap; and it goes
    /// with the finger.
    func testTheKeyPopUpIsDrawnWhereItWasInATenthOfTheBitmap() throws {
        let layout = KeyboardLayout(width: keyboard.width)
        let key = try XCTUnwrap(layout.key(.character("g")))
        let balloon = try XCTUnwrap(layout.balloon(for: key))
        let callout = KeyCalloutView(frame: keyboard)
        callout.layoutIfNeeded()
        XCTAssertEqual(callout.canvasFrame, .zero)
        let untouched = try inkBounds(keyboard.size, alpha: 1) { callout.layer.render(in: $0) }
        XCTAssertNil(untouched, "nothing drawn before a key is pressed")

        callout.show(balloon, label: "g")
        let reach = CalloutCanvas.shadowReach(blur: KeyCalloutView.shadowBlur, offset: KeyCalloutView.shadowOffset)
        let needed = balloon.bubble.insetBy(dx: -reach, dy: -reach).intersection(keyboard)
        XCTAssertTrue(callout.canvasFrame.contains(needed), "the bubble and all of its shadow: \(callout.canvasFrame) vs \(needed)")
        // The bubble is opaque and its shadow at most a tenth: the opaque pixels are the bubble's.
        let drawn = try XCTUnwrap(inkBounds(keyboard.size, alpha: 200) { callout.layer.render(in: $0) })
        assertDrawn(drawn, at: balloon.bubble, "g's pop-up")

        let whole = CalloutCanvas.bitmapBytes(keyboard.size, scale: 3)
        XCTAssertEqual(whole, 3_661_416, "1206 x 759 pixels, 4 bytes each: what the pop-up's view held from the first frame")
        XCTAssertLessThan(CalloutCanvas.bitmapBytes(callout.canvasFrame.size, scale: 3), whole / 10)

        // An edge key's bubble is pushed in, and row 1's shortened: both still drawn in place.
        for letter in ["q", "p"] {
            let edgeKey = try XCTUnwrap(layout.key(.character(letter)))
            let edge = try XCTUnwrap(layout.balloon(for: edgeKey))
            callout.show(edge, label: letter)
            let drawn = try XCTUnwrap(inkBounds(keyboard.size, alpha: 200) { callout.layer.render(in: $0) })
            assertDrawn(drawn, at: edge.bubble, "\(letter)'s pop-up")
        }

        callout.show(nil, label: "")
        XCTAssertEqual(callout.canvasFrame, .zero)
        let lifted = try inkBounds(keyboard.size, alpha: 1) { callout.layer.render(in: $0) }
        XCTAssertNil(lifted, "gone with the finger")
    }

    /// A custom layout's key can carry a label far wider than its bubble, and nothing clips a
    /// label to its bubble: the canvas reaches as far as the label at its full size. How large
    /// the label is drawn is the pop-up's business; the canvas only has to hold all of it.
    func testTheCanvasNeverCutsALabelWiderThanItsBubble() throws {
        let layout = KeyboardLayout(width: keyboard.width)
        let key = try XCTUnwrap(layout.key(.character("g")))
        let balloon = try XCTUnwrap(layout.balloon(for: key))
        let label = "WWWWWW"
        let style = KeyCalloutView.letterStyle
        let size = (label as NSString).size(withAttributes: [.font: style.font])
        XCTAssertGreaterThan(size.width, balloon.bubble.width + 60, "the label must reach past the bubble's shadow")
        let text = CGRect(
            x: balloon.bubble.midX - size.width / 2, y: balloon.bubble.midY - size.height / 2 + style.yOffset,
            width: size.width, height: size.height
        )
        XCTAssertTrue(keyboard.contains(text), "and stay on the keyboard, so only the canvas could cut it")

        let callout = KeyCalloutView(frame: keyboard)
        callout.show(balloon, label: label)
        XCTAssertTrue(callout.canvasFrame.contains(text), "\(callout.canvasFrame) vs \(text)")
        let drawn = try XCTUnwrap(inkBounds(keyboard.size, alpha: 200) { callout.layer.render(in: $0) })
        XCTAssertGreaterThan(drawn.minX, callout.canvasFrame.minX + 1, "the ink stops inside the canvas, not at its edge")
        XCTAssertLessThan(drawn.maxX, callout.canvasFrame.maxX - 1)
    }

    /// The keyboard resized under a held key (turned, or the emoji search's lift): the canvas
    /// follows the callout's new bounds.
    func testTheCanvasFollowsTheCalloutWhenItIsResized() throws {
        let layout = KeyboardLayout(width: keyboard.width)
        let key = try XCTUnwrap(layout.key(.character("l")))
        let balloon = try XCTUnwrap(layout.balloon(for: key))
        let callout = KeyCalloutView(frame: keyboard)
        callout.show(balloon, label: "l")
        XCTAssertFalse(callout.canvasFrame.isEmpty)

        // Narrower than the bubble's place: nothing of it is inside, so nothing to draw.
        callout.frame = CGRect(x: 0, y: 0, width: balloon.bubble.minX - 40, height: keyboard.height)
        callout.layoutIfNeeded()
        XCTAssertEqual(callout.canvasFrame, .zero)

        callout.frame = keyboard
        callout.layoutIfNeeded()
        XCTAssertTrue(callout.canvasFrame.contains(balloon.bubble))
    }

    // MARK: - A held key's accents

    func testAHeldKeysAccentsAreDrawnWhereTheyWereAndTheCanvasGoesWhenTheyClose() throws {
        let layout = KeyboardLayout(width: keyboard.width)
        let key = try XCTUnwrap(layout.key(.character("e")))
        let menu = AccentMenu.build(for: key.frame, rawOptions: ["e", "è", "é", "ê", "ë"], in: layout.width)
        let callout = AccentCalloutView(frame: keyboard)
        callout.isHidden = true
        callout.layoutIfNeeded()
        XCTAssertEqual(callout.canvasFrame, .zero)

        callout.show(menu)
        XCTAssertFalse(callout.isHidden)
        let reach = CalloutCanvas.shadowReach(blur: AccentCalloutView.shadowBlur, offset: AccentCalloutView.shadowOffset)
        let needed = menu.bubbleFrame.insetBy(dx: -reach, dy: -reach).intersection(keyboard)
        XCTAssertTrue(callout.canvasFrame.contains(needed), "the pill and all of its shadow: \(callout.canvasFrame) vs \(needed)")
        let drawn = try XCTUnwrap(inkBounds(keyboard.size, alpha: 200) { callout.layer.render(in: $0) })
        assertDrawn(drawn, at: menu.bubbleFrame, "e's accents")
        XCTAssertLessThan(
            CalloutCanvas.bitmapBytes(callout.canvasFrame.size, scale: 3), CalloutCanvas.bitmapBytes(keyboard.size, scale: 3) / 4,
            "five accents, a quarter of the keyboard-sized bitmap at most"
        )

        // The finger slid to another accent: the same canvas, drawn again.
        var slid = menu
        slid.selectedIndex = (menu.selectedIndex + 1) % menu.options.count
        let before = callout.canvasFrame
        callout.show(slid)
        XCTAssertEqual(callout.canvasFrame, before)

        callout.show(nil)
        XCTAssertTrue(callout.isHidden)
        XCTAssertEqual(callout.canvasFrame, .zero)
    }

    /// A custom layout's alternate can be 12 characters, wider than its cell and, at the
    /// menu's outer end, than the pill, and nothing clips an option to its cell: the canvas
    /// reaches as far as the option at its full size.
    func testTheCanvasNeverCutsAnOptionWiderThanItsCell() throws {
        let layout = KeyboardLayout(width: keyboard.width)
        let key = try XCTUnwrap(layout.key(.character("e")))
        let long = "mmmmmmmmmmmm"
        let menu = AccentMenu.build(for: key.frame, rawOptions: ["e", "é", long], in: layout.width)
        let cell = menu.cellFrames[try XCTUnwrap(menu.options.firstIndex(of: long))]
        let size = (long as NSString).size(withAttributes: [.font: AccentCalloutView.font])
        let text = CGRect(x: cell.midX - size.width / 2, y: cell.midY - size.height / 2, width: size.width, height: size.height)
        XCTAssertGreaterThan(text.maxX, menu.bubbleFrame.maxX + 30, "the option must reach past the pill's shadow")
        XCTAssertLessThan(text.maxX, keyboard.maxX, "and stay on the keyboard, so only the canvas could cut it")

        let callout = AccentCalloutView(frame: keyboard)
        callout.show(menu)
        XCTAssertTrue(callout.canvasFrame.contains(text.intersection(keyboard)), "\(callout.canvasFrame) vs \(text)")
        let drawn = try XCTUnwrap(inkBounds(keyboard.size, alpha: 200) { callout.layer.render(in: $0) })
        XCTAssertLessThan(drawn.maxX, callout.canvasFrame.maxX - 1, "the ink stops inside the canvas, not at its edge")
    }

    /// The emoji panel's skin tones use the same view with cells of their own and a wider shadow.
    func testTheSkinTonePickersCanvasCoversItsWiderShadow() {
        let cell = CGRect(x: 180, y: 140, width: 44, height: 44)
        let menu = AccentMenu.build(for: cell, rawOptions: ["👍", "👍🏻", "👍🏼", "👍🏽", "👍🏾", "👍🏿"], in: keyboard.width, cellWidth: 44)
        XCTAssertTrue(menu.fixedCells)
        let callout = AccentCalloutView(frame: keyboard)
        callout.show(menu)
        let reach = CalloutCanvas.shadowReach(blur: AccentCalloutView.fixedShadowBlur, offset: AccentCalloutView.fixedShadowOffset)
        XCTAssertEqual(reach, 23)
        let needed = menu.bubbleFrame.insetBy(dx: -reach, dy: -reach).intersection(keyboard)
        XCTAssertTrue(callout.canvasFrame.contains(needed), "\(callout.canvasFrame) vs \(needed)")
    }
}
