import SwiftUI
import UIKit

/// Sidekick's panels (Settings › Labs › Sidekick), in the order of their tabs: each moves, hides,
/// and, when it's a script, opens an editor with a live preview. The scripts live in the App
/// Group (`KeyboardPanelStore`), the order and what's hidden in `SidekickSettings`.
struct PanelsSettingsSection: View {
    @Binding var revision: Int
    @State private var editing: KeyboardPanel?
    @State private var isNew = false

    private var scripts: [KeyboardPanel] {
        _ = revision
        return KeyboardPanelStore().panels
    }

    private var panels: [SidekickPanel] {
        SidekickSettings().ordered(scripts: scripts)
    }

    var body: some View {
        SettingsSectionHeader(title: "Panels")
            .settingsSearchTarget(String(localized: "Panels"))

        SettingsCard {
            let panels = panels
            let hidden = SidekickSettings().hidden
            ForEach(Array(panels.enumerated()), id: \.element.id) { index, panel in
                if index > 0 { SettingsDivider() }
                SidekickPanelRow(
                    panel: panel,
                    isShown: !hidden.contains(panel.id),
                    // The last one showing can't go.
                    canHide: panels.filter { !hidden.contains($0.id) }.count > 1,
                    onEdit: scripts.first { $0.id == panel.id.scriptID }.map { script in
                        {
                            isNew = false
                            editing = script
                        }
                    },
                    onMoveUp: index > 0 ? { move(panels, index, to: index - 1) } : nil,
                    onMoveDown: index < panels.count - 1 ? { move(panels, index, to: index + 1) } : nil,
                    onShow: { shown in
                        var next = hidden
                        if shown { next.remove(panel.id) } else { next.insert(panel.id) }
                        SidekickSettings().hidden = next
                        revision += 1
                    }
                )
            }
            SettingsDivider()
            Button {
                isNew = true
                editing = KeyboardPanel(name: "", script: KeyboardPanel.template)
            } label: {
                Label(String(localized: "Add panel"), systemImage: "plus")
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(scripts.count >= KeyboardPanelStore.limit)
        }
        .onAppear {
            // `settings-sidekick-on-panels-edit`: the Calculator's editor, open.
            if SettingsSnapshotFixture.scene?.hasSuffix("-panels-edit") == true { editing = scripts.first }
            // `settings-sidekick-on-panels-broken-edit`: the Loop panel's editor, open.
            if SettingsSnapshotFixture.scene?.hasSuffix("-panels-broken-edit") == true { editing = scripts.last }
        }
        .sheet(item: $editing) { panel in
            PanelEditSheet(
                panel: panel,
                isNew: isNew,
                onSave: { saved in
                    var all = KeyboardPanelStore().panels
                    if let index = all.firstIndex(where: { $0.id == saved.id }) {
                        all[index] = saved
                    } else {
                        all.append(saved)
                    }
                    KeyboardPanelStore().panels = all
                    revision += 1
                },
                onDelete: {
                    KeyboardPanelStore().panels = KeyboardPanelStore().panels.filter { $0.id != panel.id }
                    revision += 1
                }
            )
        }
    }

    private func move(_ panels: [SidekickPanel], _ index: Int, to place: Int) {
        var ids = panels.map(\.id)
        ids.swapAt(index, place)
        SidekickSettings().setOrder(ids)
        revision += 1
    }
}

/// A panel in Settings' list: its tab's symbol and name, the arrows that move it, and whether it shows.
private struct SidekickPanelRow: View {
    let panel: SidekickPanel
    let isShown: Bool
    let canHide: Bool
    let onEdit: (() -> Void)?
    let onMoveUp: (() -> Void)?
    let onMoveDown: (() -> Void)?
    let onShow: (Bool) -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let onEdit {
                Button(action: onEdit) { label(showsChevron: true) }
                    .buttonStyle(.plain)
                    .accessibilityHint(String(localized: "Edits this panel"))
            } else {
                label(showsChevron: false)
            }
            arrow("chevron.up", String(localized: "Move \(panel.name) up"), onMoveUp)
            arrow("chevron.down", String(localized: "Move \(panel.name) down"), onMoveDown)
            Toggle(String(localized: "Show \(panel.name)"), isOn: Binding(get: { isShown }, set: onShow))
                .labelsHidden()
                .tint(HexTheme.success)
                .disabled(isShown && !canHide)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }

