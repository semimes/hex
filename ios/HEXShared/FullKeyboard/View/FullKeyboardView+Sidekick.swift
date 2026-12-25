import UIKit

/// What Sidekick's Dictation panel shows: its choices, every other language, or a language about
/// to be taken off the list.
enum SidekickPage: Equatable {
    case main
    case moreLanguages
    case removing(String)
}

/// The last copy, offered beside the words until it's pasted or a few minutes old.
struct FreshClip: Equatable {
    var text: String
    var until: Date
}

/// Settings › Labs › Sidekick inside `FullKeyboardView`: opens `SidekickView` off the Hex key and
/// fills its panels. What each cell does is what the Hex menu, the clipboard and Settings already do.
@MainActor
extension FullKeyboardView {
    /// The host that can pin Sidekick beside this keyboard, nil in most of the app's fixtures.
    var sidekickHost: SidekickHost? {
        sequence(first: superview, next: { $0?.superview }).lazy.compactMap { $0 as? SidekickHost }.first
    }

    /// The Sidekick showing now: pinned beside the keys, or floating.
    var activeSidekick: SidekickView? { sidekickHost?.pinned ?? sidekick }

    /// The clipboard, or a Sidekick with no room to float, is in the keys' and the bar's place.
    var showsToolPanel: Bool { clipboardPanel != nil || sidekickCoversKeys }
    private var sidekickCoversKeys: Bool { sidekick?.floating.map { !$0.isCard } ?? false }

    func syncSidekick() {
        let on = SidekickSettings().isEnabled
        if on != sidekickOn {
            sidekickOn = on
            hexKey.opensSidekick = on
            dismissStyleMenu()
            startUndo()
            refreshStrip()
        }
        sidekickHost?.refresh()
    }

    // MARK: - Opening and closing

    /// Off the Hex key. Pinned, it's already open and the slide goes straight into it.
    func openSidekick() {
        guard sidekick == nil, !showsRecording else { return }
        typingLog?.ui("sidekick", [TypingLogField("pinned", .bool(activeSidekick != nil))])
        if allowsHaptics() {
            haptics.impactOccurred()
            haptics.prepare()
        }
        plane.cancelAllTouches()
        engine.commitHangulComposition()
        noteFreshCopy()
        if let pinned = activeSidekick { return pinned.moveVoiceOver() }
        if clipboardHistoryEnabled { clipboardStore.reload() }

        let view = SidekickView()
        view.accessibilityViewIsModal = true
        view.onClose = { [weak self] in
            self?.keyFeedback()
            self?.closeSidekick()
        }
        // Under the Hex key, which keeps the finger that opened it.
        insertSubview(view, belowSubview: hexKey)
        sidekick = view
        fill(view)
        setNeedsLayout()
        layoutIfNeeded()
        if view.floating?.isCard != true {
            for covered in [plane, stripView] as [UIView] { covered.isHidden = true }
            callout.show(nil, label: "")
            accentCallout.isHidden = true
        }
        dissolvePanel()
        let hex = view.hexFrame ?? view.bounds
        KeyboardMotion.grow(view, from: KeyboardMotion.panelScale, about: CGPoint(x: hex.midX, y: hex.midY))
        view.shownAt = CACurrentMediaTime()
        view.moveVoiceOver()
    }

    func closeSidekick() {
        guard let view = sidekick else { return }
        let covered = sidekickCoversKeys
        dissolvePanel()
        view.endSession()
        view.removeFromSuperview()
        sidekick = nil
        sidekickPage = .main
        if covered {
            for view in [plane, stripView] as [UIView] {
                view.isHidden = false
                view.alpha = 1
            }
        }
        engine.textDidChange()
        refreshReturnKey()
        refreshStrip()
        setNeedsLayout()
    }

    /// Wires a Sidekick to this keyboard and opens its first panel.
    func fill(_ view: SidekickView) {
        view.palette = palette
        view.content = { [weak self] in self?.sidekickContent($0) ?? SidekickContent() }
        view.makeSession = { [weak self] in self?.sidekickSession($0) ?? KeyboardPanelSession() }
        view.onHover = { [weak self] in self?.selectionFeedback() }
        syncPanels(of: view)
    }

