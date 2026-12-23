import SwiftUI

/// Where a key sits in the layout being edited: its page, and `row` -2 (the top row,
/// `KeyboardLayout.numberRowIndex`) or 0 to 2.
struct LayoutKeyPosition: Hashable, Identifiable {
    let page: KeyboardLayer
    let row: Int
    let index: Int
    var id: String { "\(page.savedName).\(row).\(index)" }
}

/// Settings › Keyboard › Layouts › a layout: its name, a live preview of the page being edited,
/// the pages (letters, 123, #+= and your own), and the page's rows as tiles. Tapping a key edits
/// it (what it types, what it shows, its long-press alternates, what it does, where it sits);
/// + adds one; a top row above the page can be added and taken away. Every change is saved as
/// it is made, and the preview follows.
struct LayoutEditorPage: View {
    @State var layout: CustomKeyboardLayout
    @State private var page: KeyboardLayer = SettingsSnapshotFixture.opensKeyboardLayouts == "layout-editor-page"
        ? LayoutEditorFixture.pageLayer : .letters
    @State private var editing: LayoutKeyPosition? = SettingsSnapshotFixture.opensKeyboardLayouts == "layout-key"
        ? LayoutKeyPosition(page: .letters, row: 0, index: 2) : nil
    @State private var confirmsDelete = false
    @State private var inUse = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsPageScaffold(title: LocalizedStringKey(layout.name)) {
            LayoutPreview(layout: layout, page: page)

            pagePicker

            SettingsCard {
                if let top = layout.page(page)?.topRow {
                    rowEditor(title: String(localized: "Top row"), keys: top, row: KeyboardLayout.numberRowIndex)
                    SettingsDivider()
                }
                let rows = layout.materialized(page).page(page)?.rows ?? []
                ForEach(0..<3, id: \.self) { row in
                    rowEditor(title: String(localized: "Row \(row + 1)"), keys: rows.indices.contains(row) ? rows[row] : [], row: row)
                    if row < 2 { SettingsDivider() }
                }
            }
            Text(footer)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .padding(.horizontal, 16)

            SettingsCard {
                Button {
                    var page = layout.page(self.page) ?? .init(id: self.page)
                    page.topRow = page.topRow == nil ? KeyboardLayout.numberRowDigits.map { .init(output: $0) } : nil
                    layout.pages = layout.pages.map { $0.id == page.id ? page : $0 }
                } label: {
                    SettingsLinkLabel(
                        title: layout.page(page)?.topRow == nil ? String(localized: "Add top row") : String(localized: "Remove top row"),
                        trailingIcon: layout.page(page)?.topRow == nil ? "plus" : "minus"
                    )
                }
                .buttonStyle(.plain)
                if case .custom = page {
                    SettingsDivider()
                    HStack(spacing: 12) {
                        Text("Page name")
                            .font(.body)
                            .foregroundStyle(HexTheme.textBase)
                        TextField(String(localized: "Name"), text: pageName)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(HexTheme.textMuted)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 50)
                    SettingsDivider()
                    Button {
                        layout.removePage(page)
                        page = .letters
                    } label: {
                        Text("Delete page")
                            .font(.body)
                            .foregroundStyle(HexTheme.danger)
                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                            .padding(.horizontal, 16)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if page != .letters, layout.page(page)?.rows != nil {
                    SettingsDivider()
                    Button {
                        layout.pages = layout.pages.map { $0.id == page ? .init(id: page) : $0 }
                    } label: {
                        SettingsLinkLabel(title: String(localized: "Back to the built-in page"), trailingIcon: "arrow.uturn.backward")
                    }
                    .buttonStyle(.plain)
                }
            }

            SettingsSectionHeader(title: "Layout")
            SettingsCard {
                HStack(spacing: 12) {
                    Text("Name")
                        .font(.body)
                        .foregroundStyle(HexTheme.textBase)
                    TextField(String(localized: "Name"), text: $layout.name)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(HexTheme.textMuted)
                        .submitLabel(.done)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                SettingsDivider()
                SettingsToggleRow(
                    title: String(localized: "Use for \(layout.language.displayName)"),
                    detail: String(localized: "Autocorrect and accents still follow the language"),
                    isOn: Binding(get: { inUse }, set: { use($0) })
                )
                SettingsDivider()
                ShareLink(item: LayoutFiles.url(for: KeyboardSetupFile(layouts: [layout]), name: layout.name)) {
                    SettingsLinkLabel(title: String(localized: "Export layout"), trailingIcon: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
                SettingsDivider()
                Button {
                    confirmsDelete = true
                } label: {
                    Text("Delete layout")
                        .font(.body)
                        .foregroundStyle(HexTheme.danger)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .confirmationDialog(String(localized: "Delete \(layout.name)?"), isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button(String(localized: "Delete"), role: .destructive) {
                CustomLayoutStore().delete(id: layout.id)
                dismiss()
            }
        } message: {
            Text("\(layout.language.displayName) goes back to \(layout.language.layoutName(layout.base)).")
        }
        .sheet(item: $editing) { position in
            LayoutKeySheet(layout: $layout, position: position)
                .presentationDetents([.medium, .large])
        }
        .onAppear { inUse = LanguageSettings().customLayoutID(for: layout.language) == layout.id }
        .onChange(of: layout) { _, changed in CustomLayoutStore().save(changed) }
    }

    private var footer: String {
        switch page {
        case .letters:
            String(localized: "Tap a key to change what it types, its label, what holding it offers, or make it open a page. Row 3 sits between shift and delete.")
        case .numbers, .symbols where layout.page(page)?.rows == nil:
            String(localized: "The built-in page, as each iPhone and iPad draws it. Change a key to make it yours.")
        default:
            String(localized: "Tap a key to change it. Row 3 sits between the page key and delete.")
        }
    }

    /// Letters, 123, #+=, your own pages, and + to add one.
    private var pagePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(layout.pages, id: \.id) { candidate in
                    let selected = candidate.id == page
                    Button {
                        page = candidate.id
                    } label: {
                        Text(LayoutPages.name(of: candidate))
                            .font(.subheadline.weight(selected ? .semibold : .regular))
                            .foregroundStyle(selected ? HexTheme.bgDeep : HexTheme.textBase)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(selected ? HexTheme.textBase : HexTheme.bgBase, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                if layout.customPages.count < CustomKeyboardLayout.maxCustomPages {
                    Button {
                        page = layout.addPage(named: String(localized: "Page \(layout.customPages.count + 1)"))
                    } label: {
                        Label(String(localized: "Add page"), systemImage: "plus")
                            .font(.subheadline)
                            .foregroundStyle(HexTheme.textMuted)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(HexTheme.bgBase, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var pageName: Binding<String> {
        Binding(
            get: { layout.page(page)?.name ?? "" },
            set: { name in layout.pages = layout.pages.map { var p = $0; if p.id == page { p.name = name }; return p } }
        )
    }

    private func use(_ on: Bool) {
        let settings = LanguageSettings()
        CustomLayoutStore().save(layout)
        if on {
            settings.setCustomLayout(layout)
            if !settings.keyboardLanguages.isEmpty, !settings.keyboardLanguages.contains(layout.language) {
                settings.keyboardLanguages += [layout.language]
            }
        } else {
            settings.setLetterLayout(layout.base, for: layout.language)
        }
        inUse = on
    }

    private func rowEditor(title: String, keys: [CustomKeyboardLayout.Key], row: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                        Button {
                            layout = layout.materialized(page)
                            editing = LayoutKeyPosition(page: page, row: row, index: index)
                        } label: {
                            LayoutKeyTile(key: key)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("\(title), key \(index + 1), \(key.shownLabel)"))
                    }
                    if keys.count < CustomKeyboardLayout.maxKeysPerRow {
                        Button {
                            layout = layout.materialized(page)
                            let index = LayoutKeyEdits.add(to: &layout, page: page, row: row)
                            editing = LayoutKeyPosition(page: page, row: row, index: index)
                        } label: {
                            Image(systemName: "plus")
                                .font(.body.weight(.medium))
                                .foregroundStyle(HexTheme.textMuted)
                                .frame(width: 34, height: 42)
                                .background(HexTheme.bgDeep, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Add a key to \(title)"))
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

/// One key in the editor's rows: its label, with a dot when it holds alternates of its own and
/// an arrow when it opens a page.
struct LayoutKeyTile: View {
    let key: CustomKeyboardLayout.Key

    var body: some View {
        Text(key.shownLabel)
            .font(.system(size: 18))
            .foregroundStyle(HexTheme.textBase)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(minWidth: 30, maxWidth: 56, minHeight: 42)
            .padding(.horizontal, 2)
            .background(HexTheme.bgDeep, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if key.action != nil {
                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(HexTheme.textMuted)
                        .padding(3)
                } else if key.alternates?.isEmpty == false {
                    Circle()
                        .fill(HexTheme.textMuted)
                        .frame(width: 4, height: 4)
                        .padding(4)
                }
            }
    }
}

/// Pages' names as the editor shows them.
enum LayoutPages {
    static func name(of page: CustomKeyboardLayout.Page) -> String {
        switch page.id {
        case .letters: String(localized: "Letters")
        case .numbers: "123"
        case .symbols: "#+="
        case .custom: page.name.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Page")
        }
    }
}

/// The editor's changes to a layout's keys, by position (`LayoutKeyPosition`). The page's rows
/// must be written out first (`CustomKeyboardLayout.materialized`).
enum LayoutKeyEdits {
    static func keys(_ layout: CustomKeyboardLayout, page: KeyboardLayer, row: Int) -> [CustomKeyboardLayout.Key] {
        layout.keys(on: page, row: row)
    }

    static func set(_ keys: [CustomKeyboardLayout.Key], in layout: inout CustomKeyboardLayout, page: KeyboardLayer, row: Int) {
        guard let index = layout.pages.firstIndex(where: { $0.id == page }) else { return }
        if row == KeyboardLayout.numberRowIndex {
            layout.pages[index].topRow = keys
        } else {
            var rows = layout.pages[index].rows ?? [[], [], []]
            while rows.count < 3 { rows.append([]) }
            rows[row] = keys
            layout.pages[index].rows = rows
        }
    }

    /// Adds a key at the row's end typing nothing yet, and returns its index.
    static func add(to layout: inout CustomKeyboardLayout, page: KeyboardLayer, row: Int) -> Int {
        var keys = keys(layout, page: page, row: row)
        keys.append(.init(output: ""))
        set(keys, in: &layout, page: page, row: row)
        return keys.count - 1
    }

    static func remove(_ position: LayoutKeyPosition, from layout: inout CustomKeyboardLayout) {
        var keys = keys(layout, page: position.page, row: position.row)
        guard keys.indices.contains(position.index) else { return }
        keys.remove(at: position.index)
        set(keys, in: &layout, page: position.page, row: position.row)
    }

    /// Moves the key `by` places along its row, or to the row above or below (`rows`), and
    /// returns where it went. The top row is above row 1.
    static func move(
        _ position: LayoutKeyPosition, by step: Int = 0, rows: Int = 0, in layout: inout CustomKeyboardLayout
    ) -> LayoutKeyPosition {
        var keys = keys(layout, page: position.page, row: position.row)
        guard keys.indices.contains(position.index) else { return position }
        let order = (layout.page(position.page)?.topRow == nil ? [] : [KeyboardLayout.numberRowIndex]) + [0, 1, 2]
        let current = order.firstIndex(of: position.row) ?? 0
        let row = order[min(order.count - 1, max(0, current + rows))]
        let key = keys.remove(at: position.index)
        if row == position.row {
            let index = min(keys.count, max(0, position.index + step))
            keys.insert(key, at: index)
            set(keys, in: &layout, page: position.page, row: row)
            return LayoutKeyPosition(page: position.page, row: row, index: index)
        }
        set(keys, in: &layout, page: position.page, row: position.row)
        var target = self.keys(layout, page: position.page, row: row)
        let index = min(target.count, position.index)
        target.insert(key, at: index)
        set(target, in: &layout, page: position.page, row: row)
        return LayoutKeyPosition(page: position.page, row: row, index: index)
    }
}

/// Exported files, written to a temporary folder for the share sheet.
enum LayoutFiles {
    static func url(for file: KeyboardSetupFile, name: String) -> URL {
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe.isEmpty ? "Hex keyboard" : safe).json")
        try? file.data().write(to: url, options: .atomic)
        return url
    }
}
