import Foundation

/// One thing in a keyboard setup file that can be picked or left out: a layout, a profile, a
/// theme, a macro, a panel, a rule, or the settings in use, which go together.
nonisolated enum KeyboardSetupItem: Equatable, Identifiable, Sendable {
    enum Kind: CaseIterable, Sendable { case settings, profiles, layouts, themes, macros, panels, rules }

    struct ID: Hashable, Sendable {
        let kind: Kind
        let value: String
    }

    case settings([String: KeyboardProfileValue])
    case profile(KeyboardProfile)
    case layout(CustomKeyboardLayout)
    case theme(SetupJSON)
    case macro(KeyboardMacro)
    case panel(KeyboardPanel)
    case rule(AdaptiveRule)

    var id: ID {
        switch self {
        case .settings: ID(kind: .settings, value: "")
        case .profile(let profile): ID(kind: .profiles, value: profile.id.uuidString)
        case .layout(let layout): ID(kind: .layouts, value: layout.id.uuidString)
        case .theme(let theme): ID(kind: .themes, value: theme["id"] ?? "")
        case .macro(let macro): ID(kind: .macros, value: macro.id.uuidString)
        case .panel(let panel): ID(kind: .panels, value: panel.id.uuidString)
        case .rule(let rule): ID(kind: .rules, value: rule.id.uuidString)
        }
    }

    var name: String {
        switch self {
        case .settings: String(localized: "Settings in use")
        case .profile(let profile): profile.name
        case .layout(let layout): layout.name
        case .theme(let theme): theme["name"] ?? ""
        case .macro(let macro): macro.name
        case .panel(let panel): panel.name
        case .rule(let rule): rule.name
        }
    }

    /// Whether it brings JavaScript: every panel, and a macro with a script.
    var hasScript: Bool {
        switch self {
        case .panel: true
        case .macro(let macro): macro.runsScript
        default: false
        }
    }

    /// What it doesn't work without: the layouts and the theme a setup types on, and the macros a
    /// layout's keys run.
    fileprivate var uses: [ID] {
        switch self {
        case .settings(let settings): KeyboardSetupItem.profile(KeyboardProfile(name: "", settings: settings)).uses
        case .profile(let profile):
            profile.customLayoutIDs.map { ID(kind: .layouts, value: $0.uuidString) }
                + [profile.customThemeID].compactMap { $0 }.map { ID(kind: .themes, value: $0) }
        case .layout(let layout): layout.macroIDs.map { ID(kind: .macros, value: $0.uuidString) }
        default: []
        }
    }
}

extension KeyboardSetupFile {
    /// Everything on this device a setup file can hold. Clipboard history, learned words, typing
    /// data, dictation settings and what panels saved have no place in it.
    @MainActor
    static func onThisDevice(_ defaults: UserDefaults? = KeyboardBridge.sharedDefaults) -> KeyboardSetupFile {
        KeyboardSetupFile(
            layouts: CustomLayoutStore(defaults: defaults).layouts,
            profiles: KeyboardProfileStore(defaults: defaults).profiles,
            themes: SavedKeyboardThemes(defaults: defaults).themes,
            macros: KeyboardMacroStore.saved(in: defaults),
            panels: KeyboardPanelStore(defaults: defaults).panels,
            rules: AdaptiveRuleStore(defaults: defaults).rules,
            settings: KeyboardSetupSettings.current(in: defaults)
        )
    }

    /// What's in the file, as Hex would save it, each id once.
    var items: [KeyboardSetupItem] {
        var items: [KeyboardSetupItem] = []
        let known = (settings ?? [:]).filter { KeyboardSetupSettings.keys.contains($0.key) }
        if !known.isEmpty { items.append(.settings(known)) }
        items += profiles.map(KeyboardSetupItem.profile)
        items += layouts.map { .layout($0.sanitized()) }
        items += themes.filter { $0["format"] == SavedKeyboardThemes.format && $0["id"] != nil }.map(KeyboardSetupItem.theme)
        items += macros.map(KeyboardSetupItem.macro)
        items += panels.map(KeyboardSetupItem.panel)
        items += rules.map(KeyboardSetupItem.rule)
        var seen = Set<KeyboardSetupItem.ID>()
        return items.filter { seen.insert($0.id).inserted }
    }

    /// What `chosen` needs besides itself, each with the name of what needs it. What's in
    /// `present` is already there to use, so nothing needs the file's copy.
    func needed(
        by chosen: Set<KeyboardSetupItem.ID>, present: Set<KeyboardSetupItem.ID> = []
    ) -> [KeyboardSetupItem.ID: String] {
        let items = items
        var needed: [KeyboardSetupItem.ID: String] = [:]
        var queue = items.filter { chosen.contains($0.id) }
        while let item = queue.popLast() {
            for id in item.uses where !chosen.contains(id) && !present.contains(id) && needed[id] == nil {
                guard let used = items.first(where: { $0.id == id }) else { continue }
                needed[id] = item.name
                queue.append(used)
            }
        }
        return needed
    }

    /// The file with only `kept`.
    func keeping(_ kept: Set<KeyboardSetupItem.ID>) -> KeyboardSetupFile {
        var file = KeyboardSetupFile()
        for item in items where kept.contains(item.id) {
            switch item {
            case .settings(let settings): file.settings = settings
            case .profile(let profile): file.profiles.append(profile)
            case .layout(let layout): file.layouts.append(layout)
            case .theme(let theme): file.themes.append(theme)
            case .macro(let macro): file.macros.append(macro)
            case .panel(let panel): file.panels.append(panel)
            case .rule(let rule): file.rules.append(rule)
            }
        }
        return file
    }

