import Foundation
import JavaScriptCore

/// Settings › Labs › Panels, after Clink's panels: a small JavaScript program draws a panel in
/// place of the keys from a few kinds of node (`KeyboardPanelNode`) and answers its buttons.
///
/// ```js
/// function initial(context) { return { count: 0 } }          // optional: the first state
/// function view(state, context) { return [ ...nodes ] }       // what the panel shows
/// function action(state, id, context) { return newState }    // optional: a button's action
/// ```
///
/// `insert(text)` types into the field. The state is kept as JSON between openings.
nonisolated struct KeyboardPanel: Codable, Equatable, Identifiable, Sendable {
    static let nameLimit = 40
    static let scriptLimit = 32_000

    var id = UUID()
    var name: String
    var script: String

    var clamped: KeyboardPanel {
        KeyboardPanel(id: id, name: String(name.prefix(Self.nameLimit)), script: String(script.prefix(Self.scriptLimit)))
    }

    /// Calculator and Symbols, with fixed ids so their saved state survives an edit.
    static var starters: [KeyboardPanel] {
        func id(_ n: Int) -> UUID { UUID(uuidString: "0000504E-0000-4000-8000-00000000000\(n)")! }
        return [
            KeyboardPanel(id: id(1), name: String(localized: "Calculator"), script: calculator),
            KeyboardPanel(id: id(2), name: String(localized: "Symbols"), script: symbols),
        ]
    }

    /// What Add panel starts from: a counter showing state, an action and `insert`.
    static let template = """
    // view(state) returns what the panel shows; action(state, id) answers a button.
    function initial() { return { count: 0 } }

    function view(state) {
      return [
        { type: "text", text: "Tapped " + state.count + " times" },
        { type: "row", children: [
          { type: "button", label: "Tap", action: "tap" },
          { type: "button", label: "Type it", action: "type", style: "accent" }
        ] }
      ]
    }

    function action(state, id) {
      if (id === "tap") return { count: state.count + 1 }
      if (id === "type") insert(String(state.count))
    }

    """

    static let calculator = """
    var keys = ["C", "(", ")", "÷", "7", "8", "9", "×", "4", "5", "6", "−", "1", "2", "3", "+", "0", ".", "⌫", "="]
    var ops = { "÷": "/", "×": "*", "−": "-" }

    function initial() { return { expr: "", shown: "0" } }

    function view(s) {
      return [
        { type: "row", children: [
          { type: "text", text: s.shown, size: "large", align: "right", flex: 3 },
          { type: "button", label: "Type", action: "type", style: "accent" }
        ] },
        { type: "grid", columns: 4, children: keys.map(function (k) {
          return { type: "button", label: k, action: k }
        }) }
      ]
    }

    function action(s, k) {
      if (k === "type") { insert(s.shown); return }
      if (k === "C") return initial()
      if (k === "⌫") { var e = s.expr.slice(0, -1); return { expr: e, shown: e || "0" } }
      if (k === "=") {
        try {
          var v = Function("return (" + s.expr.replace(/[÷×−]/g, function (c) { return ops[c] }) + ")")()
          if (!isFinite(v)) return { expr: "", shown: "Error" }
          var r = String(Math.round(v * 1e10) / 1e10)
          return { expr: r, shown: r }
        } catch (e) { return { expr: "", shown: "Error" } }
      }
      var next = (s.shown === "Error" ? "" : s.expr) + k
      return { expr: next, shown: next }
    }

    """

    static let symbols = """
    var sets = {
      Arrows: "← → ↑ ↓ ↔ ⇒ ⇐ ⇄ ⇅ ⟶ ⟵ ↗",
      Math: "± × ÷ ≈ ≠ ≤ ≥ ∞ √ π ° ½",
      Money: "€ £ ¥ ₹ ₩ ₿ ¢ ₽ ₺ ₴ ₫ ₪",
      Marks: "• … — – ™ © ® § † ✓ ✗ ★"
    }

    function initial() { return { set: "Arrows" } }

    function view(s) {
      return [
        { type: "row", children: Object.keys(sets).map(function (name) {
          return { type: "button", label: name, action: name, style: name === s.set ? "accent" : "plain" }
        }) },
        { type: "grid", columns: 6, children: sets[s.set].split(" ").map(function (c) {
          return { type: "button", label: c, insert: c }
        }) }
      ]
    }

    function action(s, id) { return { set: id } }

    """
}

