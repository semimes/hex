import SwiftUI
import UniformTypeIdentifiers

/// Settings › Keyboard › Layouts: your custom layouts, a new one copied from any language's
/// built-in layout, and importing a layout or profile file.
struct KeyboardLayoutsPage: View {
    @State private var layouts = CustomLayoutStore().layouts
    @State private var opened: CustomKeyboardLayout? = SettingsSnapshotFixture.opensKeyboardLayouts.flatMap {
        $0.hasPrefix("layout-") ? CustomLayoutStore().layouts.first : nil
    }
    @State private var importing = false
    @State private var importMessage: String?

    var body: some View {
        SettingsPageScaffold(title: "Layouts") {
            if !layouts.isEmpty {
                SettingsCard {
                    ForEach(Array(layouts.enumerated()), id: \.element.id) { index, layout in
                        if index > 0 { SettingsDivider() }
                        Button {
                            opened = layout
                        } label: {
                            HStack(spacing: 12) {
                                SettingsRowLabel(title: layout.name, detail: detail(layout))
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
                    }
                }
            }

            SettingsCard {
                Menu {
                    ForEach(KeyboardLanguage.selectable(), id: \.self) { language in
                        if language.letterLayouts.count > 1 {
                            Menu(language.displayName) {
                                ForEach(language.letterLayouts, id: \.self) { letters in
                                    Button(language.layoutName(letters)) { create(language, letters) }
                                }
                            }
                        } else {
                            Button(language.displayName) { create(language, language.defaultLetterLayout) }
                        }
                    }
                } label: {
                    SettingsLinkLabel(title: String(localized: "New layout"), trailingIcon: "plus")
                }
                SettingsDivider()
                Button {
                    importing = true
                } label: {
                    SettingsLinkLabel(title: String(localized: "Import from file"), trailingIcon: "square.and.arrow.down")
                }
                .buttonStyle(.plain)
            }
            Text("A new layout starts as a copy of the one you pick. Imports add layouts and profiles beside yours.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .padding(.horizontal, 16)
        }
        .navigationDestination(item: $opened) { layout in
            LayoutEditorPage(layout: layout)
        }
        .keyboardSetupImporter(isPresented: $importing, message: $importMessage) { reload() }
        .onAppear(perform: reload)
        .onChange(of: opened) { _, open in if open == nil { reload() } }
    }

    private func detail(_ layout: CustomKeyboardLayout) -> String {
        let inUse = LanguageSettings().customLayoutID(for: layout.language) == layout.id
        return inUse
            ? String(localized: "\(layout.language.displayName), in use")
            : layout.language.displayName
    }

    private func create(_ language: KeyboardLanguage, _ letters: KeyboardLetterLayout) {
        let layout = CustomKeyboardLayout.duplicate(language, letters: letters)
        CustomLayoutStore().save(layout)
        reload()
        opened = layout
    }

    private func reload() { layouts = CustomLayoutStore().layouts }
}

/// Settings › Keyboard › Profiles: your keyboard setups under names. Tap one to switch to it
/// (the Hex key's menu switches too), save the current setup as a new profile or into one, and
/// export or import them with the layouts they use.
struct KeyboardProfilesPage: View {
    @State private var profiles = KeyboardProfileStore().profiles
    @State private var active = KeyboardProfileStore().activeID
    @State private var naming: KeyboardProfile?
    @State private var name = ""
    @State private var importing = false
    @State private var importMessage: String?

    var body: some View {
        SettingsPageScaffold(title: "Profiles") {
            if !profiles.isEmpty {
                SettingsCard {
                    ForEach(Array(profiles.enumerated()), id: \.element.id) { index, profile in
                        if index > 0 { SettingsDivider() }
                        profileRow(profile)
                    }
                }
                Text("Tap a profile to switch to it. Hold the Hex key to switch from the keyboard.")
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .padding(.horizontal, 16)
            }

            SettingsCard {
                Button {
                    name = String(localized: "Profile \(profiles.count + 1)")
                    naming = KeyboardProfileStore().capture(name: name)
                } label: {
                    SettingsLinkLabel(title: String(localized: "Save current setup as profile"), trailingIcon: "plus")
                }
                .buttonStyle(.plain)
                if !profiles.isEmpty {
                    SettingsDivider()
                    ShareLink(item: LayoutFiles.url(for: KeyboardSetupFile.exporting(profiles: profiles, layouts: CustomLayoutStore()), name: String(localized: "Hex keyboard profiles"))) {
                        SettingsLinkLabel(title: String(localized: "Export all"), trailingIcon: "square.and.arrow.up")
                    }
                    .buttonStyle(.plain)
                }
                SettingsDivider()
                Button {
                    importing = true
                } label: {
                    SettingsLinkLabel(title: String(localized: "Import from file"), trailingIcon: "square.and.arrow.down")
                }
                .buttonStyle(.plain)
            }
            Text("A profile keeps your languages, layouts, number row, Hex key, haptics, theme and typing switches. An export is also a backup.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .padding(.horizontal, 16)
        }
        .alert(String(localized: "Profile name"), isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField(String(localized: "Name"), text: $name)
            Button(String(localized: "Save")) {
                if var profile = naming {
                    profile.name = name.trimmingCharacters(in: .whitespaces).isEmpty ? profile.name : name
                    let store = KeyboardProfileStore()
                    store.save(profile)
                    store.apply(profile)
                }
                naming = nil
                reload()
            }
            Button(String(localized: "Cancel"), role: .cancel) { naming = nil }
        }
        .keyboardSetupImporter(isPresented: $importing, message: $importMessage) { reload() }
        .onAppear(perform: reload)
    }

    private func profileRow(_ profile: KeyboardProfile) -> some View {
        HStack(spacing: 12) {
            Button {
                KeyboardProfileStore().apply(profile)
                reload()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: profile.id == active ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(profile.id == active ? HexTheme.success : HexTheme.textMuted)
                    Text(profile.name)
                        .font(.body)
                        .foregroundStyle(HexTheme.textBase)
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(profile.id == active ? .isSelected : [])
            Menu {
                Button(String(localized: "Save current setup here")) {
                    KeyboardProfileStore().save(KeyboardProfileStore().capture(name: profile.name, id: profile.id))
                    reload()
                }
                Button(String(localized: "Rename")) {
                    name = profile.name
                    naming = profile
                }
                ShareLink(item: LayoutFiles.url(for: KeyboardSetupFile.exporting(profiles: [profile], layouts: CustomLayoutStore()), name: profile.name)) {
                    Label(String(localized: "Export"), systemImage: "square.and.arrow.up")
                }
                Button(String(localized: "Delete"), role: .destructive) {
                    KeyboardProfileStore().delete(id: profile.id)
                    reload()
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(Text("More for \(profile.name)"))
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
    }

    private func reload() {
        let store = KeyboardProfileStore()
        profiles = store.profiles
        active = store.activeID
    }
}

private struct KeyboardSetupImporter: ViewModifier {
    @Binding var isPresented: Bool
    @Binding var message: String?
    let onImport: () -> Void
    @State private var incoming: KeyboardSetupIncoming?

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                if KeyboardSetupLab.isOn {
                    Task {
                        switch await KeyboardSetupReader.open(url) {
                        case .success(let file):
                            incoming = KeyboardSetupIncoming(name: url.deletingPathExtension().lastPathComponent, file: file)
                        case .failure(let failure): message = failure.message
                        }
                    }
                    return
                }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let file = try KeyboardSetupFile.read(data)
                    guard !file.layouts.isEmpty || !file.profiles.isEmpty else {
                        message = String(localized: "This file has no layouts or profiles. Turn on Keyboard setup file in Labs to import the rest.")
                        return
                    }
                    file.importInto(layouts: CustomLayoutStore(), profiles: KeyboardProfileStore())
                    message = String(localized: "Imported \(file.layouts.count) layouts and \(file.profiles.count) profiles.")
                    onImport()
                } catch KeyboardSetupFile.ImportError.newerVersion {
                    message = String(localized: "This file is from a newer Hex. Update Hex to import it.")
                } catch {
                    message = String(localized: "This isn't a Hex keyboard file.")
                }
            }
            .keyboardSetupReview($incoming, message: $message, onImport: onImport)
    }
}

extension View {
    func keyboardSetupImporter(isPresented: Binding<Bool>, message: Binding<String?>, onImport: @escaping () -> Void) -> some View {
        modifier(KeyboardSetupImporter(isPresented: isPresented, message: message, onImport: onImport))
    }
}
