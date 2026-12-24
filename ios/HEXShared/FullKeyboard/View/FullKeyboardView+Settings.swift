import UIKit

/// The keyboard's key layout settings (Settings › Keyboard and Settings › Labs),
/// applied on every sync: where the Hex key sits, the number row, and whether the Duo unfolded
/// draws one keyboard. Switches that only change typing behaviour stay in
/// `FullKeyboardView.syncSettings`.
@MainActor
extension FullKeyboardView {
    /// Settings › Keyboard › Hex key: Right (the strip's trailing end) or Left (its leading
    /// end), kept in `HexKeyPlacement.current` too for typing logs.
    func syncHexPlacement() {
        let settings = FullKeyboardSettings()
        let placement = hexPlacementOverride ?? settings.hexKeyPlacement
        HexKeyPlacement.current = placement
        guard engine.hexPlacement != placement else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.hexPlacement = placement
        setNeedsLayout()
    }

    /// Settings › Keyboard › Number row, Key size and Gboard layout, and the Hex menu's Compact keyboard:
    /// the keyboard's height changes with each, so the host is asked for the new height.
    /// Settings › Keyboard › Key flicks (iPad) is read here too.
    func syncNumberRow() {
        let settings = FullKeyboardSettings()
        let flicks = settings.keyFlicks
        if KeyboardFlicks.isEnabled != flicks {
            KeyboardFlicks.isEnabled = flicks
            plane.setNeedsDisplay()
        }
        let shows = settings.numberRow, gboard = settings.gboardLayout, compact = settings.compactKeyboardActive
        let rowRatio = settings.numberRowRatio, keySize = keySizeOverride ?? settings.activeKeySize
        guard engine.showsNumberRow != shows || engine.gboardLayout != gboard || engine.compact != compact
            || engine.numberRowRatio != rowRatio || engine.keySize != keySize else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.performBatchUpdates {
            engine.showsNumberRow = shows
            engine.gboardLayout = gboard
            engine.compact = compact
            engine.numberRowRatio = rowRatio
            engine.keySize = keySize
        }
        setNeedsLayout()
        onPreferredHeightChange?()
    }

    /// The Hex menu's Compact keyboard switched: saved for the next time the keyboard shows,
    /// and applied now.
    func setCompactKeyboard(_ on: Bool) {
        typingLog?.ui("compact_keyboard", [TypingLogField("on", .bool(on))])
        FullKeyboardSettings().compactKeyboard = on
        dismissStyleMenu()
        syncHexPlacement()
        syncNumberRow()
    }

    /// The Hex menu's Profile page: the profile's setup is written to the App Group and the keys
    /// take it now, as Hex's own sync would on the keyboard's next showing.
    func switchProfile(to id: UUID) {
        let store = KeyboardProfileStore(defaults: languageSettings.storage)
        guard let profile = store.profiles.first(where: { $0.id == id }) else { return }
        typingLog?.ui("keyboard_profile", [])
        store.apply(profile)
        dismissStyleMenu()
        selectionFeedback()
        onProfileApplied?()
        syncSettings()
        syncHexPlacement()
        syncNumberRow()
        onPreferredHeightChange?()
    }

    /// The space bar's two languages while bilingual autocorrect types both ("EN · RO", the
    /// current one first), with Settings › Labs › Your tweaks › Both languages on the space bar;
    /// otherwise nil, and the space bar keeps its one name.
    func bilingualSpaceLabel() -> String? {
        guard languages.switches, let partner = engine.partnerLanguage,
              FullKeyboardSettings().bilingualSpaceLabel else { return nil }
        return "\(engine.language.baseLanguage.uppercased()) · \(partner.baseLanguage.uppercased())"
    }

    /// Compact keyboard's strip comes back while dictation, the emoji panel or the clipboard
    /// shows (they live in it), at the same height: the keys make room
    /// (`KeyboardMetrics.fitted(toHeight:)`).
    func syncCompactStrip() {
        let shows = showsRecording || emojiPanel != nil || clipboardPanel != nil
        guard engine.compactShowsStrip != shows else { return }
        engine.compactShowsStrip = shows
        setNeedsLayout()
    }

    /// Settings › Labs › Join the keyboard when unfolded: the Duo unfolded upright draws
    /// one keyboard rather than the split one. With Settings › Labs › Split keyboard on, Settings ›
    /// Keyboard › Split keyboard decides instead (`KeyboardPlacementSettings`). The rows keep their
    /// heights, so the host is asked for nothing. Beside a pinned Sidekick, Apple's split halves
    /// no longer fit, so the keys join there too; your own split scales to the room.
    func syncJoinsUnfoldedKeyboard() {
        let placement = KeyboardPlacementSettings()
        let joins = placement.splitLab ? placement.split == nil
            : FullKeyboardSettings().joinsKeyboardWhenUnfolded || sidekickHost?.pinned != nil
        guard engine.joinsUnfoldedKeyboard != joins else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.joinsUnfoldedKeyboard = joins
        setNeedsLayout()
    }

