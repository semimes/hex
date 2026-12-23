import SwiftUI

/// Settings › Labs › Macros (off by default): the switch, and while it's on the macros the
/// bar's Macros tool types, each opening an editor. They live in the App Group
/// (`KeyboardMacroStore`) for the keyboard to read.
struct MacrosSettingsSection: View {
    static let anchor = "macros"
    @Binding var revision: Int
    @State private var editing: KeyboardMacro?
    @State private var isNew = false

    private var isOn: Bool {
        _ = revision
        return FullKeyboardSettings().macros
    }

    private var macros: [KeyboardMacro] {
        _ = revision
        return KeyboardMacroStore().macros
    }

    var body: some View {
        SettingsSectionHeader(title: "Macros")
            .id(Self.anchor)

        SettingsCard {
            SettingsToggleRow(
                title: String(localized: "Macros"),
                detail: String(localized: "A Macros tool in the bar types saved text, with the date, time, selection or clipboard filled in, or runs your own script"),
                overrideReason: FullKeyboardSettings().barTools ? nil : String(localized: "Requires Tools in the bar"),
                allowsTurningOffWhenOverridden: true,
                isOn: Binding(
                    get: { isOn },
                    set: { value in
                        FullKeyboardSettings().macros = value
                        revision += 1
                    }
                )
            )

            if isOn {
                ForEach(macros) { macro in
                    SettingsDivider()
                    Button {
                        isNew = false
                        editing = macro
                    } label: {
                        MacroRow(macro: macro)
                    }
                    .buttonStyle(.plain)
                }
                SettingsDivider()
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
        }
        .onAppear {
            // `settings-experiments-on-macros-edit`: the Uppercase starter's editor, open.
            if SettingsSnapshotFixture.scene?.hasSuffix("-macros-edit") == true { editing = macros.last }
        }
        .sheet(item: $editing) { macro in
            MacroEditSheet(
                macro: macro,
                isNew: isNew,
                onSave: { saved in
                    var all = KeyboardMacroStore().macros
                    if let index = all.firstIndex(where: { $0.id == saved.id }) {
                        all[index] = saved
                    } else {
                        all.append(saved)
                    }
                    KeyboardMacroStore().macros = all
                    revision += 1
                },
                onDelete: {
                    KeyboardMacroStore().macros = KeyboardMacroStore().macros.filter { $0.id != macro.id }
                    revision += 1
                }
            )
        }
    }
}

private struct MacroRow: View {
    let macro: KeyboardMacro
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(macro.name)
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

/// One macro's name, text and optional script, with what it would type now.
private struct MacroEditSheet: View {
    let isNew: Bool
    let onSave: (KeyboardMacro) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var macro: KeyboardMacro
    @State private var script: String
    @State private var tryResult: String?
    @State private var trySelection = String(localized: "hello world")

    init(macro: KeyboardMacro, isNew: Bool, onSave: @escaping (KeyboardMacro) -> Void, onDelete: @escaping () -> Void) {
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        _macro = State(initialValue: macro)
        _script = State(initialValue: macro.script ?? "")
    }

    private var edited: KeyboardMacro {
        var copy = macro
        copy.name = macro.name.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.script = script.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : script
        return copy.clamped
    }

    private var isValid: Bool {
        !edited.name.isEmpty && (!edited.text.isEmpty || edited.runsScript)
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
                                onDelete()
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
                        onSave(edited)
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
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