    /// Its tabs as Settings has them, and the pin where there's a side to pin it to.
    func syncPanels(of view: SidekickView) {
        let canPin = sidekickHost?.canPin == true && AdaptiveRules.active.sidekickPlacement == nil
        view.onPin = canPin ? { [weak self] in self?.toggleSidekickPin() } : nil
        view.setPanels(SidekickSettings().visible(scripts: KeyboardPanelStore().panels))
    }

    private func toggleSidekickPin() {
        let settings = SidekickSettings()
        settings.placement = settings.placement == .beside ? .floating : .beside
        keyFeedback()
        typingLog?.ui("sidekick_pin", [TypingLogField("on", .bool(settings.placement == .beside))])
        closeSidekick()
        sidekickHost?.placementChanged()
    }

    func layoutSidekick(lift: CGFloat) {
        guard let view = sidekick, let hex = engine.layout.key(.hex) else { return }
        view.frame = bounds
        let frame = hex.hitFrame.offsetBy(dx: 0, dy: lift)
        view.metrics = engine.layout.metrics
        view.hexFrame = frame
        view.floating = SidekickLayout.floating(
            bounds: CGRect(x: 0, y: lift, width: bounds.width, height: bounds.height - lift),
            inset: engine.layout.horizontalInset, hex: frame, hexInStrip: hex.row < 0
        )
    }

    /// Something a panel shows may have changed: read it again once things settle, not at
    /// every key.
    func scheduleSidekickReload() {
        guard activeSidekick != nil, sidekickReload == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            self?.sidekickReload = nil
            self?.activeSidekick?.reload()
        }
        sidekickReload = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    // MARK: - Panels

    private var isNarrowSidekick: Bool { sidekickHost?.pinned != nil }

    private func sidekickContent(_ id: SidekickPanelID) -> SidekickContent {
        if id != .dictation { sidekickPage = .main }
        let isPassword = engine.target.isSecureTextEntry == true
        if isPassword, id != .dictation, id != .settings {
            return SidekickContent(message: String(localized: "Not used in password fields"))
        }
        switch id {
        case .dictation: return dictationContent()
        case .clipboard: return clipboardContent()
        case .macros: return macrosContent()
        case .settings: return settingsContent()
        default:
            guard let panel = KeyboardPanelStore().panels.first(where: { $0.id == id.scriptID }) else { return SidekickContent() }
            return SidekickContent(script: panel)
        }
    }

    /// A cell that picks something and gives the keys back.
    private func pick(
        _ title: String, look: SidekickCell.Look = .quiet, symbol: String? = nil, selected: Bool = false,
        _ action: @escaping (FullKeyboardView) -> Void
    ) -> SidekickCell {
        var cell = SidekickCell(title: title, look: look, symbol: symbol, selected: selected)
        cell.action = { [weak self] _ in
            guard let self else { return }
            self.keyFeedback()
            action(self)
            self.closeSidekick()
            self.activeSidekick?.reload()
        }
        return cell
    }

    /// A cell that shows another page of its panel.
    private func turn(_ title: String, symbol: String? = nil, to page: SidekickPage) -> SidekickCell {
        var cell = SidekickCell(title: title, look: .quiet, symbol: symbol)
        cell.action = { [weak self] _ in
            self?.keyFeedback()
            self?.sidekickPage = page
            self?.activeSidekick?.reload()
        }
        return cell
    }

    /// A named row of options, running on under itself past what fits.
    private func options(_ name: String, _ cells: [SidekickCell]) -> [[SidekickCell]] {
        let columns = isNarrowSidekick ? 2 : 3
        return chunks(cells, of: columns).enumerated().map { index, row in
            // A short last row keeps the others' columns.
            [SidekickCell(title: index == 0 ? name : "", look: .label, weight: 0.8)] + row
                + Array(repeating: SidekickCell(title: "", look: .label), count: columns - row.count)
        }
    }

    private func chunks(_ cells: [SidekickCell], of count: Int) -> [[SidekickCell]] {
        stride(from: 0, to: cells.count, by: count).map { Array(cells[$0..<min($0 + count, cells.count)]) }
    }

    /// Rows of clips or macros, an odd last one keeping its width.
    private func list(_ cells: [SidekickCell]) -> [[SidekickCell]] {
        chunks(cells, of: isNarrowSidekick ? 1 : 2).map { row in
            isNarrowSidekick || row.count == 2 ? row : row + [SidekickCell(title: "", look: .label)]
        }
    }

