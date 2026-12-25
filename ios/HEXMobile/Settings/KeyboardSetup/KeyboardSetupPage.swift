import SwiftUI
import UniformTypeIdentifiers

/// Settings › Labs › Keyboard setup file (off by default). Off, Layouts and Profiles import
/// their files as before, and a file's panels, rules and settings are left alone.
@MainActor
enum KeyboardSetupLab {
    static let key = "experiments.keyboardSetupFile"

    static var isOn: Bool {
        get { KeyboardBridge.sharedDefaults?.bool(forKey: key) ?? false }
        set { KeyboardBridge.sharedDefaults?.set(newValue, forKey: key) }
    }
}

/// Under the lab's switch: opens its page.
struct KeyboardSetupRow: View {
    @State private var showsPage = SettingsSnapshotFixture.keyboardSetupScene != nil

    var body: some View {
        Button {
            showsPage = true
        } label: {
            SettingsLinkLabel(
                title: String(localized: "Export, import and packs"),
                detail: String(localized: "Pick what goes in the file, and check what a file changes")
            )
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $showsPage) { KeyboardSetupPage() }
    }
}

/// Profiles and rules › Labs › Keyboard setup file: export, import, and the packs in a folder.
struct KeyboardSetupPage: View {
    private enum Picking { case file, folder }

    @Environment(\.scenePhase) private var scenePhase
    @State private var folder = KeyboardPackFolder()
    /// Bumped to read the packs folder again.
    @State private var reads = 0
    @State private var exports = SettingsSnapshotFixture.keyboardSetupScene == "export"
    @State private var picking = Picking.file
    @State private var picks = false
    @State private var incoming: KeyboardSetupIncoming?
    @State private var message: String?

    var body: some View {
        SettingsPageScaffold(title: "Keyboard setup file") {
            SettingsCard {
                Button { exports = true } label: {
                    SettingsLinkLabel(
                        title: String(localized: "Export"),
                        detail: String(localized: "Your layouts, profiles, themes, macros, panels, rules and settings, or only some")
                    )
                }
                .buttonStyle(.plain)
                SettingsDivider()
                Button { pick(.file) } label: {
                    SettingsLinkLabel(
                        title: String(localized: "Import from file"), trailingIcon: "square.and.arrow.down",
                        detail: String(localized: "Shows what it adds and replaces before anything changes")
                    )
                }
                .buttonStyle(.plain)
            }
            footnote(String(localized: "A setup file never holds your clipboard, the words Hex learned or anything you typed."))

            SettingsSectionHeader(title: "Packs folder")
            SettingsCard { packs }
            footnote(String(localized: "Keep setup files in a folder in Files or iCloud Drive, and import from it on every device. Hex only reads the folder, and only on this page."))
        }
        .refreshable { await folder.reload() }
        .task(id: reads) { await folder.reload() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { reads += 1 } }
        .navigationDestination(isPresented: $exports) { KeyboardSetupExportPage() }
        // One importer for both: SwiftUI keeps only the last of two on a view.
        .fileImporter(isPresented: $picks, allowedContentTypes: picking == .folder ? [.folder] : [.json]) { result in
            guard case .success(let url) = result else { return }
            switch picking {
            case .file: Task { open(await KeyboardSetupReader.open(url), name: url.deletingPathExtension().lastPathComponent) }
            case .folder:
                if folder.choose(url) { reads += 1 } else { message = String(localized: "Hex can't keep access to that folder. Pick another one.") }
            }
        }
        .keyboardSetupReview($incoming, message: $message) {}
        .onAppear { if incoming == nil { incoming = KeyboardSetupFixture.incoming } }
    }

    @ViewBuilder
    private var packs: some View {
        if let name = folder.name {
            HStack(spacing: 12) {
                Image(systemName: "folder")
                    .foregroundStyle(HexTheme.textMuted)
                    .accessibilityHidden(true)
                Text(verbatim: name)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Menu {
                    Button(String(localized: "Choose another folder")) { pick(.folder) }
                    Button(String(localized: "Stop using this folder"), role: .destructive) { folder.forget() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .foregroundStyle(HexTheme.textMuted)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text("More for \(name)"))
            }
            .padding(.leading, 16)
            .padding(.trailing, 4)
            .frame(minHeight: 50)
            if folder.packs.isEmpty {
                SettingsDivider()
                Text("No setup files in this folder yet. Export one and save it here.")
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            let device = KeyboardSetupFile.onThisDevice()
            ForEach(folder.packs) { pack in
                SettingsDivider()
                Button {
                    if let contents = pack.contents { open(contents, name: pack.name) }
                } label: {
                    SettingsLinkLabel(title: pack.name, detail: status(of: pack, device: device))
                }
                .buttonStyle(.plain)
                .disabled(pack.contents == nil)
            }
        } else {
            if folder.isMissing {
                Text("Hex can't open the folder you chose. It may have been moved or deleted.")
                    .font(.footnote)
                    .foregroundStyle(HexTheme.warmMic)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                SettingsDivider()
            }
            Button { pick(.folder) } label: {
                SettingsLinkLabel(title: String(localized: "Choose a folder"), trailingIcon: "folder.badge.plus")
            }
            .buttonStyle(.plain)
        }
    }

    private func status(of pack: KeyboardPackFolder.Pack, device: KeyboardSetupFile) -> String {
        switch pack.contents {
        case nil: return String(localized: "Reading…")
        case .failure(let failure): return failure.message
        case .success(let file):
            let review = KeyboardSetupReview(file, device: device)
            let incoming = review.incoming(review.suggested)
            guard !incoming.isEmpty else { return String(localized: "Already on this device") }
            let new = incoming.filter { review.change($0) == .new }.count
            return [
                new > 0 ? String(localized: "\(new) new") : nil,
                incoming.count > new ? String(localized: "\(incoming.count - new) different from yours") : nil,
            ].compactMap { $0 }.joined(separator: " · ")
        }
    }

    private func pick(_ what: Picking) {
        picking = what
        picks = true
    }

    private func open(_ contents: KeyboardSetupReader.Contents, name: String) {
        switch contents {
        case .success(let file): incoming = KeyboardSetupIncoming(name: name, file: file)
        case .failure(let failure): message = failure.message
        }
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(HexTheme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
    }
}

/// Keyboard setup file › Export: everything on this device, all picked, and Share.
private struct KeyboardSetupExportPage: View {
    @State private var device = KeyboardSetupFile()
    @State private var items: [KeyboardSetupItem] = []
    @State private var chosen: Set<KeyboardSetupItem.ID> = []

    var body: some View {
        let needed = device.needed(by: chosen)
        SettingsPageScaffold(title: "Export") {
            KeyboardSetupItemList(items: items, chosen: $chosen, needed: needed) { item in
                switch item {
                case .settings: String(localized: "Languages, keys, look, haptics, typing and Labs switches")
                default: item.hasScript ? String(localized: "Has a script") : nil
                }
            }
            Text("Macros and panels go in as you wrote them. What a panel saved while you used it stays here.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textMuted)
                .padding(.horizontal, 16)
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(String(localized: "Share…")) {
                    let day = Date.now.formatted(.iso8601.year().month().day())
                    let file = device.keeping(chosen.union(needed.keys))
                    ShareSheet.present([LayoutFiles.url(for: file, name: String(localized: "Hex keyboard setup") + " \(day)")])
                }
                .disabled(chosen.isEmpty)
            }
        }
        .onAppear {
            guard items.isEmpty else { return }
            device = .onThisDevice()
            items = device.items
            chosen = Set(items.map(\.id))
        }
    }
}