/// What a panel shows: the nodes its `view` returns, checked and capped.
nonisolated indirect enum KeyboardPanelNode: Equatable, Sendable {
    case text(String, large: Bool, alignRight: Bool, flex: Int)
    case button(label: String, action: String?, insert: String?, style: ButtonStyle, flex: Int)
    case row([KeyboardPanelNode])
    case column([KeyboardPanelNode])
    case grid(columns: Int, [KeyboardPanelNode])

    enum ButtonStyle: String, Sendable { case key, accent, plain }

    static let nodeLimit = 400
    static let depthLimit = 8
    static let labelLimit = 200

    struct Invalid: Error, Equatable { let reason: String }

    /// A `view` result: an array of nodes (a column), one node, or a string (a line of text).
    static func parse(_ value: Any?) throws -> KeyboardPanelNode {
        var budget = nodeLimit
        return try parse(value, depth: 0, budget: &budget)
    }

    private static func parse(_ value: Any?, depth: Int, budget: inout Int) throws -> KeyboardPanelNode {
        guard depth < depthLimit else { throw Invalid(reason: "Nodes are nested more than \(depthLimit) deep") }
        budget -= 1
        guard budget >= 0 else { throw Invalid(reason: "The view has more than \(nodeLimit) nodes") }
        if let string = value as? String { return .text(String(string.prefix(labelLimit)), large: false, alignRight: false, flex: 1) }
        if let list = value as? [Any] { return .column(try list.map { try parse($0, depth: depth + 1, budget: &budget) }) }
        guard let node = value as? [String: Any] else { throw Invalid(reason: "A node must be an object, an array or a string") }
        func string(_ key: String) -> String? {
            switch node[key] {
            case let text as String: String(text.prefix(labelLimit))
            case let number as NSNumber: number.stringValue
            default: nil
            }
        }
        let flex = min(max((node["flex"] as? NSNumber)?.intValue ?? 1, 1), 12)
        func children() throws -> [KeyboardPanelNode] {
            guard let list = node["children"] as? [Any] else { return [] }
            return try list.map { try parse($0, depth: depth + 1, budget: &budget) }
        }
        switch node["type"] as? String {
        case "text":
            return .text(string("text") ?? "", large: string("size") == "large", alignRight: string("align") == "right", flex: flex)
        case "button":
            let action = string("action"), insert = node["insert"].flatMap { $0 as? String }
            return .button(
                label: string("label") ?? "", action: action, insert: insert,
                style: string("style").flatMap(ButtonStyle.init(rawValue:)) ?? .key, flex: flex
            )
        case "row": return .row(try children())
        case "column": return .column(try children())
        case "grid":
            let columns = min(max((node["columns"] as? NSNumber)?.intValue ?? 4, 1), 12)
            return .grid(columns: columns, try children())
        case let other:
            throw Invalid(reason: "Unknown node type \(other.map { "\"\($0)\"" } ?? "(none)")")
        }
    }
}

