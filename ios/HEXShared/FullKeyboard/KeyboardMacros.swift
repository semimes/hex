import Foundation
import JavaScriptCore

/// A macro: text Sidekick's Macros panel, or a custom layout's key, types in one tap. `text` may hold
/// tokens (`KeyboardMacroExpander`); `script`, when present, is JavaScript defining
/// `transform(text, context)`, the contract of desktop Hex's `hex.config.ts` transforms, and
/// gets the expanded text (`KeyboardMacroScript`).
nonisolated struct KeyboardMacro: Codable, Equatable, Identifiable, Sendable {
    static let nameLimit = 60
    static let textLimit = 8_000
    static let scriptLimit = 16_000

    var id = UUID()
    var name: String
    var text: String
    var script: String?
    /// What to type for it to go in as you type (`TypedShortcuts`), such as "adr"; nil for none.
    var shortcut: String?

    /// Whether the script has anything in it to run.
    var runsScript: Bool { !(script ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Cut to the limits the store keeps.
    var clamped: KeyboardMacro {
        var copy = self
        copy.name = String(name.prefix(Self.nameLimit))
        copy.text = String(text.prefix(Self.textLimit))
        copy.script = script.map { String($0.prefix(Self.scriptLimit)) }
        copy.shortcut = shortcut.flatMap(TypedShortcuts.normalized)
        return copy
    }

    /// What a new list starts with, like Clink's free starters: the date, the time, brackets
    /// round the selection, and one script. Their ids are fixed, so an edit replaces the
    /// starter and a key that runs one keeps finding it before the list is first saved.
    static var starters: [KeyboardMacro] {
        func id(_ n: Int) -> UUID { UUID(uuidString: "00004D41-0000-4000-8000-00000000000\(n)")! }
        return [
            KeyboardMacro(id: id(1), name: String(localized: "Today's date"), text: "{date}"),
            KeyboardMacro(id: id(2), name: String(localized: "Time"), text: "{time}"),
            KeyboardMacro(id: id(3), name: String(localized: "Brackets"), text: "({selection}{cursor})"),
            KeyboardMacro(
                id: id(4),
                name: String(localized: "Uppercase"),
                text: "{selection}",
                script: "function transform(text, context) {\n  return text.toUpperCase()\n}\n"
            ),
        ]
    }
}

/// The macros, as JSON in the App Group so the app edits what the keyboard reads. Never saved
/// is not empty: it reads as the starters until the first save.
@MainActor
struct KeyboardMacroStore {
    nonisolated static let key = "settings.macros"
    nonisolated static let limit = 100

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    var macros: [KeyboardMacro] {
        get { Self.saved(in: defaults) }
        nonmutating set { Self.save(newValue, in: defaults) }
    }

    /// Saves an edited macro in its place, or a new one last.
    func put(_ macro: KeyboardMacro) {
        var all = macros
        if let index = all.firstIndex(where: { $0.id == macro.id }) { all[index] = macro } else { all.append(macro) }
        macros = all
    }

    func remove(_ id: UUID) {
        macros = macros.filter { $0.id != id }
    }

    /// The macros `defaults` keeps, for a keyboard setup file (`KeyboardSetupFile`) too.
    nonisolated static func saved(in defaults: UserDefaults?) -> [KeyboardMacro] {
        guard let data = defaults?.data(forKey: key) else { return KeyboardMacro.starters }
        return (try? JSONDecoder().decode([KeyboardMacro].self, from: data)) ?? []
    }

    nonisolated static func save(_ macros: [KeyboardMacro], in defaults: UserDefaults?) {
        let kept = macros.prefix(limit).map(\.clamped)
        defaults?.set(try? JSONEncoder().encode(Array(kept)), forKey: key)
    }
}

/// What a macro can read where it runs. The clipboard is read only when a macro asks for it,
/// and only with Full Access.
nonisolated struct KeyboardMacroContext: Sendable {
    var selection = ""
    var before = ""
    var after = ""
    var clipboard = ""
    var language = ""
    var now = Date()

    /// The script's `context` argument.
    var script: [String: String] {
        [
            "selection": selection, "before": before, "after": after, "clipboard": clipboard,
            "language": language, "date": ISO8601DateFormatter().string(from: now),
        ]
    }
}

/// Fills a macro's tokens: `{date}`, `{date:yyyy-MM-dd}` (any `DateFormatter` pattern),
/// `{time}`, `{selection}` and `{clipboard}`. Anything else in braces stays as written, and
/// `{cursor}` is left for `cursorSplit` after the script has run.
nonisolated enum KeyboardMacroExpander {
    static let cursor = "{cursor}"

    /// Only these read the clipboard, so other macros never make iOS ask Allow Paste.
    static func usesClipboard(_ macro: KeyboardMacro) -> Bool {
        macro.text.contains("{clipboard}") || (macro.runsScript && macro.script?.contains("clipboard") == true)
    }

    static func expand(_ template: String, _ context: KeyboardMacroContext, locale: Locale = .current) -> String {
        var out = ""
        var rest = Substring(template)
        while let open = rest.firstIndex(of: "{"), let close = rest[open...].firstIndex(of: "}") {
            out += rest[..<open]
            let token = rest[rest.index(after: open)..<close]
            out += value(of: token, context, locale: locale) ?? String(rest[open...close])
            rest = rest[rest.index(after: close)...]
        }
        return out + rest
    }

    private static func value(of token: Substring, _ context: KeyboardMacroContext, locale: Locale) -> String? {
        let formatter = DateFormatter()
        formatter.locale = locale
        switch token {
        case "date":
            formatter.dateStyle = .medium
            formatter.timeStyle = .none
        case "time":
            formatter.dateStyle = .none
            formatter.timeStyle = .short
        case "selection": return context.selection
        case "clipboard": return context.clipboard
        case _ where token.hasPrefix("date:") && token.count > 5:
            formatter.dateFormat = String(token.dropFirst(5))
        default: return nil
        }
        return formatter.string(from: context.now)
    }

    /// The text without its first `{cursor}`, and how many characters come after where it was.
    static func cursorSplit(_ text: String) -> (text: String, back: Int) {
        guard let range = text.range(of: cursor) else { return (text, 0) }
        let after = text[range.upperBound...].replacingOccurrences(of: cursor, with: "")
        return (String(text[..<range.lowerBound]) + after, after.count)
    }
}

/// Runs a macro's `transform(text, context)` in JavaScriptCore, which iOS ships, so it adds
/// nothing to the keyboard's size. Each run gets a fresh context on its own thread, released
/// when it returns. A script past `timeLimit` is given up on: JavaScriptCore has no public way
/// to stop one, so its thread runs on until the keyboard's process ends, and only that run's
/// result is dropped.
nonisolated enum KeyboardMacroScript {
    static let timeLimit: TimeInterval = 1
    /// The longest result a macro may type.
    static let resultLimit = 100_000

    enum Outcome: Equatable, Sendable {
        /// What to type; nil when the script returned null or undefined.
        case text(String?)
        case failed(String)
        case timedOut
    }

    /// Runs `source` on its own thread and calls `completion` on the main queue once, with the
    /// result or `.timedOut`.
    static func run(
        _ source: String, text: String, context: [String: String],
        timeLimit: TimeInterval = timeLimit,
        completion: @escaping @MainActor @Sendable (Outcome) -> Void
    ) {
        let once = Once()
        let thread = Thread {
            let outcome = evaluate(source, text: text, context: context)
            DispatchQueue.main.async { if once.claim() { MainActor.assumeIsolated { completion(outcome) } } }
        }
        thread.name = "anomaly.hex.macro-script"
        thread.qualityOfService = .userInitiated
        thread.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + timeLimit) {
            if once.claim() { MainActor.assumeIsolated { completion(.timedOut) } }
        }
    }

    /// Runs `source` here and now, with no time limit.
    static func evaluate(_ source: String, text: String, context: [String: String]) -> Outcome {
        guard let js = JSContext() else { return .failed("JavaScript is unavailable") }
        var thrown: String?
        js.exceptionHandler = { _, exception in
            if thrown == nil { thrown = exception?.toString() ?? "Error" }
        }
        js.evaluateScript(source)
        if let thrown { return .failed(thrown) }
        guard let transform = js.objectForKeyedSubscript("transform"), transform.isObject,
              transform.hasProperty("call") else {
            return .failed("The script defines no function transform(text, context)")
        }
        let result = transform.call(withArguments: [text, context])
        if let thrown { return .failed(thrown) }
        guard let result, !result.isNull, !result.isUndefined else { return .text(nil) }
        let typed = result.toString() ?? ""
        guard typed.count <= resultLimit else { return .failed("The result is longer than \(resultLimit) characters") }
        return .text(typed)
    }

    private final class Once: @unchecked Sendable {
        private let lock = NSLock()
        private var claimed = false

        func claim() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !claimed else { return false }
            claimed = true
            return true
        }
    }
}
