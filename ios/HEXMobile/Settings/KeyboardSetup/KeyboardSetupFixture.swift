import Foundation

extension SettingsSnapshotFixture {
    /// `settings-profiles-setup`: Keyboard setup file, with two packs in its folder; `-export`
    /// and `-import` open the export page and a file's review.
    static var keyboardSetupScene: String? {
        guard let scene, scene.hasPrefix("settings-profiles-setup") else { return nil }
        return scene.split(separator: "-").dropFirst(3).first.map(String.init) ?? ""
    }
}

/// The setup file scenes' sample: a travel pack with a layout of its own, a macro its keys run, a
/// panel, a rule, an edited copy of a starter macro, and a few settings.
@MainActor
enum KeyboardSetupFixture {
    /// The `-import` scene's file.
    static var incoming: KeyboardSetupIncoming? {
        SettingsSnapshotFixture.keyboardSetupScene == "import" ? KeyboardSetupIncoming(name: "Travel", file: sample) : nil
    }

    static var sample: KeyboardSetupFile {
        let signOff = KeyboardMacro(name: "Sign-off", text: "Thanks,\nRares")
        var uppercase = KeyboardMacro.starters[3]
        uppercase.name = "Shout"
        var layout = CustomKeyboardLayout.duplicate(.english, letters: .qwerty, name: "Travel QWERTY")
        layout.pages[0].topRow = [.init(output: "€"), .init(output: "✈"), .init(output: "sig", label: "Sign", action: .macro(signOff.id))]
        return KeyboardSetupFile(
            layouts: [layout], macros: [signOff, uppercase],
            panels: [KeyboardPanel(name: "Counter", script: KeyboardPanel.template)],
            rules: [AdaptiveRule(name: "Search without numbers", field: .search, numberRow: false)],
            settings: ["settings.keyboardNumberRow": .bool(true), "settings.keyboardHexKeyLeft": .bool(true)]
        )
    }

    /// Turns the lab on for its scenes and off for every other one.
    static func seed() {
        #if DEBUG
        KeyboardSetupLab.isOn = SettingsSnapshotFixture.keyboardSetupScene != nil
        guard KeyboardSetupLab.isOn else { return }
        LayoutEditorFixture.seed()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Hex packs", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? sample.data().write(to: folder.appendingPathComponent("Travel.json"))
        try? KeyboardSetupFile(macros: KeyboardMacro.starters).data().write(to: folder.appendingPathComponent("Starters.json"))
        _ = KeyboardPackFolder().choose(folder)
        #endif
    }
}
