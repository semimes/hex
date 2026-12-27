import UIKit

/// Moves the app's cursor for Sidekick's Editing panel, and keeps what Select picks.
///
/// An app shares only the sentence or line around its cursor, some milliseconds after each move.
/// So every move goes over text just read, and waits for the app to answer before the next. Past
/// what the app shares there's a line break or the end of the text: a move of one goes over the
/// first and is ignored at the second.
@MainActor
final class TextEditingCursor {
    enum Move: Equatable {
        case left, right, up, down, wordLeft, wordRight, start, end
    }

    /// The range since Select was turned on; nil while it's off.
    private(set) var range: EditingRange?
    /// What the app shared as the panel's last move ended. Once it shares anything else, its cursor
    /// or text moved some other way, and the range may no longer be beside the cursor.
    private var rest: [String?] = []
    /// A move or an edit ended: the panel shows it.
    var onChange: (() -> Void)?

    private let target: KeyboardTextTarget
    private let adjust: (Int) -> Void
    /// The keyboard's width, for how the field wraps its lines (`TrackpadCursor.wrapWidth`).
    private let width: () -> CGFloat
    private var queue: [@MainActor () async -> Void] = []
    private var isRunning = false
    /// Start and End go on until the text ends, or something else is tapped.
    private var isStopped = false
    /// Where Up and Down began along their line, kept over shorter lines.
    private var column: CGFloat?
    /// The app counts an emoji as one, as Safari does, not as its UTF-16 units.
    private var countsCharacters = false

    /// How long the app has to answer a move. A text view takes about 10 ms.
    static let answerTimeout: TimeInterval = 0.15
    private static let poll: TimeInterval = 0.008

    /// `adjust` moves the app's cursor (`FullKeyboardEngine.trackpadMovedCursor(by:)`).
    init(target: KeyboardTextTarget, width: @escaping () -> CGFloat, adjust: @escaping (Int) -> Void) {
        self.target = target
        self.width = width
        self.adjust = adjust
    }

    // MARK: - One at a time

    /// Nothing is waiting for the app: a held arrow goes on.
    var isIdle: Bool { !isRunning }

    /// Runs `work` once the moves before it are done.
    func enqueue(_ work: @escaping @MainActor () async -> Void) {
        isStopped = true
        queue.append(work)
        guard !isRunning else { return }
        isRunning = true
        Task {
            while !queue.isEmpty {
                let next = queue.removeFirst()
                isStopped = !queue.isEmpty
                await next()
                dropStaleRange()
                onChange?()
            }
            isRunning = false
        }
    }

    /// Lets go of the text: the panel closed, or the keys typed.
    func stop() {
        queue = []
        isStopped = true
        range = nil
    }

    // MARK: - Select

    func setSelecting(_ on: Bool) {
        range = on ? EditingRange() : nil
        rest = shared
    }

    private var isRangeInPlace: Bool {
        shared == rest && range?.holds(before: before, after: after) == true
    }

    /// The picked text, while the app still has it where it was.
    var selection: String? {
        guard let range, !range.text.isEmpty, isRangeInPlace else { return nil }
        return range.text
    }

    /// The text changed under the range: Select starts over from the cursor.
    func dropStaleRange() {
        if range != nil, !isRangeInPlace { setSelecting(true) }
    }

    /// Puts the cursor at the range's end, where deleting back takes it out, and turns Select off.
    /// The text to take out, or nil when the app no longer has it there.
    func finishRange() async -> String? {
        let picked = selection
        let cursorAtStart = range?.cursorAtStart == true
        range = nil
        guard let picked else { return nil }
        if cursorAtStart, await !go(over: picked, back: false) { return nil }
        return EditingText.ends(before, with: picked) ? picked : nil
    }

    // MARK: - Moves

    func run(_ move: Move) async {
        // Moved some other way since: this move starts the range over.
        dropStaleRange()
        defer { rest = shared }
        if move != .up, move != .down { column = nil }
        switch move {
        case .left: _ = await go(over: String(before.suffix(1)), back: true)
        case .right: _ = await go(over: String(after.prefix(1)), back: false)
        case .wordLeft: _ = await go(over: EditingText.word(in: before, back: true), back: true)
        case .wordRight: _ = await go(over: EditingText.word(in: after, back: false), back: false)
        case .up: await goToLine(up: true)
        case .down: await goToLine(up: false)
        case .start: await goToEnd(back: true)
        case .end: await goToEnd(back: false)
        }
    }