    private var needsFullAccess: SidekickContent {
        SidekickContent(
            message: String(localized: "Needs Full Access for Hex"),
            rows: [[pick(String(localized: "Set up in Hex"), look: .key) { $0.model.onOpenURL?(KeyboardLaunchRequest.setup.url) }]]
        )
    }

    private func dictationContent() -> SidekickContent {
        guard model.hasFullAccess else { return needsFullAccess }
        let supported = model.languageChoices + model.moreLanguages
        let names = DictationLanguageSwitch.nativeNames(for: supported, supported: supported)
        switch sidekickPage {
        case .moreLanguages where !model.moreLanguages.isEmpty:
            let cells = model.moreLanguages.map { id in
                pick(names[id] ?? id, look: .key) { $0.pickDictationLanguage(id) }
            }
            return SidekickContent(
                rows: chunks(cells, of: 2),
                footer: [turn(String(localized: "Back"), symbol: "chevron.backward", to: .main)]
            )
        case .removing(let id) where model.languageChoices.contains(id):
            let name = names[id] ?? id
            var remove = turn(String(localized: "Remove \(name)"), to: .main)
            remove.look = .danger
            let back = remove.action
            remove.action = { [weak self] slid in
                self?.removeDictationLanguage(id)
                back(slid)
            }
            return SidekickContent(rows: [[remove]], footer: [turn(String(localized: "Keep"), to: .main)])
        default:
            break
        }

        var rows = chunks(DictationStyle.allCases.map { style in
            var cell = pick(style.label, look: .key, selected: style == model.style) { $0.pickStyle(style, from: "sidekick") }
            cell.hint = style.shortHint
            return cell
        }, of: 2)

        if model.showsLanguageSwitch {
            var automatic = pick(String(localized: "Auto"), selected: model.dictationLanguage == nil) { $0.pickDictationLanguage(nil) }
            automatic.spoken = [String(localized: "Automatic"), model.automatic?.summary()].compactMap { $0 }.joined(separator: ", ")
            var speak = [automatic] + model.languageChoices.map { id in
                var cell = pick(names[id] ?? id, selected: id == model.dictationLanguage) { $0.pickDictationLanguage(id) }
                cell.holdName = String(localized: "Remove")
                cell.onHold = { [weak self] in
                    self?.selectionFeedback()
                    self?.sidekickPage = .removing(id)
                    self?.activeSidekick?.reload()
                }
                return cell
            }
            if !model.moreLanguages.isEmpty { speak.append(turn(String(localized: "More…"), to: .moreLanguages)) }
            rows += options(String(localized: "Speak"), speak)
            if let automatic = model.automatic, automatic.hasBetterModel {
                rows.append([pick(String(localized: "Add \(automatic.missing())")) { $0.openSpeechModel() }])
            }
        }

        let translating = model.isTranslating
        var into = [pick(String(localized: "Off"), selected: !translating) { $0.setTranslation(false) }]
        if let target = model.translationLanguage {
            let current = Locale.Language(identifier: target).minimalIdentifier
            let targets = model.translationTargetChoices.isEmpty ? [target] : model.translationTargetChoices
            into += targets.map { id in
                pick(TranslationPasteChoice.name(of: id), selected: translating && id == current) { $0.pickTranslationTarget(id) }
            }
        } else {
            into.append(pick(String(localized: "Choose…")) { $0.model.onOpenURL?(KeyboardLaunchRequest.translationSettings.url) })
        }
        return SidekickContent(rows: rows + options(String(localized: "Translate"), into))
    }