    /// Settings › Labs › Dvorak punctuation keys: English's Dvorak letters gain comma,
    /// period and semicolon keys. No row changes height, so the host is asked for nothing.
    func syncDvorakPunctuation() {
        let on = FullKeyboardSettings().dvorakPunctuation
        guard engine.dvorakPunctuation != on else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.dvorakPunctuation = on
        setNeedsLayout()
    }

    /// Settings › Labs › Numbers on row 1: an iPhone's top-row letters carry 1 to 0
    /// (`KeyboardFlicks.onPhone`), which the layout's keys hold, so it is built again. No row
    /// changes height, so the host is asked for nothing.
    func syncRowOneNumbers() {
        let on = FullKeyboardSettings().rowOneNumbers
        guard KeyboardFlicks.onPhone != on else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        KeyboardFlicks.onPhone = on
        engine.rebuildLayout(cause: "row_one_numbers")
        plane.setNeedsDisplay()
        setNeedsLayout()
    }

    /// Settings › Labs › Comma and period keys: a comma and a period join the space bar
    /// on an iPhone's letters page in a text field. No row changes height, so the host is asked
    /// for nothing.
    func syncCommaPeriodKeys() {
        let on = FullKeyboardSettings().commaPeriodKeys
        guard engine.commaPeriodKeys != on else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.commaPeriodKeys = on
        setNeedsLayout()
    }

    /// Settings › Labs › No comma key: the comma goes and the period stays, on the keys beside
    /// space and on the 123 and #+= pages.
    func syncNoCommaKey() {
        let on = FullKeyboardSettings().noCommaKey
        guard engine.noCommaKey != on else { return }
        plane.cancelAllTouches()
        dismissStyleMenu()
        engine.noCommaKey = on
        setNeedsLayout()
    }

    /// Settings › Labs › Smart context autocorrect: while its switch is on, on an iPhone that
    /// runs it, the keys read the neural typing model (which answers only once the keyboard
    /// has loaded it: `KeyboardNeuralLM`). Off, they type as they always did and the model
    /// is let go.
    func syncSmartContext(_ settings: FullKeyboardSettings) {
        let model: KeyboardNeuralLM? = settings.smartContextAutocorrect && TypingLMHardwareGate.isEligible() ? .shared : nil
        guard engine.autocorrect.typingLM !== model else { return }
        engine.autocorrect.typingLM = model
        if model == nil { KeyboardNeuralLM.shared.unload() }
        engine.refreshSuggestions()
    }

    func syncEmojiShortcodes() {
        emojiShortcodesEnabled = FullKeyboardSettings().emojiShortcodes
        engine.emojiShortcode = emojiShortcodesEnabled
            ? { [weak self] before in self?.emojiShortcodeReplacement(before: before) }
            : nil
    }

