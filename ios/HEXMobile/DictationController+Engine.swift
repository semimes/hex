import Foundation
import Speech

extension DictationController {
    // MARK: - Which engine dictates (`SpeechEngineChoice`)

    /// At launch. A launch after Hex ended while loading Parakeet doesn't load it again by
    /// itself, or it would end the same way at every launch: from iOS 26 Apple Speech takes
    /// over where it has the language, before it the on-device recognizer always does.
    func prepareAtLaunch(hasCachedModel: Bool) {
        let parakeetLoads = ParakeetLoadGuard()
        parakeetLoads.noteLaunch()
        let parakeetInterrupted = parakeetLoads.lastLoadWasInterrupted
        if prepareCohereNanoAtLaunch() { return }
        if prepareMultilingualParakeetAtLaunch() { return }
        if prepareOwnModelAtLaunch(hasCachedModel: hasCachedModel) { return }
        guard #available(iOS 26.0, *) else {
            prepareBeforeAppleSpeechAtLaunch(hasCachedModel: hasCachedModel)
            return
        }
        if hasCachedModel && !parakeetInterrupted {
            engine = .parakeetV2
            prepareModel()
            return
        }
        let fits = SpeechEngineChoice.current.parakeetFitsBesideAppleSpeech
        Task { [weak self] in
            guard let self else { return }
            if await Self.appleSpeechLanguage(picked: AppleSpeechTranscriber.preferredLanguage(), parakeetFits: fits) != nil {
                self.engine = .appleSpeech
                self.prepareModel()
            } else {
                self.engine = .parakeetV2
                if hasCachedModel {
                    self.failModel(ParakeetLoadGuard.message)
                }
            }
        }
    }

    /// Settings › Dictation › Model: Multilingual at launch: true when Parakeet Ultra takes
    /// the dictation language and loads now, downloaded and compiled for this iOS (seconds).
    /// Otherwise Hex gets ready with the engine it uses without it, and the download or a
    /// first load runs beside it (`syncMultilingualParakeet`). With the experiment turned
    /// off, it only deletes a download turning it off left mid-way.
    /// Settings › Labs › 14-language speech model at launch: takes precedence when enabled,
    /// installed, compiled, and language-compatible. Otherwise the usual engine prepares while
    /// any download or first load runs beside it.
    private func prepareCohereNanoAtLaunch() -> Bool {
        let loads = ParakeetLoadGuard(model: CohereNanoTranscriber.loadGuardModel)
        loads.noteLaunch()
        let settings = CohereNanoSettings()
        guard settings.isEnabled else {
            if settings.isTurnedOff {
                CohereNanoInstaller.removePartial()
            }
            return false
        }
        if loads.lastLoadWasInterrupted, CohereNanoSettings.resolvedLanguage() != nil {
            CohereNanoDownload.shared.fail(CohereNanoTranscriber.setAsideMessage)
        }
        guard CohereNanoTranscriber.chosenLanguage() != nil,
              CohereNanoModelStore.isInstalled(),
              CohereNanoTranscriber.isCompiled else {
            CohereNanoDownload.shared.startAutomaticallyIfNeeded()
            return false
        }
        engine = .cohereNano
        prepareModel()
        return true
    }

    /// Once an engine is ready or the 14-language model finishes downloading, loads it beside the
    /// active engine when enabled and supported.
    func syncCohereNano() {
        guard CohereNanoSettings().isEnabled else {
            CohereNanoDownload.shared.settle()
            return
        }
        guard let wanted = CohereNanoTranscriber.chosenLanguage(availableMemory: 0) else {
            if !CohereNanoDownload.shared.isFailed { CohereNanoDownload.shared.settle() }
            return
        }
        guard CohereNanoModelStore.isInstalled() else {
            CohereNanoDownload.shared.startAutomaticallyIfNeeded()
            return
        }
        if engine == .cohereNano, isModelReady {
            CohereNanoDownload.shared.settle()
            return
        }
        if let choice = CohereNanoTranscriber.chosenLanguage() {
            loadCohereNanoBeside(language: choice.identifier, tokenID: choice.tokenID)
        } else if replaceParakeetWithCohereNano(language: wanted.identifier, tokenID: wanted.tokenID) {
            return
        } else {
            CohereNanoDownload.shared.fail(
                String(localized: "Not enough memory for the 14-language speech model. Vox is using its usual model.")
            )
        }
    }

    func cohereNanoLoaded() {
        CohereNanoDownload.shared.settle()
    }

    func cohereNanoFailedToLoad(_ error: Error) {
        guard CohereNanoSettings().isEnabled, !(error is CancellationError) else {
            CohereNanoDownload.shared.settle()
            return
        }
        if (error as? CohereNanoTranscriber.TranscriberError) == .notDownloaded
            || !CohereNanoModelStore.isInstalled() {
            CohereNanoDownload.shared.settle()
            CohereNanoDownload.shared.startAutomaticallyIfNeeded()
            return
        }
        ParakeetLoadGuard(model: CohereNanoTranscriber.loadGuardModel).setAside()
        CohereNanoDownload.shared.fail(
            Self.switchNotice(for: error) ?? UserFacingError.message(for: error, context: .model)
        )
    }

    private func prepareMultilingualParakeetAtLaunch() -> Bool {
        let loads = ParakeetLoadGuard(model: ParakeetUltraTranscriber.loadGuardModel)
        loads.noteLaunch()
        let settings = MultilingualParakeetSettings()
        guard settings.isEnabled else {
            // English picked: a download left part-way goes; a complete one stays for a switch back.
            if settings.isTurnedOff {
                ParakeetUltraModel.removeUnlessComplete()
            }
            return false
        }
        if loads.lastLoadWasInterrupted, settings.language() != nil {
            multilingualDownload.fail(ParakeetUltraTranscriber.setAsideMessage)
        }
        guard Self.multilingualStep(
            language: ParakeetUltraTranscriber.chosenLanguage(),
            downloaded: ParakeetUltraModel.isDownloaded(),
            compiled: ParakeetUltraTranscriber.isCompiled
        ) == .dictate else {
            // A first load waits for the engine Hex gets ready meanwhile (its end syncs).
            startMultilingualDownloadIfWanted()
            return false
        }
        engine = .parakeetUltra
        prepareModel()
        return true
    }

    /// Only Hex's speech models at launch: true, so Apple's never gets ready. The picked model
    /// loads if it's on the iPhone, a first compile included; one that ended Hex twice while
    /// loading waits for Try again, and one not downloaded yet for its download.
    private func prepareOwnModelAtLaunch(hasCachedModel: Bool) -> Bool {
        guard OwnSpeechModelsSettings().isActive() else { return false }
        if CohereNanoTranscriber.chosenLanguage() != nil, CohereNanoModelStore.isInstalled() {
            // On the iPhone but not compiled for this iOS: its first load, with nothing before it.
            engine = .cohereNano
            syncCohereNano()
            return true
        }
        let own = Self.ownTranscriber()
        let multilingual = own is ParakeetUltraTranscriber
        engine = own.engine
        let loads = multilingual ? ParakeetLoadGuard(model: ParakeetUltraTranscriber.loadGuardModel) : ParakeetLoadGuard()
        if loads.lastLoadWasInterrupted {
            failModel(multilingual ? ParakeetUltraTranscriber.setAsideMessage : ParakeetLoadGuard.message)
        } else if (own as? ParakeetUltraTranscriber).map({
            ParakeetUltraModel.isDownloaded(in: SpeechModelStore.folder(of: $0.model))
        }) ?? hasCachedModel {
            prepareModel()
        }
        return true
    }

    /// The transcriber while only Hex's speech models dictate, the 14-language one aside: the
    /// picked one, ready or not. Getting it ready says what is missing.
    nonisolated static func ownTranscriber(
        multilingual: String? = MultilingualParakeetSettings().language(),
        wanted: String? = wantedLanguage()
    ) -> any LocalTranscribing {
        if let multilingual {
            // While the picked one downloads, a model of Hex's from before that knows the language.
            let onDisk = SpeechModelStore.multilingualOnDisk(language: multilingual)
            if !ParakeetUltraModel.isDownloaded(in: SpeechModelStore.folder(of: onDisk)),
               SpeechLanguagePicker.isEnglish(multilingual), ParakeetTranscriber.hasCachedModel {
                return ParakeetTranscriber()
            }
            return ParakeetUltraTranscriber(language: multilingual, model: onDisk)
        }
        if let wanted, !SpeechLanguagePicker.isEnglish(wanted) {
            return ParakeetUltraTranscriber(language: wanted, takesLanguage: false)
        }
        return ParakeetTranscriber()
    }

    /// Settings › Dictation › Speech model: another multilingual model in Ultra's place, or back. The one Hex
    /// has keeps dictating until the new one is on the iPhone and loaded.
    func pickMultilingualModel(_ model: MultilingualModel) async {
        let settings = MultilingualParakeetSettings()
        guard settings.model != model else { return }
        // Nothing writes to the other folder any more once `stop` returns.
        await multilingualDownload.stop()
        ParakeetUltraModel.removeUnlessComplete()
        settings.model = model
        // What the keyboard said and compiled was the other model's.
        let keyboard = KeyboardParakeetSettings()
        keyboard.setLoadedOnce(false, multilingual: true)
        if keyboard.keyboardStateIsMultilingual { keyboard.setKeyboardState(nil) }
        keyboard.purgesCompiled = true
    }

    /// Settings › Dictation › Speech model: the small English model in V2's place, or back. The
    /// one Hex has keeps dictating until the new one is on the iPhone (`englishModelDownloaded`).
    func pickEnglishModel(_ model: EnglishModel) async {
        guard EnglishModel.picked() != model else { return }
        await KeyboardParakeetDownload.shared.stop()
        EnglishModel.pick(model)
        ParakeetLoadGuard().forget()
        let keyboard = KeyboardParakeetSettings()
        keyboard.setLoadedOnce(false, multilingual: false)
        if !keyboard.keyboardStateIsMultilingual { keyboard.setKeyboardState(nil) }
        keyboard.purgesCompiled = true
    }

    /// The picked English model is on the iPhone: Hex loads it where it waited for it, or
    /// dictates with the one from before (Apple's, on a 4 GB iPhone that just got the small one).
    func englishModelDownloaded() {
        let replaces = (transcriber as? ParakeetTranscriber).map { $0.model != .picked() } ?? false
        let waits = OwnSpeechModelsSettings().isActive()
            && (engine.isAppleSpeech || (engine == .parakeetV2 && !isModelReady))
        guard replaces || waits else { return }
        switch phase {
        case .recording, .transcribing, .requestingPermission:
            pendingLanguagePreparation = true
        case .preparingModel:
            break
        case .modelRequired, .ready, .failed:
            prepareModel()
        }
    }

    /// What Hex does about Parakeet Ultra: nothing (off, a language it doesn't take, set
    /// aside), download it, load it beside the engine that dictates meanwhile (a first load
    /// compiles for a minute or more), or dictate with it.
    enum MultilingualStep: Equatable {
        case none
        case download
        case loadBeside
        case dictate
    }

    nonisolated static func multilingualStep(language: String?, downloaded: Bool, compiled: Bool) -> MultilingualStep {
        guard language != nil else { return .none }
        guard downloaded else { return .download }
        return compiled ? .dictate : .loadBeside
    }

    /// Starts Parakeet Ultra's download when the experiment wants it and it isn't on the
    /// iPhone, whatever engine is getting ready meanwhile; off Wi-Fi without Use mobile data it
    /// waits for Wi-Fi (`SpeechModelDownloadNetwork`).
    func startMultilingualDownloadIfWanted() {
        // Memory left only matters for a load, not a download.
        guard ParakeetUltraTranscriber.chosenLanguage(availableMemory: 0) != nil,
              !ParakeetUltraModel.isDownloaded() else { return }
        downloadNetwork.watch()
        multilingualDownload.start()
    }

    /// Use mobile data beside the multilingual model's "Downloads on Wi-Fi.": starts it now, on
    /// any connection, until it is on the iPhone.
    func useMobileDataForMultilingualParakeet() {
        downloadNetwork.allowMobileData(for: .multilingual)
        startMultilingualDownloadIfWanted()
    }

    /// Once an engine is ready, and once the download finishes: downloads Parakeet Ultra, or
    /// loads it beside the engine that dictates, when the experiment wants it and it isn't the
    /// one dictating already.
    func syncMultilingualParakeet() {
        guard MultilingualParakeetSettings().isEnabled else {
            multilingualDownload.settle()
            return
        }
        if engine == .cohereNano
            || (CohereNanoTranscriber.chosenLanguage(availableMemory: 0) != nil && CohereNanoModelStore.isInstalled()) {
            return
        }
        let language = ParakeetUltraTranscriber.chosenLanguage()
        let wanted = ParakeetUltraTranscriber.chosenLanguage(availableMemory: 0)
        switch Self.multilingualStep(
            language: wanted,
            downloaded: ParakeetUltraModel.isDownloaded(),
            compiled: true
        ) {
        case .none:
            if !multilingualDownload.isFailed { multilingualDownload.settle() }
        case .download:
            startMultilingualDownloadIfWanted()
        case .loadBeside, .dictate:
            if isModelReady, (transcriber as? ParakeetUltraTranscriber)?.model == MultilingualParakeetSettings().model {
                multilingualDownload.settle()
            } else if let language {
                loadMultilingualParakeetBeside(language: language)
            } else if let wanted, replaceParakeetWithMultilingual(language: wanted) {
                multilingualDownload.loading()
            } else {
                // Too little memory left to load it now: said, with Try again.
                multilingualDownload.fail(
                    String(localized: "Not enough memory for the multilingual model. Vox is using its usual model.")
                )
            }
        }
    }

    /// Parakeet Ultra loaded: Hex dictates its languages with it from now on.
    func multilingualParakeetLoaded() {
        multilingualDownload.settle()
        keepOnlyThePickedSpeechModel()
    }

    /// Settings › Dictation › Model keeps only the picked model (`SpeechModelChoice.unpicked`):
    /// once the picked one is downloaded and has loaded once, the other's files go, with its
    /// "loaded once" and compile record, and the keyboard clears its compiled copies before its
    /// next load. Whenever Hex comes to the front (launch included) and once Ultra loaded here.
    func keepOnlyThePickedSpeechModel() {
        let keyboard = KeyboardParakeetSettings()
        let picked = MultilingualParakeetSettings().model
        if MultilingualParakeetSettings().isEnabled,
           ParakeetUltraTranscriber.isCompiled || keyboard.hasLoadedOnce(multilingual: true),
           (transcriber as? ParakeetUltraTranscriber).map({ $0.model == picked }) ?? true {
            ParakeetUltraModel.removeUnpicked(picked: picked)
        }
        let english = EnglishModel.picked()
        if !MultilingualParakeetSettings().isEnabled, KeyboardParakeetDownload.shared.isDownloaded,
           ParakeetCompileRecord(key: english.compileRecordKey).isCurrent || keyboard.hasLoadedOnce(multilingual: false),
           (transcriber as? ParakeetTranscriber).map({ $0.model == english }) ?? true {
            for model in EnglishModel.allCases where model != english { model.remove() }
        }
        let hexModel: KeyboardParakeetPlan.Model? = switch engine {
        case .parakeetV2: .parakeetV2
        case .parakeetUltra: .parakeetUltra
        case .undecided, .appleSpeech, .onDeviceRecognizer, .cohereNano: nil
        }
        guard let removed = SpeechModelChoice.unpicked(
            picked: .current,
            englishDownloaded: KeyboardParakeetDownload.shared.isDownloaded,
            englishLoaded: keyboard.hasLoadedOnce(multilingual: false) || (engine == .parakeetV2 && isModelReady),
            multilingualDownloaded: ParakeetUltraModel.isDownloaded(),
            multilingualLoaded: keyboard.hasLoadedOnce(multilingual: true) || ParakeetUltraTranscriber.isCompiled,
            hexDictatesWith: hexModel
        ) else { return }
        switch removed {
        case .parakeetV2:
            EnglishModel.allCases.forEach { $0.remove() }
        case .parakeetUltra:
            for model in MultilingualModel.allCases {
                ParakeetUltraModel.remove(from: SpeechModelStore.folder(of: model))
            }
        }
        keyboard.setLoadedOnce(false, multilingual: removed.isMultilingual)
        if keyboard.keyboardState != nil, keyboard.keyboardStateIsMultilingual == removed.isMultilingual {
            keyboard.setKeyboardState(nil)
        }
        keyboard.purgesCompiled = true
        print("speech model: kept the picked one, removed \(removed)")
    }

    /// Parakeet Ultra didn't load. Missing files download again; anything else sets it aside
    /// (`ParakeetLoadGuard`) until Try again, so Hex doesn't try at every launch.
    func multilingualParakeetFailedToLoad(_ error: Error) {
        guard MultilingualParakeetSettings().isEnabled, !(error is CancellationError) else {
            multilingualDownload.settle()
            return
        }
        if case .languageNotTaken = error as? ParakeetUltraTranscriber.TranscriberError {
            // Nothing wrong with the model: it stays for its own languages.
            multilingualDownload.settle()
            return
        }
        if (error as? ParakeetUltraTranscriber.TranscriberError) == .notDownloaded
            || !ParakeetUltraModel.isDownloaded() {
            SpeechModelStore.clearComplete(ParakeetUltraModel.directory)
            multilingualDownload.settle()
            startMultilingualDownloadIfWanted()
            return
        }
        ParakeetLoadGuard(model: ParakeetUltraTranscriber.loadGuardModel).setAside()
        multilingualDownload.fail(
            Self.switchNotice(for: error) ?? UserFacingError.message(for: error, context: .model)
        )
    }

    /// Try again beside the multilingual model's status: lets a set-aside load try again, and
    /// picks up the download from what's on disk.
    func retryMultilingualParakeet() {
        ParakeetLoadGuard(model: ParakeetUltraTranscriber.loadGuardModel).forget()
        multilingualDownload.settle()
        if ParakeetUltraModel.isDownloaded() {
            syncMultilingualParakeet()
        } else if ParakeetUltraTranscriber.chosenLanguage(availableMemory: 0) != nil {
            downloadNetwork.watch()
            multilingualDownload.restart()
        }
    }

    /// Use English beside the multilingual model's status, as Settings › Dictation › Model does.
    func turnOffMultilingualParakeet() {
        MultilingualParakeetSettings().isEnabled = false
        multilingualParakeetChanged()
    }

    /// Before iOS 26: Parakeet loads at launch once downloaded, as before. The recognizer gets
    /// ready at launch only once Speech Recognition is allowed; otherwise setup asks for it
    /// (onboarding's first page, or Set up on home), never a launch by itself.
    private func prepareBeforeAppleSpeechAtLaunch(hasCachedModel: Bool) {
        let choice = SpeechEngineChoice.current
        let wanted = Self.wantedLanguage()
        switch choice.engine(for: wanted, appleSpeechPicks: false) {
        case .parakeet:
            engine = .parakeetV2
            if hasCachedModel { prepareModel() }
        case .onDeviceRecognizer, .appleSpeech:
            engine = .onDeviceRecognizer
            languageNotice = choice.notice(for: wanted)
            if SFSpeechRecognizer.authorizationStatus() == .authorized {
                // The keyboard's Hex key starts recording in Hex rather than only opening it.
                keyboardBridge.setModelInstalled(true)
                prepareModel()
            }
        }
    }

    /// Whether getting the engine ready downloads a model in Hex: not Apple's on-device
    /// recognizer, whose model iOS keeps.
    var engineDownloads: Bool {
        engine.downloads
    }

    /// The language dictation is meant to be in: delegates to `LanguageSettings.wantedDictationLanguage`.
    nonisolated static func wantedLanguage(settings: LanguageSettings = LanguageSettings()) -> String? {
        settings.wantedDictationLanguage()
    }

    static func defaultTranscriber() async -> any LocalTranscribing {
        // Settings › Labs › 14-language speech model takes precedence while enabled and ready.
        if let choice = CohereNanoTranscriber.chosenLanguage(),
           CohereNanoModelStore.isInstalled(),
           CohereNanoTranscriber.isCompiled {
            return CohereNanoTranscriber(language: choice.identifier, tokenID: choice.tokenID)
        }
        if OwnSpeechModelsSettings().isActive() { return ownTranscriber() }
        // Settings › Dictation › Model: Multilingual, for its languages once it's downloaded and
        // compiled; until then (and off) the engine Hex uses without it.
        if let language = ParakeetUltraTranscriber.chosenLanguage(),
           multilingualStep(
               language: language,
               downloaded: ParakeetUltraModel.isDownloaded(),
               compiled: ParakeetUltraTranscriber.isCompiled
           ) == .dictate {
            return ParakeetUltraTranscriber(language: language)
        }
        let choice = SpeechEngineChoice.current
        guard #available(iOS 26.0, *) else {
            return transcriberBeforeAppleSpeech(choice: choice)
        }
        if let language = await appleSpeechLanguage(
            picked: AppleSpeechTranscriber.preferredLanguage(),
            parakeetFits: choice.parakeetFitsBesideAppleSpeech
        ) {
            return AppleSpeechTranscriber(language: language)
        }
        return ParakeetTranscriber()
    }

    /// Before iOS 26: Parakeet or the on-device recognizer (`SpeechEngineChoice`), in the
    /// language the recognizer has on this iPhone, else the one wanted, which then says it
    /// isn't available here.
    nonisolated static func transcriberBeforeAppleSpeech(
        choice: SpeechEngineChoice,
        suite: String = KeyboardBridge.appGroup,
        access: SpeechRecognitionAccess = .system,
        resolve: (LanguageSettings) -> String? = { OnDeviceSpeechLanguages.resolve(settings: $0) }
    ) -> any LocalTranscribing {
        let settings = LanguageSettings(defaults: KeyboardBridge.defaults(suiteName: suite))
        let wanted = wantedLanguage(settings: settings)
        guard choice.engine(for: wanted, appleSpeechPicks: false) == .onDeviceRecognizer else {
            return ParakeetTranscriber()
        }
        let language = resolve(settings) ?? wanted ?? "en-US"
        return OnDeviceSpeechTranscriber(language: language, access: access, suite: suite)
    }

    /// The language Apple Speech dictates in, or nil for Parakeet V2, which knows only
    /// English: Apple Speech's pick, unless it is English that Parakeet takes
    /// (`AppleSpeechTranscriber.shouldUse`). With no pick (Speech not answering), English goes
    /// to Parakeet only on an iPhone without `SpeechTranscriber`, and any other language
    /// (`wanted`: the one set, else the keyboard's Automatic follows, else the iPhone's) stays
    /// on Apple Speech, which says it can't dictate it rather than Parakeet hearing Spanish as
    /// English words.
    @available(iOS 26.0, *)
    nonisolated static func appleSpeechLanguage(
        picked: SpeechLanguage?,
        wanted: String? = wantedLanguage(),
        parakeetFits: Bool = ParakeetTranscriber.fitsInMemory,
        hasSpeechTranscriber: Bool = SpeechTranscriber.isAvailable,
        appleSetAside: Bool? = nil
    ) -> SpeechLanguage? {
        if let picked {
            return AppleSpeechTranscriber.shouldUse(
                picked,
                parakeetFits: parakeetFits,
                hasSpeechTranscriber: hasSpeechTranscriber,
                appleSetAside: appleSetAside
            ) ? picked : nil
        }
        guard let wanted else { return nil }
        if SpeechLanguagePicker.isEnglish(wanted) {
            let english = SpeechLanguage(locale: Locale(identifier: wanted), module: .speech)
            let setAside = appleSetAside ?? LanguageSettings().isUnavailable(english.identifier)
            guard hasSpeechTranscriber, !setAside else { return nil }
            return english
        }
        return SpeechLanguage(locale: Locale(identifier: wanted), module: .dictation)
    }

    /// What home says when a preparation failed in a way the next pick gets past: Automatic
    /// set a language aside, or Parakeet found too little memory to load (it set itself aside,
    /// so the next pick is Apple's).
    nonisolated static func switchNotice(for error: Error) -> String? {
        if let unavailable = error as? SpeechModelUnavailable, unavailable.switchedAutomatically {
            return UserFacingError.message(for: unavailable, context: .model)
        }
        if (error as? ParakeetTranscriber.TranscriberError) == .notEnoughMemory {
            return String(localized: "Not enough memory for the speech model. Vox is using Apple's on-device speech recognition.")
        }
        if (error as? CohereNanoTranscriber.TranscriberError) == .notEnoughMemory {
            return String(localized: "Not enough memory for the 14-language speech model. Vox is using its usual model.")
        }
        if (error as? ParakeetUltraTranscriber.TranscriberError) == .notEnoughMemory {
            return String(localized: "Not enough memory for the multilingual model. Vox is using its usual model.")
        }
        return nil
    }
}
