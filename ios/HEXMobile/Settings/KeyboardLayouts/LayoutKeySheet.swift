import SwiftUI

/// One key of the layout being edited: what a tap types, what the keycap shows, what holding it
/// offers (space-separated), whether it opens a page instead, and buttons to move it along its
/// row or to the next row, or remove it.
struct LayoutKeySheet: View {
    @Binding var layout: CustomKeyboardLayout
    @State var position: LayoutKeyPosition
    @State private var output = ""
    @State private var label = ""
    @State private var alternates = ""
    @State private var opens: KeyboardLayer?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if opens == nil {
                        TextField(String(localized: "Types"), text: $output)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: output) { _, _ in save() }
                    }
                    TextField(String(localized: "Label (optional)"), text: $label)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: label) { _, _ in save() }
                } footer: {
                    Text("What a tap types; shift types it in capitals. The label is what the key shows, if different.")
                }
                Section {
                    TextField(String(localized: "é è ê ë"), text: $alternates)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onChange(of: alternates) { _, _ in save() }
                } header: {
                    Text("Long press")
                } footer: {
                    Text("Separate them with spaces. Leave empty to keep the language's own.")
                }
                Section {
                    Picker(String(localized: "Tap"), selection: $opens) {
                        Text("Types its text").tag(KeyboardLayer?.none)
                        ForEach(layout.pages.filter { $0.id != position.page }, id: \.id) { page in
                            Text(String(localized: "Opens \(LayoutPages.name(of: page))")).tag(KeyboardLayer?.some(page.id))
                        }
                    }
                    .onChange(of: opens) { _, page in
                        if let page, label.isEmpty, output.isEmpty {
                            label = layout.page(page).map(LayoutPages.name(of:)) ?? ""
                        }
                        save()
                    }
                } footer: {
                    Text("A key that opens a page shows its label and types nothing.")
                }
                Section {
                    HStack {
                        moveButton("arrow.left", String(localized: "Move left"), by: -1)
                        moveButton("arrow.right", String(localized: "Move right"), by: 1)
                        moveButton("arrow.up", String(localized: "Move up a row"), rows: -1)
                        moveButton("arrow.down", String(localized: "Move down a row"), rows: 1)
                    }
                    .buttonStyle(.borderless)
                    Button(String(localized: "Remove key"), role: .destructive) {
                        LayoutKeyEdits.remove(position, from: &layout)
                        dismiss()
                    }
                }
            }
            .navigationTitle(output.isEmpty && label.isEmpty ? String(localized: "New key") : String(localized: "Key \(label.isEmpty ? output : label)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done")) { dismiss() }
                }
            }
            .onAppear(perform: load)
            .onDisappear {
                // A key left typing nothing goes.
                if output.trimmingCharacters(in: .whitespaces).isEmpty, opens == nil { LayoutKeyEdits.remove(position, from: &layout) }
            }
        }
    }

    private func moveButton(_ icon: String, _ title: String, by step: Int = 0, rows: Int = 0) -> some View {
        Button {
            position = LayoutKeyEdits.move(position, by: step, rows: rows, in: &layout)
        } label: {
            Image(systemName: icon)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .accessibilityLabel(Text(title))
    }

    private func load() {
        let keys = LayoutKeyEdits.keys(layout, page: position.page, row: position.row)
        guard keys.indices.contains(position.index) else { return }
        let key = keys[position.index]
        opens = key.action?.page
        output = opens == nil ? key.output : ""
        label = key.label ?? ""
        alternates = (key.alternates ?? []).joined(separator: " ")
    }

    private func save() {
        var keys = LayoutKeyEdits.keys(layout, page: position.page, row: position.row)
        guard keys.indices.contains(position.index) else { return }
        let list = alternates.split(whereSeparator: \.isWhitespace).map(String.init)
        // A page key types nothing: its output is its label, which the keyboard draws.
        let typed = opens == nil ? output.lowercased() : (label.isEmpty ? "⋯" : label)
        keys[position.index] = CustomKeyboardLayout.Key(
            output: String(typed.prefix(CustomKeyboardLayout.maxOutputLength)),
            label: label.isEmpty ? nil : label,
            alternates: list.isEmpty || opens != nil ? nil : list,
            action: opens.map(KeyAction.page)
        )
        LayoutKeyEdits.set(keys, in: &layout, page: position.page, row: position.row)
    }
}