    private func clipboardContent() -> SidekickContent {
        guard model.hasFullAccess else { return needsFullAccess }
        guard clipboardHistoryEnabled else {
            var keep = SidekickCell(title: String(localized: "Keep recent copies"))
            keep.action = { [weak self] _ in
                guard let self else { return }
                self.keyFeedback()
                self.clipboardStore.settings.setEnabled(true, store: self.clipboardStore)
                self.syncClipboardHistory()
                self.activeSidekick?.reload()
            }
            var paste = pick(String(localized: "Paste"), symbol: "doc.on.clipboard") { $0.pasteCopy(feedback: false) }
            paste.enabled = clipboard.holdsText
            return SidekickContent(
                message: String(localized: "Clipboard history is off. Turned on, your recent copies show here and stay on this device."),
                rows: [[keep]], footer: [undoCell, paste]
            )
        }
        guard !isSensitiveClipboardField else {
            return SidekickContent(message: String(localized: "Not used in password fields"))
        }
        let clips = clipboardStore.filtered(.all).prefix(isNarrowSidekick ? 5 : 6).map { clip in
            var cell = pick(Self.oneLine(clip.text), look: .key, symbol: clip.pinned ? "pin.fill" : nil) {
                $0.insertFromClipboardHistory(clip.text, clean: false)
            }
            cell.leading = true
            cell.hint = String(localized: "Tap to paste")
            return cell
        }
        let all = pick(String(localized: "All clips"), symbol: "square.stack") { $0.openClipboardPanel() }
        return SidekickContent(
            message: clips.isEmpty ? ClipboardHistoryFilter.all.emptySubtitle : nil,
            rows: list(clips), footer: [undoCell, all]
        )
    }

    private func macrosContent() -> SidekickContent {
        let macros = KeyboardMacroStore().macros
        let replaces = engine.target.selectedText?.isEmpty == false
        let cells = macros.map { macro in
            var cell = SidekickCell(title: macro.name, leading: true)
            cell.waitsForTap = macro.runsScript || replaces
            cell.hint = String(localized: "Runs the macro")
            // It closes Sidekick once it has typed, and says why when it hasn't.
            cell.action = { [weak self] _ in self?.runMacro(macro) }
            return cell
        }
        let edit = pick(String(localized: "Edit"), symbol: "slider.horizontal.3") {
            $0.model.onOpenURL?(KeyboardLaunchRequest.macroSettings.url)
        }
        return SidekickContent(
            message: macros.isEmpty ? String(localized: "No macros yet. Edit adds them in Hex.") : nil,
            rows: list(cells), footer: [undoCell, edit]
        )
    }

    private var undoCell: SidekickCell {
        var cell = SidekickCell(title: String(localized: "Undo"), look: .quiet, symbol: "arrow.uturn.backward", enabled: canUndo)
        cell.action = { [weak self] slid in
            self?.keyFeedback()
            self?.undo()
            // Tapped, it stays to be tapped again.
            if slid { self?.closeSidekick() }
            self?.activeSidekick?.reload()
        }
        return cell
    }

    private func settingsContent() -> SidekickContent {
        var rows: [[SidekickCell]] = []
        let placement = KeyboardPlacementSettings()
        let oneHanded = placement.oneHanded?.side
        let isSplit = engine.layout.isSplit
        func tool(_ title: String, _ symbol: String, spoken: String? = nil, selected: Bool, _ action: @escaping (FullKeyboardView) -> Void) -> SidekickCell {
            var cell = pick(title, look: .tool, symbol: symbol, selected: selected, action)
            cell.spoken = spoken
            return cell
        }
        var tools: [SidekickCell] = []
        if allowsOneHanded, superview is OneHandedKeyboardHost {
            tools.append(tool(String(localized: "Left"), "keyboard.onehanded.left", spoken: String(localized: "One-handed, left"), selected: oneHanded == .left) { $0.holdKeys(to: .left) })
            tools.append(tool(String(localized: "Right"), "keyboard.onehanded.right", spoken: String(localized: "One-handed, right"), selected: oneHanded == .right) { $0.holdKeys(to: .right) })
        }
        if allowsSplitKeyboard {
            tools.append(tool(String(localized: "Split"), "rectangle.split.2x1", spoken: String(localized: "Split keyboard"), selected: isSplit && oneHanded == nil) { $0.splitKeys() })
        }
        if !tools.isEmpty {
            tools.insert(tool(String(localized: "Normal"), "keyboard", spoken: String(localized: "Full-width keyboard"), selected: oneHanded == nil && !isSplit) { $0.restoreKeys() }, at: 0)
        }
        if allowsCompact {
            let compact = engine.compact
            tools.append(tool(String(localized: "Compact"), "rectangle.compress.vertical", spoken: String(localized: "Compact keyboard"), selected: compact) {
                if !compact { FullKeyboardSettings().compactKeyboardMenu = true }
                $0.setCompactKeyboard(!compact)
            })
        }
        if !tools.isEmpty { rows.append(tools) }

        let profiles = switchableProfiles
        if !profiles.isEmpty {
            let active = activeProfileID
            rows += options(String(localized: "Profile"), profiles.map { profile in
                pick(profile.name, selected: profile.id == active) { $0.switchProfile(to: profile.id) }
            })
        }
        if languages.switches, languageOverride == nil {
            let current = languages.languages.firstIndex(of: languages.current) ?? 0
            rows += options(String(localized: "Typing"), languages.languages.enumerated().map { index, language in
                pick(language.shortName, selected: index == current) {
                    if index != current { $0.switchLanguage(by: index - current) }
                }
            })
        }
        var hide = pick(String(localized: "Hide"), symbol: "keyboard.chevron.compact.down") { $0.hostController?.dismissKeyboard() }
        hide.spoken = String(localized: "Hide keyboard")
        let ways = [
            pick(String(localized: "Settings"), symbol: "gearshape") { $0.model.onOpenURL?(KeyboardLaunchRequest.keyboardSettings.url) },
            pick(String(localized: "Open Hex"), symbol: "arrow.up.forward.app") { $0.openHexHome(from: "sidekick") },
        ]
        // A docked iPad's keys have their own Hide.
        return SidekickContent(rows: rows, footer: engine.pad?.isDocked == true ? ways : [hide] + ways)
    }