    /// Saves all of the file: what has the id of something here replaces it, the rest is added
    /// after yours, and the settings become the ones in use.
    @MainActor
    func importAll(into defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        func merged<Value: Identifiable>(_ incoming: [Value], into saved: [Value]) -> [Value] {
            incoming.reduce(into: saved) { all, value in
                if let index = all.firstIndex(where: { $0.id == value.id }) { all[index] = value } else { all.append(value) }
            }
        }
        importInto(layouts: CustomLayoutStore(defaults: defaults), profiles: KeyboardProfileStore(defaults: defaults))
        let panelStore = KeyboardPanelStore(defaults: defaults)
        if !panels.isEmpty { panelStore.panels = merged(panels, into: panelStore.panels) }
        let ruleStore = AdaptiveRuleStore(defaults: defaults)
        if !rules.isEmpty { ruleStore.rules = merged(rules, into: ruleStore.rules) }
        guard let settings, let defaults else { return }
        for key in KeyboardSetupSettings.keys { settings[key]?.write(to: defaults, key: key) }
        // The setup in use is the file's now, not the profile last applied.
        defaults.removeObject(forKey: KeyboardProfileStore.activeKey)
    }
}

/// A file about to be imported, against what's on this device: what each item would do here and
/// whether it fits. Nothing changes until `importing`.
@MainActor
struct KeyboardSetupReview {
    enum Change: Equatable {
        case new
        /// It has the id of one of yours, by this name.
        case replaces(String)
        case same
    }

    let file: KeyboardSetupFile
    let items: [KeyboardSetupItem]
    /// The settings the file changes here, by name, with what a switch turns to.
    let settingChanges: [(title: String, value: String?)]
    private let present: [KeyboardSetupItem.ID: KeyboardSetupItem]

    init(_ file: KeyboardSetupFile, device: KeyboardSetupFile = .onThisDevice()) {
        self.file = file
        items = file.items
        present = Dictionary(device.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        settingChanges = KeyboardSetupSettings.changes(from: device.settings ?? [:], to: file.settings ?? [:])
    }

    func change(_ item: KeyboardSetupItem) -> Change {
        if case .settings = item { return settingChanges.isEmpty ? .same : .replaces(item.name) }
        guard let mine = present[item.id] else { return .new }
        return mine == item ? .same : .replaces(mine.name)
    }

    /// Everything that would change something here.
    var suggested: Set<KeyboardSetupItem.ID> {
        Set(items.filter { change($0) != .same }.map(\.id))
    }

    func needed(by chosen: Set<KeyboardSetupItem.ID>) -> [KeyboardSetupItem.ID: String] {
        file.needed(by: chosen, present: Set(present.keys))
    }

    /// The items `chosen` brings, what they need included.
    func incoming(_ chosen: Set<KeyboardSetupItem.ID>) -> [KeyboardSetupItem] {
        let needed = needed(by: chosen)
        return items.filter { (chosen.contains($0.id) || needed[$0.id] != nil) && change($0) != .same }
    }

    /// The kinds `chosen` has too many of for the most Hex keeps, which would drop the last ones.
    func overfull(_ chosen: Set<KeyboardSetupItem.ID>) -> [KeyboardSetupItem.Kind] {
        let added = incoming(chosen).filter { change($0) == .new }
        return KeyboardSetupItem.Kind.allCases.filter { kind in
            guard let limit = kind.limit else { return false }
            let new = added.filter { $0.id.kind == kind }.count
            return new > 0 && present.keys.filter { $0.kind == kind }.count + new > limit
        }
    }

    /// The part of the file `chosen` imports.
    func importing(_ chosen: Set<KeyboardSetupItem.ID>) -> KeyboardSetupFile {
        file.keeping(Set(incoming(chosen).map(\.id)))
    }
}

@MainActor
extension KeyboardSetupItem.Kind {
    var title: String {
        switch self {
        case .settings: String(localized: "Settings")
        case .profiles: String(localized: "Profiles")
        case .layouts: String(localized: "Layouts")
        case .themes: String(localized: "Themes")
        case .macros: String(localized: "Macros")
        case .panels: String(localized: "Panels")
        case .rules: String(localized: "Adaptive rules")
        }
    }

    /// The most Hex keeps, where it keeps only so many.
    var limit: Int? {
        switch self {
        case .settings, .profiles, .layouts: nil
        case .themes: KeyboardThemeLibrary.maxThemes
        case .macros: KeyboardMacroStore.limit
        case .panels: KeyboardPanelStore.limit
        case .rules: AdaptiveRuleStore.limit
        }
    }

    /// The Labs switch it does nothing without, and whether that's on.
    func lab(in defaults: UserDefaults? = KeyboardBridge.sharedDefaults) -> (title: String, isOn: Bool)? {
        let keyboard = FullKeyboardSettings(defaults: defaults)
        return switch self {
        case .settings: nil
        case .profiles: (String(localized: "Keyboard profiles"), keyboard.keyboardProfiles)
        case .layouts: (String(localized: "Custom layouts"), keyboard.customLayouts)
        case .themes: (String(localized: "Key colors"), keyboard.keyboardThemesEnabled)
        case .macros, .panels: (String(localized: "Sidekick"), SidekickSettings(defaults: defaults).isEnabled)
        case .rules: (String(localized: "Adaptive rules"), AdaptiveRuleStore(defaults: defaults).isEnabled)
        }
    }
}
