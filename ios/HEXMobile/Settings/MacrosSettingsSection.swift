import SwiftUI

/// The macros (Settings › Labs › Sidekick) Sidekick's Macros panel and a custom layout's keys type,
/// each opening an editor. They live in the App Group (`KeyboardMacroStore`) for the keyboard to
/// read.
struct MacrosSettingsSection: View {
    static let anchor = "macros"
    @Binding var revision: Int
    @State private var editing: KeyboardMacro?
    @State private var isNew = false

    private var macros: [KeyboardMacro] {
        _ = revision
        return KeyboardMacroStore().macros
    }

    var body: some View {
        SettingsSectionHeader(title: "Macros")
            .settingsSearchTarget(String(localized: "Macros"))
            .id(Self.anchor)

        SettingsCard {
            ForEach(macros) { macro in
                Button {
                    isNew = false
                    editing = macro
                } label: {
                    MacroRow(macro: macro)
                }
                .buttonStyle(.plain)
                SettingsDivider()
            }
            Button {
                isNew = true
                editing = KeyboardMacro(name: "", text: "")
            } label: {
                Label(String(localized: "Add macro"), systemImage: "plus")
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(macros.count >= KeyboardMacroStore.limit)
        }
        .onAppear {
            // `settings-sidekick-on-macros-edit`: the Uppercase starter's editor, open.
            if SettingsSnapshotFixture.scene?.hasSuffix("-macros-edit") == true { editing = macros.last }
        }
        .sheet(item: $editing) { macro in
            MacroEditSheet(macro: macro, isNew: isNew) { revision += 1 }
        }
    }
}

struct MacroRow: View {
    let macro: KeyboardMacro
    /// In place of the macro's name.
    var title: String?
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title ?? macro.name)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                Text(macro.runsScript ? "ƒ  " + macro.text : macro.text)
                    .font(.footnote.monospaced())
                    .foregroundStyle(HexTheme.textMuted)
                    .lineLimit(1)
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
    }
}

/// One macro's name, text, shortcut and optional script, with what it would type now.
struct MacroEditSheet: View {
    let isNew: Bool
    /// The macro was saved or deleted.
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var macro: KeyboardMacro
    @State private var script: String
    @State private var shortcut: String
    @State private var tryResult: String?
    @State private var trySelection = String(localized: "hello world")

    init(macro: KeyboardMacro, isNew: Bool, onChange: @escaping () -> Void) {
        self.isNew = isNew
        self.onChange = onChange
        _macro = State(initialValue: macro)
        _script = State(initialValue: macro.script ?? "")
        _shortcut = State(initialValue: macro.shortcut ?? "")
    }

    private var edited: KeyboardMacro {
        var copy = macro
        copy.name = macro.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.script = script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : script
        copy.shortcut = shortcut
        if copy.name.isEmpty { copy.name = shortcut.trimmingCharacters(in: .whitespacesAndNewlines) }
        return copy.clamped
    }

    /// Why the shortcut can't be saved; nil when it can, or is empty.
    private var shortcutProblem: String? {
        guard !shortcut.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let typed = TypedShortcuts.normalized(shortcut) else {
            return String(localized: "Use 2 to 32 characters without spaces")
        }
        if !edited.text.isEmpty || edited.runsScript, !TypedShortcuts.canExpand(edited) {
            return String(localized: "A macro with a script or {clipboard} can't have a shortcut")
        }
        let taken = KeyboardMacroStore().macros.first {
            $0.id != macro.id && $0.shortcut?.caseInsensitiveCompare(typed) == .orderedSame
        }
        return taken.map { String(localized: "\($0.name) already has this shortcut") }
    }

    private var isValid: Bool {
        shortcutProblem == nil && !edited.name.isEmpty && (!edited.text.isEmpty || edited.runsScript)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsCard {
                        TextField(String(localized: "Name"), text: $macro.name)
                            .font(.body)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 50)
                            .accessibilityLabel(String(localized: "Name"))
                    }

                    if FullKeyboardSettings().typedShortcuts || macro.shortcut != nil {
                        shortcutField
                    }

                    editor(
                        title: String(localized: "Text"),
                        text: $macro.text,
                        footer: String(localized: "{date}, {time}, {selection} and {clipboard} are filled in as it types, and {cursor} is where the cursor stays. {date:yyyy-MM-dd} takes any date pattern. {clipboard} needs Full Access.")
                    )

                    editor(
                        title: String(localized: "Script (optional)"),
                        text: $script,
                        footer: String(localized: "JavaScript defining function transform(text, context), as in Hex for Mac. It gets the filled-in text and returns what to type. context has selection, before, after, clipboard, language and date. It stops after a second."),
                        monospaced: true
                    )

                    trySection

                    if !isNew {
                        SettingsCard {
                            Button(role: .destructive) {
                                KeyboardMacroStore().remove(macro.id)
                                onChange()
                                dismiss()
                            } label: {
                                Text("Delete macro")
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
            .navigationTitle(isNew ? "New macro" : "Edit macro")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(HexTheme.bgDeep, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        KeyboardMacroStore().put(edited)
                        onChange()
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
        }
    }

    private var shortcutField: some View {
        VStack(alignment: .leading, spacing: 6) {
            SettingsCard {
                TextField(String(localized: "Shortcut, such as adr"), text: $shortcut)
                    .font(.body)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 16)
                    .frame(minHeight: 50)
                    .accessibilityLabel(String(localized: "Shortcut"))
                    .accessibilityIdentifier("macro-shortcut")
            }
            Text(shortcutProblem ?? String(localized: "Type it and press space, and the text goes in. The cursor stays after the text."))
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    private func editor(title: String, text: Binding<String>, footer: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
                .padding(.horizontal, 4)
            SettingsCard {
                TextEditor(text: text)
                    .font(monospaced ? .callout.monospaced() : .body)
                    .autocorrectionDisabled(monospaced)
                    .textInputAutocapitalization(monospaced ? .never : .sentences)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: monospaced ? 120 : 80)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .accessibilityLabel(title)
            }
            Text(footer)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
        }
    }

    /// Runs the macro as the keyboard would, on a sample selection, with no field to type into.
    private var trySection: some View {
        SettingsCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField(String(localized: "Sample selection"), text: $trySelection)
                        .font(.callout)
                        .accessibilityLabel(String(localized: "Sample selection"))
                    Button("Try it", action: runTry)
                        .font(.subheadline.weight(.medium))
                        .disabled(!isValid)
                }
                if let tryResult {
                    Text(tryResult)
                        .font(.callout.monospaced())
                        .foregroundStyle(HexTheme.textBase)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private func runTry() {
        let macro = edited
        let context = KeyboardMacroContext(selection: trySelection, language: Locale.current.identifier)
        let expanded = KeyboardMacroExpander.expand(macro.text, context)
        func show(_ text: String) {
            let (typed, back) = KeyboardMacroExpander.cursorSplit(text)
            tryResult = back > 0 ? String(typed.dropLast(back)) + "▏" + String(typed.suffix(back)) : typed
        }
        guard macro.runsScript, let source = macro.script else { return show(expanded) }
        KeyboardMacroScript.run(source, text: expanded, context: context.script) { outcome in
            switch outcome {
            case .text(let text): show(text ?? String(localized: "(types nothing)"))
            case .failed(let error): tryResult = error
            case .timedOut: tryResult = String(localized: "Took longer than a second and was stopped")
            }
        }
    }
}