    /// Blank lines in a row all look the same from inside, so one unanswered move isn't the end yet.
    private func goToEnd(back: Bool) async {
        var unanswered = 0
        while !isStopped, unanswered < 3 {
            unanswered = await go(over: back ? before : after, back: back) ? 0 : unanswered + 1
        }
    }

    /// The row above or below, laid out as the space bar's cursor does (`TrackpadCursor.Layout`):
    /// the app doesn't say where it wraps a line. On the first or last one, the text's start or
    /// end, as with a hardware keyboard.
    private func goToLine(up: Bool) async {
        var known = Array(before + after)
        var origin = before.count
        var here = origin
        var x = column
        // Each turn adds what the app shows beyond the known text; a row is within a few.
        for _ in 0..<8 {
            let layout = TrackpadCursor.Layout(
                text: known, wrapWidth: TrackpadCursor.wrapWidth(forWidth: width()),
                lineHeight: 1, width: FullKeyboardEngine.trackpadWidth
            )
            let row = layout.row(of: origin)
            let place = x ?? layout.rows[row].x[origin - layout.rows[row].start]
            x = place
            column = place
            let next = up ? row - 1 : row + 1
            if layout.rows.indices.contains(next) {
                let line = layout.rows[next]
                // A wrapped row's end is where the next one starts.
                let to = min(line.nearest(place), line.wraps ? max(line.start, line.end - 1) : line.end)
                if to != here { _ = await go(over: String(known[min(here, to)..<max(here, to)]), back: to < here) }
                return
            }
            let edge = up ? 0 : known.count
            if here != edge {
                guard await go(over: String(known[min(here, edge)..<max(here, edge)]), back: up) else { return }
                here = edge
            }
            var more = up ? before : after
            if more.isEmpty {
                guard let passed = await cross(back: up) else { return }
                more = up ? before + passed : passed + after
                here = up ? before.count : known.count + passed.count
            } else if up {
                here = more.count
            }
            if up {
                known = Array(more) + known
                origin += more.count
            } else {
                known += Array(more)
            }
        }
    }

    /// Moves over `text`, just read beside the cursor, or past what the app shares when there's
    /// none. False when the app didn't answer.
    private func go(over text: String, back: Bool) async -> Bool {
        guard !text.isEmpty else { return await cross(back: back) != nil }
        let sign = back ? -1 : 1
        let (units, characters) = (text.utf16.count, text.count)
        var arrived = await send(sign * (countsCharacters ? characters : units))
        if !countsCharacters, units != characters, !(arrived && isPast(text, back: back)) {
            // It went as many characters as there are units, or that was past the end and it
            // stayed: put it where it was meant to go.
            let fix = arrived ? characters - units : characters
            let moved = await send(sign * fix)
            if moved, isPast(text, back: back) {
                countsCharacters = true
                arrived = true
            } else if moved {
                _ = await send(-sign * fix)
            }
        }
        if arrived { range?.pass(text, forward: !back) }
        return arrived
    }

    /// The cursor is right past `text`, as far as the app shows.
    private func isPast(_ text: String, back: Bool) -> Bool {
        back ? EditingText.starts(after, with: text) : EditingText.ends(before, with: text)
    }

    /// One past what the app shares: the character there, or nil at the text's start or end.
    private func cross(back: Bool) async -> String? {
        guard await send(back ? -1 : 1) else { return nil }
        // An app's text stops at a line break, so with none to show that's what it was.
        let passed = (back ? after.first : before.last).map(String.init) ?? "\n"
        range?.pass(passed, forward: !back)
        return passed
    }

    // MARK: - The app

    private var before: String { EditingText.withoutMarker(target.documentContextBeforeInput ?? "") }
    private var after: String { target.documentContextAfterInput ?? "" }
    private var shared: [String?] {
        [target.documentContextBeforeInput, target.selectedText, target.documentContextAfterInput]
    }

    /// Moves the app's cursor and waits for its text to change; false when it doesn't.
    private func send(_ offset: Int) async -> Bool {
        let old = shared
        adjust(offset)
        return await waitForApp { self.shared != old }
    }

    /// Waits until `done`, at most `answerTimeout`.
    private func waitForApp(_ done: () -> Bool) async -> Bool {
        let start = ProcessInfo.processInfo.systemUptime
        while !done() {
            guard ProcessInfo.processInfo.systemUptime - start < Self.answerTimeout else { return false }
            try? await Task.sleep(for: .seconds(Self.poll))
        }
        return true
    }

    /// Waits for the app to stop changing its text after an edit: many deletes arrive one by one.
    func settle() async {
        for _ in 0..<20 {
            let old = shared
            try? await Task.sleep(for: .seconds(Self.poll * 4))
            if shared == old { return }
        }
    }
}
