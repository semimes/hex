import UIKit

/// Settings › Labs › Adaptive rules, after Clink's adaptive setups: each rule names when it
/// applies (the field, the keyboard's orientation and width, the language) and which settings
/// it changes while it does. Nothing is saved over: a rule only overlays the settings while it
/// matches, and the keyboard reads them through `AdaptiveRules.active`.
nonisolated struct AdaptiveRule: Codable, Equatable, Identifiable, Sendable {
    static let nameLimit = 60

    enum Field: String, Codable, CaseIterable, Sendable {
        case text, search, url, email, number
    }

    enum Orientation: String, Codable, CaseIterable, Sendable {
        case portrait, landscape
    }

    /// Wide from `SidekickLayout.sideBySideWidth`: an iPad, an unfolded Duo, a turned iPhone.
    enum Width: String, Codable, CaseIterable, Sendable {
        case narrow, wide
    }

    var id = UUID()
    var name: String
    var isOn = true
    // When: nil matches anything.
    var field: Field?
    var orientation: Orientation?
    var width: Width?
    /// A `KeyboardLanguage` raw value.
    var language: String?
    // Then: nil keeps the setting as it is.
    var autocorrect: Bool?
    var autoCapitalization: Bool?
    var swipeTyping: Bool?
    var numberRow: Bool?
    /// A `SidekickPlacement` raw value.
    var sidekickPlacement: String?

    var hasConditions: Bool { field != nil || orientation != nil || width != nil || language != nil }

    var overrides: AdaptiveOverrides {
        AdaptiveOverrides(
            autocorrect: autocorrect,
            autoCapitalization: autoCapitalization,
            swipeTyping: swipeTyping,
            numberRow: numberRow,
            sidekickPlacement: sidekickPlacement.flatMap(SidekickPlacement.init(rawValue:))
        )
    }

    func matches(_ context: AdaptiveContext) -> Bool {
        isOn
            && (field == nil || field == context.field)
            && (orientation == nil || orientation == context.orientation)
            && (width == nil || width == context.width)
            && (language == nil || language == context.language)
    }

    var clamped: AdaptiveRule {
        var copy = self
        copy.name = String(name.prefix(Self.nameLimit))
        return copy
    }
}

/// Where the keyboard is now, as rules read it.
nonisolated struct AdaptiveContext: Equatable, Sendable {
    var field: AdaptiveRule.Field
    var orientation: AdaptiveRule.Orientation
    var width: AdaptiveRule.Width
    var language: String

    init(field: AdaptiveRule.Field, orientation: AdaptiveRule.Orientation, width: AdaptiveRule.Width, language: String) {
        self.field = field
        self.orientation = orientation
        self.width = width
        self.language = language
    }

    init(field: KeyboardFieldKind, orientation: KeyboardOrientation, safeWidth: CGFloat, language: KeyboardLanguage) {
        self.field = switch field {
        case .text: .text
        case .webSearch: .search
        case .url: .url
        case .email: .email
        case .numberPad, .decimalPad: .number
        }
        self.orientation = orientation == .landscape ? .landscape : .portrait
        width = safeWidth >= SidekickLayout.sideBySideWidth ? .wide : .narrow
        self.language = language.rawValue
    }
}

/// The settings the matching rules change; nil where none does.
nonisolated struct AdaptiveOverrides: Equatable, Sendable {
    var autocorrect: Bool?
    var autoCapitalization: Bool?
    var swipeTyping: Bool?
    var numberRow: Bool?
    var sidekickPlacement: SidekickPlacement?

    /// How many settings it changes, for typing logs.
    var count: Int {
        [autocorrect, autoCapitalization, swipeTyping, numberRow].compactMap { $0 }.count + (sidekickPlacement == nil ? 0 : 1)
    }

    /// `other`'s choices over these, where it makes one.
    func merging(_ other: AdaptiveOverrides) -> AdaptiveOverrides {
        AdaptiveOverrides(
            autocorrect: other.autocorrect ?? autocorrect,
            autoCapitalization: other.autoCapitalization ?? autoCapitalization,
            swipeTyping: other.swipeTyping ?? swipeTyping,
            numberRow: other.numberRow ?? numberRow,
            sidekickPlacement: other.sidekickPlacement ?? sidekickPlacement
        )
    }
}

@MainActor
enum AdaptiveRules {
    /// What the keyboard's matching rules change now. Only the keyboard sets it, so the app's
    /// Settings always shows what's saved.
    static var active = AdaptiveOverrides()

    /// Every matching rule, top to bottom: where two change the same setting, the lower one wins.
    nonisolated static func overrides(_ rules: [AdaptiveRule], in context: AdaptiveContext) -> AdaptiveOverrides {
        rules.filter { $0.matches(context) }.reduce(AdaptiveOverrides()) { $0.merging($1.overrides) }
    }
}

/// The lab's switch and the rules, as JSON in the App Group so the app edits what the keyboard reads.
@MainActor
struct AdaptiveRuleStore {
    static let rulesKey = "keyboard.adaptiveRules"
    static let enabledKey = "experiments.adaptiveRules"
    static let limit = 32
    /// Simulator scenes pass `--experiment-adaptive-rules`.
    static let launchArgument = "--experiment-adaptive-rules"

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Off until turned on; off, no rule changes anything.
    var isEnabled: Bool {
        get { defaults?.bool(forKey: Self.enabledKey) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Self.enabledKey) }
    }

    var rules: [AdaptiveRule] {
        get {
            guard let data = defaults?.data(forKey: Self.rulesKey) else { return [] }
            return (try? JSONDecoder().decode([AdaptiveRule].self, from: data)) ?? []
        }
        nonmutating set {
            let kept = newValue.prefix(Self.limit).map(\.clamped)
            defaults?.set(try? JSONEncoder().encode(Array(kept)), forKey: Self.rulesKey)
        }
    }

    /// Moves the rule one place up (`-1`) or down (`1`), which decides which of two rules wins.
    func move(_ id: AdaptiveRule.ID, by step: Int) {
        var all = rules
        guard let from = all.firstIndex(where: { $0.id == id }), all.indices.contains(from + step) else { return }
        all.swapAt(from, from + step)
        rules = all
    }

    /// What the rules change in `context`, or nothing with the lab off. The keyboard asks on
    /// every layout, so the rules are decoded again only when their JSON changed.
    func overrides(in context: AdaptiveContext) -> AdaptiveOverrides {
        guard isEnabled, let data = defaults?.data(forKey: Self.rulesKey) else { return AdaptiveOverrides() }
        if data != Self.decoded.data {
            Self.decoded = (data, (try? JSONDecoder().decode([AdaptiveRule].self, from: data)) ?? [])
        }
        return AdaptiveRules.overrides(Self.decoded.rules, in: context)
    }

    private static var decoded: (data: Data, rules: [AdaptiveRule]) = (Data(), [])

    func applyLaunchArguments(_ arguments: [String] = ProcessInfo.processInfo.arguments) {
        if arguments.contains(Self.launchArgument) { isEnabled = true }
    }
}
