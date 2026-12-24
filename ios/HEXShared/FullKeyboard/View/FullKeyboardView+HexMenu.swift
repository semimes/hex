import UIKit

/// Sliding off the Hex key: its menu (`HexStyleMenuView`), or Sidekick while Settings › Labs ›
/// Sidekick is on. Both do what they do through the picks below.
@MainActor
extension FullKeyboardView {
    /// The finger slid off the Hex key, at `point` in the key's coordinates.
    func openHexMenu(at point: CGPoint) {
        if sidekickOn {
            openSidekick()
        } else {
            // Styles and languages are for dictation, which needs Full Access.
            guard model.hasFullAccess else { return showFullAccessHint() }
            typingLog?.ui("hex_menu")
            showStyleMenu()
        }
        forwardMenuPoint(point, release: false)
    }

    /// Hold and slide: light what's under the finger, and pick it on release.
    func forwardMenuPoint(_ point: CGPoint, release: Bool) {
        if let sidekick = activeSidekick {
            let local = hexKey.convert(point, to: sidekick)
            release ? sidekick.finishDrag(at: local) : sidekick.updateDrag(at: local)
        } else if let menu = styleMenu {
            let local = hexKey.convert(point, to: menu)
            release ? menu.finishDrag(at: local) : menu.updateDrag(at: local)
        }
    }

    func showStyleMenu() {
        guard styleMenu == nil, !showsRecording else { return }
        if allowsHaptics() {
            haptics.impactOccurred()
            haptics.prepare()
        }
        plane.cancelAllTouches()
        let menu = HexStyleMenuView()
        menu.palette = palette
        menu.style = model.style
        applyLanguages(to: menu)
        menu.onHoverChanged = { [weak self] in self?.selectionFeedback() }
        menu.onLanguage = { [weak self] language in
            self?.pickDictationLanguage(language)
            self?.dismissStyleMenu()
        }
        menu.onSpeechModel = { [weak self] in
            self?.dismissStyleMenu()
            self?.openSpeechModel()
        }
        // The menu stays open, so the language is seen to go.
        menu.onRemoveLanguage = { [weak self] in self?.removeDictationLanguage($0) }
        menu.onTranslationToggle = { [weak self] on in
            self?.setTranslation(on)
            self?.dismissStyleMenu()
        }
        menu.onTranslationTarget = { [weak self] target in
            self?.pickTranslationTarget(target)
            self?.dismissStyleMenu()
        }
        menu.onOpenHex = { [weak self] in
            self?.dismissStyleMenu()
            self?.openHexHome(from: "hex_menu")
        }
        menu.onStyle = { [weak self] style in
            self?.pickStyle(style, from: "hex_menu")
            self?.dismissStyleMenu()
        }
        if languages.switches, languageOverride == nil {
            menu.keyboardLanguage = engine.language.shortName
            menu.onNextKeyboardLanguage = { [weak self] in
                self?.switchLanguage(by: 1)
                self?.dismissStyleMenu()
            }
        }
        let profiles = switchableProfiles
        if !profiles.isEmpty {
            menu.profiles = profiles.map { ($0.id, $0.name) }
            menu.activeProfile = activeProfileID
            menu.onProfile = { [weak self] id in self?.switchProfile(to: id) }
        }
        if allowsCompact, FullKeyboardSettings().compactKeyboardMenu {
            menu.compactKeyboard = engine.compact
            menu.onCompactToggle = { [weak self] on in self?.setCompactKeyboard(on) }
        }
        configurePlacementRows(of: menu)
        menu.onDismiss = { [weak self] in self?.dismissStyleMenu() }
        addSubview(menu)
        styleMenu = menu
        setNeedsLayout()
        layoutIfNeeded()
    }

    /// Puts away the Hex key's menu, or a floating Sidekick.
    func dismissStyleMenu() {
        styleMenu?.removeFromSuperview()
        styleMenu = nil
        closeSidekick()
    }

    /// Fixtures: open the menu without a long press, optionally on another page.
    func debugShowStyleMenu(page: HexStyleMenuView.Page = .styles) {
        showStyleMenu()
        styleMenu?.show(page: page)
    }

    /// Fixtures: the language page with Remove on a language's row.
    func debugOfferRemove(_ language: String) {
        showStyleMenu()
        styleMenu?.debugOfferRemove(language)
    }

    // MARK: - What the menu and Sidekick pick

    /// Compact keyboard is an iPhone's: not an iPad's, nor the Duo's.
    var allowsCompact: Bool { engine.pad == nil && engine.posture == .phone }

    /// The profiles to switch between, none while Settings › Labs › Keyboard profiles is off.
    var switchableProfiles: [KeyboardProfile] {
        guard offersProfiles, FullKeyboardSettings(defaults: languageSettings.storage).keyboardProfiles else { return [] }
        return KeyboardProfileStore(defaults: languageSettings.storage).profiles
    }

    var activeProfileID: UUID? { KeyboardProfileStore(defaults: languageSettings.storage).activeID }

    func pickStyle(_ style: DictationStyle, from source: String) {
        typingLog?.ui("style", [TypingLogField("style", .string(style.rawValue)), TypingLogField("from", .string(source))])
        model.onStyleSelected?(style)
    }

    func pickDictationLanguage(_ language: String?) {
        typingLog?.ui("dictation_language", [TypingLogField("language", .string(language ?? "automatic"))])
        model.onLanguageSelected?(language)
    }

    func removeDictationLanguage(_ language: String) {
        typingLog?.ui("dictation_language_removed", [TypingLogField("language", .string(language))])
        model.onLanguageRemoved?(language)
    }

    func openSpeechModel() {
        typingLog?.ui("speech_model")
        model.onOpenURL?(KeyboardLaunchRequest.speechModel.url)
    }

    func setTranslation(_ on: Bool) {
        typingLog?.ui("translate", [TypingLogField("on", .bool(on))])
        model.onTranslationToggled?(on)
    }

    func pickTranslationTarget(_ target: String) {
        typingLog?.ui("translate", [TypingLogField("target", .string(target))])
        model.onTranslationTargetSelected?(target)
    }

    func openHexHome(from source: String) {
        typingLog?.ui("open_hex", [TypingLogField("from", .string(source))])
        model.onOpenURL?(KeyboardLaunchRequest.home.url)
    }
}
