import SwiftUI

/// Settings › Typing and gestures › Shortcuts (Labs › Shortcuts as you type): how many macros go
/// in as you type, opening their page.
struct TypedShortcutsRow: View {
    @Binding var revision: Int
    @State private var showsPage = SettingsSnapshotFixture.opensTypedShortcuts

    private var count: Int {
        _ = revision
        return KeyboardMacroStore().macros.filter { $0.shortcut != nil }.count
    }

    var body: some View {
        Button {
            showsPage = true
        } label: {
            HStack(spacing: 12) {
                SettingsRowLabel(
                    title: String(localized: "Shortcuts"),
                    detail: count == 0 ? String(localized: "None yet") : String(localized: "\(count) shortcuts")
                )
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HexTheme.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $showsPage) { TypedShortcutsPage(revision: $revision) }
    }
}

/// The macros that have a shortcut, each opening the macro editor. Any other macro
/// (Settings › Sidekick) takes one there.
private struct TypedShortcutsPage: View {
    @Binding var revision: Int
    @State private var editing: KeyboardMacro?
    @State private var isNew = false

    private var macros: [KeyboardMacro] {
        _ = revision
        return KeyboardMacroStore().macros
    }

    var body: some View {
        SettingsPageScaffold(title: "Shortcuts") {
            SettingsCard {
                ForEach(macros.filter { $0.shortcut != nil }) { macro in
                    Button {
                        isNew = false
                        editing = macro
                    } label: {
                        MacroRow(macro: macro, title: macro.shortcut ?? macro.name)
                    }
                    .buttonStyle(.plain)
                    SettingsDivider()
                }
                Button {
                    isNew = true
                    editing = KeyboardMacro(name: "", text: "")
                } label: {
                    Label(String(localized: "Add shortcut"), systemImage: "plus")
                        .font(.body)
                        .foregroundStyle(HexTheme.textBase)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(macros.count >= KeyboardMacroStore.limit)
            }
            Text("Type a shortcut and press space, and its text goes in. Shortcuts are macros, so Sidekick lists them too, and its macros can have shortcuts.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
            KeyboardPracticeField()
        }
        .sheet(item: $editing) { macro in
            MacroEditSheet(macro: macro, isNew: isNew) { revision += 1 }
        }
    }
}
