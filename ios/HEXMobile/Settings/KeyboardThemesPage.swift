import SwiftUI
import UIKit

/// Settings › Labs › Key colors › Theme: the row that opens the themes page, its detail the
/// theme the keys are in.
struct KeyboardThemeRow: View {
    @Binding var revision: Int
    @State private var showsPage = SettingsSnapshotFixture.opensKeyboardThemes

    private var summary: String {
        _ = revision
        return KeyboardThemesPage.name(of: FullKeyboardSettings().keyboardTheme)
    }

    var body: some View {
        Button {
            showsPage = true
        } label: {
            HStack(spacing: 12) {
                SettingsRowLabel(title: String(localized: "Theme"), detail: summary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HexTheme.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $showsPage) {
            KeyboardThemesPage()
        }
        .onChange(of: showsPage) { _, shown in
            if !shown { revision += 1 }
        }
    }
}

/// Light or dark glass under a theme's preview: a theme's keys are the same on both, and
/// everything around them follows the phone.
private enum PreviewGlass: String, CaseIterable {
    case light
    case dark

    var label: String {
        switch self {
        case .light: String(localized: "Light")
        case .dark: String(localized: "Dark")
        }
    }
}

/// The keyboard in a theme, pinned above a page, with Light and Dark to see it on either glass.
private struct ThemePreviewHeader: View {
    let style: KeyboardKeyStyle
    @Binding var glass: PreviewGlass
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            KeyboardSizePreview(
                size: FullKeyboardSettings().keySize,
                orientation: .portrait,
                palette: FullKeyboardPalette(isDark: glass == .dark, style: style)
            )
            .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: style)
            SettingsSegments(items: PreviewGlass.allCases, selected: glass, label: \.label) { glass = $0 }
        }
        .frame(maxWidth: HexLayout.column(for: sizeClass))
        .padding(.horizontal, HexTheme.pageMargin)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(HexTheme.bgDeep)
    }
}

/// Settings › Labs › Key colors › Theme: the built-in presets and the themes you made, each a
/// small keyboard in its colours; tap one to use it. New theme opens the builder on a copy of
/// the theme in use. A theme colours the keys; the keyboard's background stays iOS's glass.
struct KeyboardThemesPage: View {
    @State private var selection = FullKeyboardSettings().keyboardTheme
    @State private var themes = KeyboardThemeLibrary().themes
    @State private var glass: PreviewGlass = SettingsSnapshotFixture.scene?.contains("-light") == true ? .light : .dark
    @State private var editing: KeyboardThemeDocument? = SettingsSnapshotFixture.opensThemeEditor
        ? KeyboardThemeLibrary().themes.first : nil

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    static func name(of selection: KeyboardThemeSelection) -> String {
        switch selection {
        case .preset(let preset): preset.name
        case .custom(let id): KeyboardThemeLibrary().theme(id: id)?.name ?? KeyboardTheme.automatic.name
        }
    }

    private func style(of selection: KeyboardThemeSelection) -> KeyboardKeyStyle {
        switch selection {
        case .preset(let preset): KeyboardKeyStyle(preset: preset)
        case .custom(let id): themes.first { $0.id == id }?.style ?? .automatic
        }
    }

    private func select(_ new: KeyboardThemeSelection) {
        selection = new
        FullKeyboardSettings().keyboardTheme = new
    }

    /// A new theme starts as a copy of the one in use (Navy's colours from Automatic), saved and
    /// in use at once, and opens in the builder.
    private func makeTheme(from source: KeyboardThemeSelection) {
        var theme: KeyboardThemeDocument
        switch source {
        case .preset(.automatic):
            theme = KeyboardThemeDocument(copying: .navy, name: String(localized: "My theme"))
        case .preset(let preset):
            theme = KeyboardThemeDocument(copying: preset, name: String(localized: "My \(preset.name)"))
        case .custom(let id):
            theme = themes.first { $0.id == id } ?? KeyboardThemeDocument(copying: .navy)
            theme.id = UUID()
            theme.name = KeyboardThemeDocument.cleanName(String(localized: "\(theme.name) copy"))
        }
        KeyboardThemeLibrary().save(theme)
        themes = KeyboardThemeLibrary().themes
        select(.custom(theme.id))
        editing = theme
    }

    var body: some View {
        SettingsPageScaffold(title: "Themes") {
            SettingsSectionHeader(title: "Presets")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(KeyboardTheme.allCases, id: \.self) { preset in
                    ThemeTile(
                        name: preset.name,
                        style: KeyboardKeyStyle(preset: preset),
                        isDark: glass == .dark,
                        isSelected: selection == .preset(preset)
                    ) {
                        select(.preset(preset))
                    }
                    .contextMenu {
                        Button("Customize", systemImage: "paintbrush") { makeTheme(from: .preset(preset)) }
                    }
                }
            }

            SettingsSectionHeader(title: "Your themes")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(themes) { theme in
                    ThemeTile(
                        name: theme.name,
                        style: theme.style,
                        isDark: glass == .dark,
                        isSelected: selection == .custom(theme.id)
                    ) {
                        select(.custom(theme.id))
                    }
                    .contextMenu {
                        Button("Edit", systemImage: "slider.horizontal.3") {
                            select(.custom(theme.id))
                            editing = theme
                        }
                        Button("Duplicate", systemImage: "plus.square.on.square") { makeTheme(from: .custom(theme.id)) }
                    }
                }
                NewThemeTile { makeTheme(from: selection) }
            }

