import SwiftUI

/// Profiles and rules › Labs › Adaptive rules (off by default): the switch, and while it's on the
/// rules, each opening an editor. Rows of the card `LabsSection` draws. They live in the App Group (`AdaptiveRuleStore`) for the keyboard.
struct AdaptiveRulesSettingsSection: View {
    @Binding var revision: Int
    @State private var editing: AdaptiveRule?
    @State private var isNew = false

    private var isOn: Bool {
        _ = revision
        return AdaptiveRuleStore().isEnabled
    }

    private var rules: [AdaptiveRule] {
        _ = revision
        return AdaptiveRuleStore().rules
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsToggleRow(
                title: String(localized: "Adaptive rules"),
                detail: String(localized: "Change a few keyboard settings by field, orientation, width or language, only while a rule matches"),
                isOn: Binding(
                    get: { isOn },
                    set: { value in
                        AdaptiveRuleStore().isEnabled = value
                        revision += 1
                    }
                )
            )

            if isOn {
                let all = rules
                ForEach(Array(all.enumerated()), id: \.element.id) { index, rule in
                    SettingsDivider()
                    HStack(spacing: 0) {
                        Button {
                            isNew = false
                            editing = rule
                        } label: {
                            AdaptiveRuleRow(rule: rule)
                        }
                        .buttonStyle(.plain)
                        if all.count > 1 {
                            moveButton(rule, by: -1, enabled: index > 0)
                            moveButton(rule, by: 1, enabled: index < all.count - 1)
                                .padding(.trailing, 8)
                        }
                    }
                }
                SettingsDivider()
                Button {
                    isNew = true
                    editing = AdaptiveRule(name: "")
                } label: {
                    Label(String(localized: "Add rule"), systemImage: "plus")
                        .font(.body)
                        .foregroundStyle(HexTheme.textBase)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(rules.count >= AdaptiveRuleStore.limit)
                if rules.count > 1 {
                    Text("Where two rules change the same setting, the lower one wins. The arrows move a rule up or down.")
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .onAppear {
            // `settings-experiments-on-rules-edit`: the first rule's editor, open.
            if SettingsSnapshotFixture.scene?.hasSuffix("-rules-edit") == true { editing = rules.first }
        }
        .sheet(item: $editing) { rule in
            AdaptiveRuleEditSheet(
                rule: rule,
                isNew: isNew,
                onSave: { saved in
                    var all = AdaptiveRuleStore().rules
                    if let index = all.firstIndex(where: { $0.id == saved.id }) {
                        all[index] = saved
                    } else {
                        all.append(saved)
                    }
                    AdaptiveRuleStore().rules = all
                    revision += 1
                },
                onDelete: {
                    AdaptiveRuleStore().rules = AdaptiveRuleStore().rules.filter { $0.id != rule.id }
                    revision += 1
                }
            )
        }
    }
}

extension AdaptiveRulesSettingsSection {
    private func moveButton(_ rule: AdaptiveRule, by step: Int, enabled: Bool) -> some View {
        Button {
            AdaptiveRuleStore().move(rule.id, by: step)
            revision += 1
        } label: {
            Image(systemName: step < 0 ? "chevron.up" : "chevron.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(enabled ? HexTheme.textBase : HexTheme.textMuted.opacity(0.4))
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(step < 0 ? String(localized: "Move \(rule.name) up") : String(localized: "Move \(rule.name) down"))
    }
}

private struct AdaptiveRuleRow: View {
    let rule: AdaptiveRule
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.name)
                    .font(.body)
                    .foregroundStyle(rule.isOn ? HexTheme.textBase : HexTheme.textMuted)
                Text(rule.summary)
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// One rule: its name, when it applies and what it changes.
private struct AdaptiveRuleEditSheet: View {
    let isNew: Bool
    let onSave: (AdaptiveRule) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rule: AdaptiveRule

    init(rule: AdaptiveRule, isNew: Bool, onSave: @escaping (AdaptiveRule) -> Void, onDelete: @escaping () -> Void) {
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        _rule = State(initialValue: rule)
    }

    private var edited: AdaptiveRule {
        var copy = rule
        copy.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy.clamped
    }

    private var isValid: Bool { !edited.name.isEmpty && edited.overrides.count > 0 }

    private static let onOff: [(Bool?, String)] = [
        (nil, String(localized: "Keep")), (true, String(localized: "On")), (false, String(localized: "Off")),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsCard {
                        TextField(String(localized: "Name"), text: $rule.name)
                            .font(.body)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 50)
                            .accessibilityLabel(String(localized: "Name"))
                        SettingsDivider()
                        SettingsToggleRow(title: String(localized: "Rule on"), isOn: $rule.isOn)
                    }

                    heading(String(localized: "When"))
                    SettingsCard {
                        choice(String(localized: "Field"), [(nil, String(localized: "Any field"))]
                            + AdaptiveRule.Field.allCases.map { ($0, $0.label) }, $rule.field)
                        SettingsDivider()
                        choice(String(localized: "Orientation"), [(nil, String(localized: "Any"))]
                            + AdaptiveRule.Orientation.allCases.map { ($0, $0.label) }, $rule.orientation)
                        SettingsDivider()
                        choice(String(localized: "Width"), [(nil, String(localized: "Any"))]
                            + AdaptiveRule.Width.allCases.map { ($0, $0.label) }, $rule.width)
                        SettingsDivider()
                        choice(String(localized: "Language"), [(nil, String(localized: "Any"))]
                            + Self.languages(including: rule.language).map { ($0.rawValue, $0.displayName) }, $rule.language)
                    }
                    footer(String(localized: "Wide is an iPad, an unfolded phone or a turned iPhone. A rule with nothing chosen here always applies."))

                    heading(String(localized: "Then"))
                    SettingsCard {
                        choice(String(localized: "Autocorrect"), Self.onOff, $rule.autocorrect)
                        SettingsDivider()
                        choice(String(localized: "Auto-capitalization"), Self.onOff, $rule.autoCapitalization)
                        SettingsDivider()
                        choice(String(localized: "Swipe typing"), Self.onOff, $rule.swipeTyping)
                        SettingsDivider()
                        choice(String(localized: "Number row"), Self.onOff, $rule.numberRow)
                        if SidekickSettings().isEnabled || rule.sidekickPlacement != nil {
                            SettingsDivider()
                            choice(String(localized: "Sidekick placement"), [(nil, String(localized: "Keep"))]
                                + SidekickPlacement.allCases.map { ($0.rawValue, $0.label) }, Binding(
                                    // An older rule's "slide" shows as what it does now.
                                    get: { rule.sidekickPlacement.flatMap(SidekickPlacement.init(saved:))?.rawValue },
                                    set: { rule.sidekickPlacement = $0 }
                                ))
                        }
                    }
                    footer(String(localized: "Keep leaves a setting as it is in Settings. Nothing is saved over: the setting comes back once the rule stops matching."))

                    if !isNew {
                        SettingsCard {
                            Button(role: .destructive) {
                                onDelete()
                                dismiss()
                            } label: {
                                Text("Delete rule")
                                    .font(.body)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 13)
                                    .contentShape(Rectangle())
                            }
                        }
                    }
                }
                .frame(maxWidth: HexLayout.compactColumn)
                .padding(.horizontal, HexTheme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(HexTheme.bgDeep.ignoresSafeArea())
            .navigationTitle(isNew ? "New rule" : "Edit rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(HexTheme.bgDeep, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(edited)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    /// Your keyboard languages, and the rule's own if it's no longer one of them.
    private static func languages(including stored: String?) -> [KeyboardLanguage] {
        var list = LanguageSettings().keyboardLanguages
        if let stored, let language = KeyboardLanguage(rawValue: stored), !list.contains(language) { list.append(language) }
        return list
    }

    private func heading(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(HexTheme.textMuted)
            .padding(.horizontal, 4)
            .padding(.top, 4)
    }

    private func footer(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(HexTheme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func choice<T: Hashable>(_ title: String, _ options: [(T?, String)], _ selection: Binding<T?>) -> some View {
        let current = options.first { $0.0 == selection.wrappedValue }?.1 ?? options[0].1
        return SettingsAdaptiveRow(title: title) {
            Menu {
                ForEach(options.indices, id: \.self) { index in
                    let option = options[index]
                    Button {
                        selection.wrappedValue = option.0
                    } label: {
                        if option.0 == selection.wrappedValue {
                            Label(option.1, systemImage: "checkmark")
                        } else {
                            Text(option.1)
                        }
                    }
                }
            } label: {
                SettingsMenuValue(value: current)
            }
            .accessibilityLabel(title)
            .accessibilityValue(current)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(minHeight: 50)
    }
}

extension AdaptiveRule.Field {
    var label: String {
        switch self {
        case .text: String(localized: "Text")
        case .search: String(localized: "Search")
        case .url: String(localized: "Web address")
        case .email: String(localized: "Email")
        case .number: String(localized: "Numbers")
        }
    }
}

extension AdaptiveRule.Orientation {
    var label: String {
        switch self {
        case .portrait: String(localized: "Portrait")
        case .landscape: String(localized: "Landscape")
        }
    }
}

extension AdaptiveRule.Width {
    var label: String {
        switch self {
        case .narrow: String(localized: "Narrow")
        case .wide: String(localized: "Wide")
        }
    }
}

extension AdaptiveRule {
    /// "Landscape · Wide: Number row off, Swipe typing off".
    var summary: String {
        let when = [
            field?.label, orientation?.label, width?.label,
            language.flatMap(KeyboardLanguage.init(rawValue:))?.displayName,
        ].compactMap { $0 }
        func onOff(_ name: String, _ value: Bool?) -> String? {
            value.map { $0 ? String(localized: "\(name) on") : String(localized: "\(name) off") }
        }
        let then = [
            onOff(String(localized: "Autocorrect"), autocorrect),
            onOff(String(localized: "Auto-capitalization"), autoCapitalization),
            onOff(String(localized: "Swipe typing"), swipeTyping),
            onOff(String(localized: "Number row"), numberRow),
            sidekickPlacement.flatMap(SidekickPlacement.init(saved:)).map { String(localized: "Sidekick: \($0.label)") },
        ].compactMap { $0 }
        let condition = when.isEmpty ? String(localized: "Always") : when.joined(separator: " · ")
        return "\(condition): \(then.joined(separator: ", "))"
    }
}