    private func label(showsChevron: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: panel.symbol)
                .font(.body)
                .foregroundStyle(HexTheme.textMuted)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(panel.name)
                .font(.body)
                .foregroundStyle(isShown ? HexTheme.textBase : HexTheme.textMuted)
                .lineLimit(1)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(HexTheme.textFaint)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 4)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
    }

    private func arrow(_ symbol: String, _ label: String, _ action: (() -> Void)?) -> some View {
        Button { action?() } label: {
            Image(systemName: symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(action == nil ? HexTheme.textFaint.opacity(0.4) : HexTheme.textMuted)
                .frame(width: 30, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityLabel(label)
    }
}

/// One panel's name and script, with the panel as the keyboard would draw it.
private struct PanelEditSheet: View {
    let isNew: Bool
    let onSave: (KeyboardPanel) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var panel: KeyboardPanel
    /// The script the preview runs; Run preview takes the editor's.
    @State private var previewed: KeyboardPanel
    @State private var typed = ""

    init(panel: KeyboardPanel, isNew: Bool, onSave: @escaping (KeyboardPanel) -> Void, onDelete: @escaping () -> Void) {
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        _panel = State(initialValue: panel)
        _previewed = State(initialValue: panel)
    }

    private var edited: KeyboardPanel {
        var copy = panel
        copy.name = panel.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return copy.clamped
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SettingsCard {
                        TextField(String(localized: "Name"), text: $panel.name)
                            .font(.body)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 50)
                            .accessibilityLabel(String(localized: "Name"))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Preview")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(HexTheme.textMuted)
                            Spacer()
                            Button(String(localized: "Run preview")) {
                                typed = ""
                                previewed = KeyboardPanel(id: UUID(), name: edited.name, script: panel.script)
                            }
                            .font(.subheadline.weight(.medium))
                        }
                        .padding(.horizontal, 4)
                        PanelPreview(panel: previewed, isDark: colorScheme == .dark) { typed += $0 }
                            .id(previewed.id)
                            .frame(height: 330)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        Text(typed.isEmpty ? String(localized: "What the panel types shows here.") : String(localized: "Typed: \(typed)"))
                            .font(.footnote.monospaced())
                            .foregroundStyle(HexTheme.textMuted)
                            .padding(.horizontal, 4)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Script")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(HexTheme.textMuted)
                            .padding(.horizontal, 4)
                        SettingsCard {
                            TextEditor(text: $panel.script)
                                .font(.caption.monospaced())
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .scrollContentBackground(.hidden)
                                .frame(minHeight: 260)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .accessibilityLabel(String(localized: "Script"))
                        }
                        Text("JavaScript. view(state, context) returns the panel: text, button, row, column and grid nodes. A button's action calls action(state, id, context), which returns the next state; insert: types its text. insert(text) types too. initial() gives the first state. Each call stops after a second.")
                            .font(.footnote)
                            .foregroundStyle(HexTheme.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }

                    if !isNew {
                        SettingsCard {
                            Button(role: .destructive) {
                                onDelete()
                                dismiss()
                            } label: {
                                Text("Delete panel")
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
            .navigationTitle(isNew ? "New panel" : "Edit panel")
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
                    .disabled(edited.name.isEmpty)
                }
            }
        }
    }
}

/// The keyboard's own panel view and runtime, on a keyboard-coloured backdrop, keeping no state.
private struct PanelPreview: UIViewRepresentable {
    let panel: KeyboardPanel
    let isDark: Bool
    let onInsert: (String) -> Void

    final class Coordinator {
        var session: KeyboardPanelSession?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let session = KeyboardPanelSession(store: KeyboardPanelStore(defaults: nil))
        session.keepsState = false
        session.onInsert = onInsert
        context.coordinator.session = session
        let backdrop = UIView()
        backdrop.backgroundColor = FullKeyboardPalette(isDark: isDark).backdrop
        session.view.palette = FullKeyboardPalette(isDark: isDark)
        session.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backdrop.addSubview(session.view)
        session.show(panel)
        return backdrop
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.session?.onInsert = onInsert
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.session?.end()
    }
}