/// One open panel's JavaScriptCore context, on its own serial queue for as long as the panel
/// shows, so the state stays in JavaScript between taps. Each call gets `timeLimit`; a script
/// past it is given up on, as a macro's is, and the runtime refuses further calls.
nonisolated final class KeyboardPanelRuntime: @unchecked Sendable {
    static let timeLimit: TimeInterval = 1
    /// The longest saved state; a longer one is used but not kept.
    static let stateLimit = 16_000

    enum Outcome: Equatable, Sendable {
        case shown(KeyboardPanelNode, state: String?, insert: String)
        case failed(String)
        case timedOut
        /// Not run: this script already ran past its second in this process.
        case stoppedEarlier
    }

    private let source: String
    private let saved: String?
    private let queue = DispatchQueue(label: "anomaly.hex.panel-script", qos: .userInitiated)
    // Only on `queue`.
    private var js: JSContext?
    private var thrown: String?
    // Only on the main actor.
    private(set) var isStuck = false
    /// Scripts that ran past their second in this process. Their thread can't be stopped, so
    /// they aren't run again (each run would spin up another) until the script changes.
    @MainActor private static var stuckSources: Set<String> = []

    init(source: String, savedState: String?) {
        self.source = source
        saved = savedState
    }

    /// Runs `action` (nil to only draw) and `view`; `completion` gets the result on the main queue.
    @MainActor
    func run(
        action: String?, context: [String: String], timeLimit: TimeInterval = timeLimit,
        completion: @escaping @MainActor @Sendable (Outcome) -> Void
    ) {
        guard !isStuck, !Self.stuckSources.contains(source) else {
            isStuck = true
            return completion(.stoppedEarlier)
        }
        let once = Once()
        queue.async { [self] in
            let outcome = evaluate(action: action, context: context)
            DispatchQueue.main.async { if once.claim() { MainActor.assumeIsolated { completion(outcome) } } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + timeLimit) { [weak self] in
            guard once.claim() else { return }
            MainActor.assumeIsolated {
                if let self {
                    self.isStuck = true
                    Self.stuckSources.insert(self.source)
                }
                completion(.timedOut)
            }
        }
    }

    /// Runs here and now, with no time limit (tests).
    func evaluate(action: String?, context: [String: String]) -> Outcome {
        thrown = nil
        if js == nil {
            guard let js = JSContext() else { return .failed("JavaScript is unavailable") }
            js.exceptionHandler = { [weak self] _, exception in
                if self?.thrown == nil { self?.thrown = exception?.toString() ?? "Error" }
            }
            js.evaluateScript(Self.driver)
            js.evaluateScript(source)
            self.js = js
            if let thrown {
                self.js = nil
                return .failed(thrown)
            }
        }
        guard let js else { return .failed("JavaScript is unavailable") }
        let arguments: [Any] = [saved.map { $0 as Any } ?? NSNull(), action.map { $0 as Any } ?? NSNull(), context]
        let result = js.objectForKeyedSubscript("__hexRun").call(withArguments: arguments)
        if let thrown { return .failed(thrown) }
        guard let result, let object = result.toDictionary() else { return .failed("The panel drew nothing") }
        do {
            let node = try KeyboardPanelNode.parse(object["nodes"])
            let state = (object["state"] as? String).flatMap { $0.count <= Self.stateLimit ? $0 : nil }
            return .shown(node, state: state, insert: object["insert"] as? String ?? "")
        } catch let invalid as KeyboardPanelNode.Invalid {
            return .failed(invalid.reason)
        } catch {
            return .failed("\(error)")
        }
    }

    /// Hex's side of the contract: `insert`, the state's lifetime, and the saved state's restore.
    private static let driver = """
    var __hex = { state: undefined, inserted: "" };
    function insert(text) { __hex.inserted += String(text) }
    function __hexRun(saved, id, context) {
      __hex.inserted = "";
      if (__hex.state === undefined) {
        var restored;
        if (saved != null) { try { restored = JSON.parse(saved) } catch (e) {} }
        __hex.state = restored !== undefined ? restored : (typeof initial === "function" ? initial(context) : {});
      }
      if (id != null && typeof action === "function") {
        var next = action(__hex.state, id, context);
        if (next !== undefined) __hex.state = next;
      }
      if (typeof view !== "function") throw new Error("The script defines no function view(state, context)");
      var nodes = view(__hex.state, context);
      var state;
      try { state = JSON.stringify(__hex.state) } catch (e) {}
      return { nodes: nodes, state: state, insert: __hex.inserted };
    }
    """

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

/// The lab's switch, the panels and each panel's saved state, in the App Group so the app edits
/// what the keyboard reads.
@MainActor
struct KeyboardPanelStore {
    static let enabledKey = "experiments.panels"
    static let panelsKey = "settings.panels"
    static let stateKey = "keyboard.panelState"
    static let lastKey = "keyboard.panels.last"
    static let limit = 20
    /// Simulator scenes pass `--experiment-panels`.
    static let launchArgument = "--experiment-panels"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Off until turned on. Needs Tools in the bar, whose rail gets the Panels tool.
    var isEnabled: Bool {
        get { defaults?.bool(forKey: Self.enabledKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    var isActive: Bool { isEnabled && FullKeyboardSettings(defaults: defaults).barTools }

    /// Never saved is not empty: it reads as the starters until the first save.
    var panels: [KeyboardPanel] {
        get {
            guard let data = defaults?.data(forKey: Self.panelsKey) else { return KeyboardPanel.starters }
            return (try? JSONDecoder().decode([KeyboardPanel].self, from: data)) ?? []
        }
        nonmutating set {
            let kept = newValue.prefix(Self.limit).map(\.clamped)
            defaults?.set(try? JSONEncoder().encode(Array(kept)), forKey: Self.panelsKey)
            // A deleted panel's state goes with it.
            let ids = Set(kept.map(\.id.uuidString))
            states = states.filter { ids.contains($0.key) }
        }
    }

    func state(of id: KeyboardPanel.ID) -> String? { states[id.uuidString] }

    func setState(_ state: String?, of id: KeyboardPanel.ID) {
        var all = states
        all[id.uuidString] = state
        states = all
    }

    private var states: [String: String] {
        get { defaults?.dictionary(forKey: Self.stateKey) as? [String: String] ?? [:] }
        nonmutating set { defaults?.set(newValue, forKey: Self.stateKey) }
    }

    /// The panel the Panels tool opens: the last one shown.
    var lastPanel: KeyboardPanel.ID? {
        get { defaults?.string(forKey: Self.lastKey).flatMap(UUID.init(uuidString:)) }
        nonmutating set { defaults?.set(newValue?.uuidString, forKey: Self.lastKey) }
    }

    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) { isEnabled = true }
    }
}