    func syncSettings() {
        let kbSettings = FullKeyboardSettings()
        var stripNeedsRefresh = false
        var appearanceNeedsRefresh = false
        engine.performBatchUpdates {
            syncLanguage()
            updateAdaptiveRules()
            let learnsPerLanguage = TypingJournalSettings().learnsPerLanguage
            if engine.autocorrect.learnsPerLanguage != learnsPerLanguage {
                engine.autocorrect.learnsPerLanguage = learnsPerLanguage
                engine.refreshSuggestions()
            }
            // A preview neither learns your words nor counts them.
            let journal = preview == nil ? TypingJournal.sharedIfEnabled() : nil
            if engine.journal !== journal {
                engine.journal = journal
            }
            let stats = preview == nil ? TypingStats.sharedIfEnabled() : nil
            if engine.typingStats !== stats {
                engine.typingStats = stats
            }
            let adaptive = preview == nil
                ? AdaptiveTouch.sharedIfEnabled(persistent: hostController?.hasFullAccess == true)
                : previewAdaptiveTouch()
            if engine.adaptiveTouch !== adaptive {
                engine.adaptiveTouch = adaptive
            }
            engine.adaptiveHitTest = kbSettings.adaptiveTouchHitTest
            syncSmartContext(kbSettings)
            // VoiceOver reads each letter back as it goes in; a word that rewrites itself would garble it.
            engine.setLiveWords(kbSettings.liveWords && !UIAccessibility.isVoiceOverRunning)
            engine.korean.isEnabled = kbSettings.koreanKeyboard
            engine.showsKeyPopups = kbSettings.keyPopups
            StripMotion.animatesSuggestions = kbSettings.animateSuggestions
            engine.autoCapitalizes = kbSettings.autoCapitalization
            engine.deletesSwipedWordsLetterByLetter = kbSettings.deletesSwipedWordsLetterByLetter
            engine.quickAccentsEnabled = kbSettings.quickAccents
            engine.periodPunctuation = kbSettings.periodPunctuation || kbSettings.periodComma
            engine.periodComma = kbSettings.periodComma
            engine.gboardDelete = kbSettings.gboardDelete
            let steadyBar = kbSettings.steadySuggestionBar
            if engine.steadyBar != steadyBar {
                engine.steadyBar = steadyBar
                setNeedsLayout()
            }
            stripView.steadyBar = steadyBar
            plane.spaceBilingualLabel = bilingualSpaceLabel()
            engine.holdSpaceDictates = kbSettings.holdSpaceDictates
            syncEmojiShortcodes()
            let selectionEnabled = kbSettings.twoThumbSelection
            engine.trackpadSelectionState.enabled = selectionEnabled
            engine.trackpadSelectionState.hapticsEnabled = kbSettings.trackpadHaptics
            if !selectionEnabled, engine.isSelectionActive {
                plane.cancelAllTouches()
            }
            let hidesSuggestions = kbSettings.hideWordSuggestions
            if hidesSuggestions != hidesWordSuggestions {
                hidesWordSuggestions = hidesSuggestions
                stripNeedsRefresh = true
            }
            let style = keyStyleOverride ?? kbSettings.effectiveKeyStyle
            if style != keyStyle {
                keyStyle = style
                appearanceNeedsRefresh = true
            }
            hapticFeel = kbSettings.hapticFeel
            engine.spaceSwipeSwitchesLanguage = kbSettings.spaceSwipeSwitchesLanguage
            let coreTicks = kbSettings.coreHapticsKeyTicks
            if coreTicks != usesCoreHapticsKeyTicks {
                usesCoreHapticsKeyTicks = coreTicks
                if !coreTicks {
                    coreHapticsTicks?.tearDown()
                    coreHapticsTicks = nil
                } else if allowsHaptics() {
                    activeCoreHapticsTicks().prepare()
                }
            }
            syncHexPlacement()
            syncNumberRow()
            syncJoinsUnfoldedKeyboard()
            syncPlacement()
            syncDvorakPunctuation()
            syncCommaPeriodKeys()
            syncNoCommaKey()
            syncRowOneNumbers()
            syncSidekick()
            refreshEmojiKey()
            let wantsAutocorrect = kbSettings.autocorrect
            if engine.autocorrect.isEnabled != wantsAutocorrect {
                engine.autocorrect.isEnabled = wantsAutocorrect
                engine.refreshSuggestions()
            }
            let vocabulary = CustomVocabularySettings().terms
            if engine.autocorrect.vocabulary != vocabulary {
                engine.autocorrect.setVocabulary(vocabulary)
                engine.refreshSuggestions()
            }
            let wantsSwearing = kbSettings.suggestSwearWords
            if engine.autocorrect.allowsSwearing != wantsSwearing {
                engine.autocorrect.allowsSwearing = wantsSwearing
                engine.refreshSuggestions()
            }
        }
        syncSpatialAutocorrect()
        syncSwipeTyping()
        syncClipboardHistory()
        if appearanceNeedsRefresh { applyAppearance() }
        if stripNeedsRefresh { refreshStrip() }
    }

    func syncSwipeTyping() {
        let settings = FullKeyboardSettings()
        let on = (swipeOverride ?? settings.swipeTyping) && settings.swipesIn(engine.language)
            && !UIAccessibility.isVoiceOverRunning
        let model = on ? settings.typingModel(for: engine.language) : nil
        if plane.swipe?.model !== model {
            plane.swipe = model.map { SwipeTyping(engine: engine, model: $0) }
        } else {
            plane.swipe?.syncWords()
        }
        // Bilingual swipe: the second language's words too, where it swipes on its own.
        let partner = settings.bilingualSwipe
            ? engine.partnerLanguage.flatMap { settings.swipesIn($0) ? settings.typingModel(for: $0) : nil }
            : nil
        plane.swipe?.setPartnerModel(partner)
    }

    func syncSpatialAutocorrect() {
        engine.performBatchUpdates { syncSpatialAutocorrectModels() }
    }