            Text("Touch and hold a theme to customize it. Themes color the keys; the keyboard’s background stays iOS’s glass.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textFaint)
                .padding(.horizontal, 16)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ThemePreviewHeader(style: style(of: selection), glass: $glass)
        }
        .navigationDestination(item: $editing) { theme in
            KeyboardThemeEditorPage(theme: theme)
        }
        .onChange(of: editing) { _, theme in
            guard theme == nil else { return }
            themes = KeyboardThemeLibrary().themes
            selection = FullKeyboardSettings().keyboardTheme
        }
    }
}

/// One theme in the gallery: a small keyboard in its colours over the glass, its name under it,
/// and a ring and check when it's in use.
private struct ThemeTile: View {
    let name: String
    let style: KeyboardKeyStyle
    let isDark: Bool
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                KeyboardSizePreview(
                    size: FullKeyboardSettings().keySize,
                    orientation: .portrait,
                    palette: FullKeyboardPalette(isDark: isDark, style: style)
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                HStack(spacing: 6) {
                    Text(name)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(HexTheme.textBase)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(HexTheme.success)
                    }
                }
                .padding(.horizontal, 4)
            }
            .padding(8)
            .background(HexTheme.bgBase, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
                    .strokeBorder(isSelected ? HexTheme.success : Color.clear, lineWidth: 2)
            }
            .contentShape(RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct NewThemeTile: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                Text("New theme")
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(HexTheme.textMuted)
            .frame(maxWidth: .infinity, minHeight: 110)
            .background(HexTheme.bgBase, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
                    .strokeBorder(HexTheme.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .contentShape(RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "New theme"))
    }
}

extension KeyboardThemeDocument.Labels {
    var label: String {
        switch self {
        case .automatic: String(localized: "Automatic")
        case .light: String(localized: "White")
        case .dark: String(localized: "Black")
        }
    }
}

/// The theme builder: name, key colour, return key colour, labels and material, over the
/// keyboard in the theme as it changes. Every change is saved and in use at once, as Key size's
/// sliders are; Delete removes the theme and puts the keys back on Automatic.
struct KeyboardThemeEditorPage: View {
    @State private var theme: KeyboardThemeDocument
    @State private var glass: PreviewGlass = SettingsSnapshotFixture.scene?.contains("-light") == true ? .light : .dark
    @State private var confirmsDelete = false
    @Environment(\.dismiss) private var dismiss

    init(theme: KeyboardThemeDocument) {
        _theme = State(initialValue: theme)
    }

    private func update(_ change: (inout KeyboardThemeDocument) -> Void) {
        change(&theme)
        KeyboardThemeLibrary().save(theme)
        FullKeyboardSettings().keyboardTheme = .custom(theme.id)
    }

    private func colorBinding(_ keyPath: WritableKeyPath<KeyboardThemeDocument, RGB>) -> Binding<Color> {
        Binding(
            get: { Color(uiColor: theme[keyPath: keyPath].uiColor) },
            set: { color in update { $0[keyPath: keyPath] = RGB(UIColor(color)) } }
        )
    }

    var body: some View {
        SettingsPageScaffold(title: "Edit theme") {
            SettingsCard {
                HStack(spacing: 12) {
                    SettingsRowLabel(title: String(localized: "Name"))
                    Spacer(minLength: 8)
                    TextField(
                        "My theme",
                        text: Binding(get: { theme.name }, set: { name in update { $0.name = String(name.prefix(KeyboardThemeDocument.maxNameLength)) } })
                    )
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(HexTheme.textMuted)
                    .submitLabel(.done)
                    .onSubmit { update { $0.name = KeyboardThemeDocument.cleanName($0.name) } }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
            }

            SettingsSectionHeader(title: "Colors")
            SettingsCard {
                ColorPicker(selection: colorBinding(\.keys), supportsOpacity: false) {
                    SettingsRowLabel(title: String(localized: "Keys"), detail: theme.keys.string)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
                SettingsDivider()
                ColorPicker(selection: colorBinding(\.returnKey), supportsOpacity: false) {
                    SettingsRowLabel(title: String(localized: "Return key"), detail: theme.returnKey.string)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 54)
                SettingsDivider()
                SettingsAdaptiveRow(label: {
                    SettingsRowLabel(title: String(localized: "Labels"))
                }, control: {
                    SettingsSegments(
                        items: KeyboardThemeDocument.Labels.allCases,
                        selected: theme.labels,
                        label: \.label
                    ) { labels in update { $0.labels = labels } }
                })
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 50)
                if theme.labelContrast < 4.5 {
                    SettingsDivider()
                    Label("Labels may be hard to read on these keys. Try a lighter or darker key color.", systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(HexTheme.warmMic)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            SettingsSectionHeader(title: "Material")
            SettingsCard {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsSegments(
                        items: KeyboardKeyMaterial.allCases,
                        selected: theme.material,
                        label: \.name
                    ) { material in update { $0.material = material } }
                    .environment(\.settingsSegmentsFill, true)
                    Text(theme.material.detail)
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            Text("Key size and roundness are in Settings › Keyboard › Key size, and apply to every theme.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textFaint)
                .padding(.horizontal, 16)

            SettingsCard {
                Button(role: .destructive) {
                    confirmsDelete = true
                } label: {
                    Text("Delete theme")
                        .font(.body)
                        .foregroundStyle(HexTheme.danger)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .confirmationDialog("Delete this theme?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button("Delete theme", role: .destructive) {
                    KeyboardThemeLibrary().delete(id: theme.id)
                    let settings = FullKeyboardSettings()
                    if settings.keyboardTheme == .custom(theme.id) {
                        settings.keyboardTheme = .automatic
                    }
                    dismiss()
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            ThemePreviewHeader(style: theme.style, glass: $glass)
        }
    }
}