    /// A script panel's session, typing where the cursor is. It stays up for the next tap.
    private func sidekickSession(_ panel: KeyboardPanel) -> KeyboardPanelSession {
        let session = KeyboardPanelSession()
        session.context = { [weak self] in
            guard let self else { return [:] }
            return KeyboardMacroContext(
                selection: self.engine.target.selectedText ?? "",
                before: self.engine.target.documentContextBeforeInput ?? "",
                after: self.engine.target.documentContextAfterInput ?? "",
                language: self.engine.language.rawValue
            ).script
        }
        session.onInsert = { [weak self] text in
            guard let self else { return }
            self.typingLog?.ui("panel_insert")
            self.noteInsertForUndo(text, after: self.engine.typingContext)
            self.engine.forgetTextAroundKeys()
            self.engine.target.insertText(text)
            self.engine.textDidChange()
            self.onTextEdit?()
        }
        session.onTap = { [weak self] in self?.keyFeedback() }
        session.show(panel)
        return session
    }

    static func oneLine(_ text: String) -> String {
        String(text.prefix(200)).split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }

    // MARK: - The last copy

    /// Looks for a copy made lately and not pasted yet, once Clipboard history has read it. Only
    /// as the keyboard appears, Sidekick opens or the history changes: it asks iOS, which a key
    /// press shouldn't wait for.
    func noteFreshCopy() {
        var fresh: FreshClip?
        if sidekickOn, model.hasFullAccess, showsClipboardHistoryInStrip, clipboard.hasFreshCopy(),
           clipboardStore.settings.lastSeenChangeCount == UIPasteboard.general.changeCount,
           let clip = clipboardStore.entries.filter({ $0.kind == .clip }).max(by: { $0.createdAt < $1.createdAt }) {
            let text = clip.text
            // The same copy keeps the time it was first offered until.
            let until = freshClip?.text == text ? freshClip?.until : nil
            fresh = FreshClip(text: text, until: until ?? Date().addingTimeInterval(KeyboardClipboardTracker.freshness))
        }
        guard fresh != freshClip else { return }
        freshClip = fresh
        refreshStrip()
    }

    /// The last copy leads the next words, one tap from going in. Never while a word is typed:
    /// that word's own suggestions come first.
    func withFreshClip(_ suggestions: [KeyboardSuggestion]) -> [KeyboardSuggestion] {
        guard let clip = freshClip, clip.until > Date(), !routedTarget.isSearching,
              suggestions.allSatisfy({ $0.kind == .nextWord || $0.kind == .emoji }) else { return suggestions }
        let chip = KeyboardSuggestion(displayText: Self.oneLine(clip.text), replacement: clip.text, kind: .clip)
        return [chip] + suggestions.prefix(2)
    }

    func pasteFreshClip() {
        guard let clip = freshClip else { return }
        insertFromClipboardHistory(clip.text, clean: false)
    }
}