    private func syncSpatialAutocorrectModels() {
        let settings = FullKeyboardSettings()
        let partnerLanguage = languages.partner(available: Self.spellCheckLanguages, settings: settings)
        if partnerLanguage != engine.partnerLanguage {
            engine.partnerLanguage = partnerLanguage
            plane.spaceBilingualLabel = bilingualSpaceLabel()
        }
        let words = settings.typingModel(for: engine.language)
        if engine.letterOdds !== words {
            engine.letterOdds = words
            engine.refreshSuggestions()
        }
        let model = settings.spatialAutocorrect ? words : nil
        if engine.autocorrect.decoder?.model !== model {
            engine.autocorrect.decoder = model.map { TypingDecoder(model: $0) }
            engine.refreshSuggestions()
        }
        if let partner = engine.autocorrect.partner {
            let theirs = settings.typingModel(for: partner.language)
            let partnerDecoder = settings.spatialAutocorrect ? theirs : nil
            let contextChanged = partner.contextModel !== theirs
            let decoderChanged = partner.decoder?.model !== partnerDecoder
            if contextChanged { partner.contextModel = theirs }
            if decoderChanged { partner.decoder = partnerDecoder.map { TypingDecoder(model: $0) } }
            if contextChanged || decoderChanged {
                engine.refreshSuggestions()
            }
        }
        // Settings › Labs › Your tweaks › Autocorrect strength: both languages' margins.
        let strength = settings.autocorrectStrength
        for autocorrect in [engine.autocorrect, engine.autocorrect.partner].compactMap({ $0 }) {
            guard let decoder = autocorrect.decoder else { continue }
            let tuned = TypingDecoder.Parameters.tuned(for: decoder.model.language).withStrength(strength)
            if decoder.parameters != tuned {
                autocorrect.decoder?.parameters = tuned
                engine.refreshSuggestions()
            }
        }
        let key = TapOffsetsKey(
            hasModel: model != nil,
            journalID: engine.journal.map(ObjectIdentifier.init),
            keysRevision: engine.journal?.keysRevision ?? 0,
            layoutRevision: engine.layoutRevision
        )
        guard key != lastTapOffsetsKey else { return }
        lastTapOffsetsKey = key
        let keys = model == nil ? [:] : (engine.journal?.currentKeys ?? [:])
        engine.tapOffsets = TypingDecoder.offsets(from: keys, layout: engine.layout)
    }
}

/// The screen a preview of the keyboard in Hex's settings lays out for (`FullKeyboardView.preview`):
/// its size, the way up the preview shows it; whether it's an iPad's, docked across the screen;
/// and how far iOS sets the keys in from the sides with it turned.
struct KeyboardPreviewScreen: Equatable {
    var size: CGSize
    var isPad: Bool
    /// The keyboard's width, where iOS gives it less than the screen's.
    var width: CGFloat
    var landscapeInset: CGFloat

    /// Turned, iOS gives a Face ID iPhone's keyboard less than the screen's width (its globe and
    /// mic stand beside it), so the keyboard notes the width and side inset it was given, by
    /// screen, for the preview to turn the same way.
    private static func key(_ screen: CGSize) -> String {
        "keyboard.landscape.\(Int(max(screen.width, screen.height)))x\(Int(min(screen.width, screen.height)))"
    }

    static func noteLandscape(width: CGFloat, inset: CGFloat, screen: CGSize) {
        guard let defaults = KeyboardBridge.sharedDefaults else { return }
        let key = key(screen), value = [Double(width), Double(inset)]
        if defaults.array(forKey: key) as? [Double] != value { defaults.set(value, forKey: key) }
    }

    /// The width and side inset the keyboard was last given turned on this screen; nil until it
    /// has been.
    static func landscape(screen: CGSize) -> (width: CGFloat, inset: CGFloat)? {
        guard let value = KeyboardBridge.sharedDefaults?.array(forKey: key(screen)) as? [Double], value.count == 2 else { return nil }
        return (CGFloat(value[0]), CGFloat(value[1]))
    }
}

@MainActor
extension FullKeyboardView {
    /// Adaptive touch as the keyboard with Full Access has it, for a preview: its saved centres,
    /// frozen, so keys tried in Hex's settings never move them.
    func previewAdaptiveTouch() -> AdaptiveTouch? {
        guard AdaptiveTouchSettings().isEnabled, let url = AdaptiveTouch.defaultURL else { return nil }
        if let current = engine.adaptiveTouch, current.mode == .frozen {
            current.applyResetIfNeeded()
            return current
        }
        let touch = AdaptiveTouch(storage: .file(url))
        touch.mode = .frozen
        return touch
    }
}
