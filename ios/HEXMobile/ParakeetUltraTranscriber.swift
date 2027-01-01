import FluidAudio
import Foundation
import os

/// Settings › Dictation › Model: Multilingual: Parakeet Ultra (`AsrModelVersion.ultra`) in Hex's
/// own process, loaded from the shared App Group (`ParakeetUltraModel.directory`). It hears its
/// 25 languages without being told which, mixed within a sentence, so `languageIdentifier` only
/// names the dictation language for the steps after it (formatting, lists, cleanup).
actor ParakeetUltraTranscriber: LocalTranscribing {
    enum TranscriberError: HexDescribedError, Equatable {
        case notPrepared
        case emptyTranscript
        case notEnoughMemory
        /// The model picked in Settings doesn't know this language (its name), and only Hex's
        /// models dictate.
        case languageNotTaken(String)
        /// Not on the iPhone yet: `ParakeetUltraDownload` gets it beside the usual engine.
        case notDownloaded

        var errorDescription: String? {
            switch self {
            case .notPrepared:
                String(localized: "The multilingual model isn't ready.")
            case .emptyTranscript:
                String(localized: "No speech heard.")
            case .notEnoughMemory:
                String(localized: "Not enough memory for the multilingual model.")
            case .languageNotTaken(let language):
                String(localized: "Pick a speech model that knows \(language) in Settings › Speech model.")
            case .notDownloaded:
                String(localized: "The multilingual model isn't downloaded yet.")
            }
        }
    }

    static let name = DictationEngine.parakeetUltra.displayName
    /// After a load that ended Hex (`ParakeetLoadGuard`), beside Try again.
    nonisolated static var setAsideMessage: String {
        String(localized: "Hex closed while getting the multilingual model ready, likely short of memory.")
    }
    /// `ParakeetLoadGuard`'s and `ParakeetCompileRecord`'s keys, apart from V2's.
    static let loadGuardModel = "parakeetUltra"
    static let compileRecordKey = "parakeetUltra.compiledForSystem"

    nonisolated static func compileRecordKey(for model: MultilingualModel) -> String {
        switch model {
        case .ultra: compileRecordKey
        case .v3: "parakeetV3.compiledForSystem"
        case .gigaAM: "gigaAM.compiledForSystem"
        }
    }

    /// What loading it takes in Hex, as `ParakeetTranscriber.loadMemory` for V2: the encoder
    /// is 594 MB of int8 weights, which the Neural Engine may hold as 16-bit (1.2 GB) before
    /// the A17, then the other three models (a joint four times V2's) and a first transcription.
    /// GigaAM's encoder is 775 MB of int8 weights, so it asks for more.
    nonisolated static func loadMemory(_ model: MultilingualModel) -> UInt64 {
        model == .gigaAM ? 1_900 << 20 : 1_500 << 20
    }

    /// Whether `available` (`os_proc_available_memory`) leaves room to load it. 0 means iOS
    /// didn't say (the simulator).
    nonisolated static func hasRoomToLoad(
        available: UInt64, model: MultilingualModel = MultilingualParakeetSettings().model
    ) -> Bool {
        available == 0 || available >= loadMemory(model)
    }

    nonisolated let engine: DictationEngine = .parakeetUltra
    let languageIdentifier: String
    nonisolated let model: MultilingualModel
    /// Whether the picked model takes the language: false only while just Hex's models dictate,
    /// where getting ready then says to pick another (`languageNotTaken`).
    private let takesLanguage: Bool
    private var manager: AsrManager?
    private var gigaAM: GigaAMRuntime?
    private(set) var lastTranscriptLanguage: String?

    init(
        language: String,
        model: MultilingualModel = MultilingualParakeetSettings().model,
        takesLanguage: Bool = true
    ) {
        languageIdentifier = language
        self.model = model
        self.takesLanguage = takesLanguage
    }

    nonisolated var displayName: String {
        switch model {
        case .ultra: engine.displayName
        case .v3: "Parakeet V3"
        case .gigaAM: "GigaAM v2"
        }
    }

    var languageName: String {
        SpeechLanguagePicker.displayName(for: languageIdentifier)
    }

    /// The language the experiment dictates in now, or nil for the engine Hex uses without it:
    /// off, an iPhone without the memory, a language it doesn't know, a load that ended Hex
    /// (`ParakeetLoadGuard`, until the experiment is turned off and on), or less memory left
    /// than loading takes (`os_proc_available_memory`, 0 where iOS sets no limit).
    nonisolated static func chosenLanguage(
        language: String? = MultilingualParakeetSettings().language(),
        availableMemory: UInt64 = UInt64(max(0, os_proc_available_memory())),
        setAside: Bool = ParakeetLoadGuard(model: loadGuardModel).lastLoadWasInterrupted
    ) -> String? {
        guard let language, !setAside, hasRoomToLoad(available: availableMemory) else { return nil }
        return language
    }

    /// "632.2 MB", kept on one line.
    nonisolated static var downloadSize: String {
        ByteCountFormatter.string(fromByteCount: ParakeetUltraModel.expectedBytes, countStyle: .file)
            .replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    /// Whether Core ML compiled it for this iOS already, so loading it takes seconds rather
    /// than the minute or more of a first load.
    nonisolated static var isCompiled: Bool {
        ParakeetCompileRecord(key: compileRecordKey(for: MultilingualParakeetSettings().model)).isCurrent
    }

    /// Loads the downloaded model with FluidAudio's loader for it; the download itself is
    /// `ParakeetUltraDownload`'s, beside the engine Hex dictates with meanwhile.
    func prepare(
        progressHandler: @escaping @Sendable (ModelPreparationProgress) -> Void
    ) async throws {
        guard manager == nil, gigaAM == nil else { return }
        guard takesLanguage else { throw TranscriberError.languageNotTaken(languageName) }
        let directory = SpeechModelStore.folder(of: model)
        guard ParakeetUltraModel.isDownloaded(in: directory) else { throw TranscriberError.notDownloaded }

        let compiled = ParakeetCompileRecord(key: Self.compileRecordKey(for: model))
        let progress = ParakeetProgressFeed(
            ParakeetPreparationProgress(downloads: false, compiledBefore: compiled.isCurrent),
            emit: progressHandler
        )
        let ticker = Task {
            while !Task.isCancelled {
                progress.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        defer { ticker.cancel() }

        // As V2: only the load, where iOS can end Hex short of memory, counts for the guard,
        // and too little left to load it sets it aside for the engine Hex uses without it.
        let loads = ParakeetLoadGuard(model: Self.loadGuardModel)
        guard Self.hasRoomToLoad(available: UInt64(max(0, os_proc_available_memory())), model: model) else {
            loads.setAside()
            throw TranscriberError.notEnoughMemory
        }
        loads.begin()
        var loaded = false
        defer { loads.end(loaded: loaded) }
        progress.update { $0.startLoading(at: Date.now.timeIntervalSinceReferenceDate) }
        if let version = model.version {
            let models = try await AsrModels.load(
                from: directory,
                version: version,
                progressHandler: { event in
                    guard case .compiling(let name) = event.phase, name.isEmpty else { return }
                    let now = Date.now.timeIntervalSinceReferenceDate
                    progress.update { $0.finishModel(at: now) }
                }
            )
            let manager = AsrManager(config: .default)
            try await manager.loadModels(models)
            self.manager = manager
        } else {
            gigaAM = try await Task.detached(priority: .userInitiated) {
                try GigaAMRuntime(directory: directory)
            }.value
        }
        loaded = true
        compiled.markCurrent()
        SpeechModelStore.markComplete(directory)
        progress.update { $0.finish() }
    }

    func transcribe(_ audioURL: URL) async throws -> String {
        let text: String
        if let gigaAM {
            text = try await Task.detached(priority: .userInitiated) {
                try gigaAM.transcribe(CohereNanoFrontend.loadAudio16kMono(from: audioURL))
            }.value
        } else {
            text = try await runASR(audioURL).text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !text.isEmpty else {
            throw TranscriberError.emptyTranscript
        }
        let heardIn = MultilingualParakeetSettings().language(of: text, dictatedIn: languageIdentifier)
        lastTranscriptLanguage = heardIn == languageIdentifier ? nil : heardIn
        return text
    }

    /// GigaAM has no word times, so Meetings gets its text alone.
    func transcribeTimed(_ audioURL: URL) async throws -> TimedTranscript {
        guard gigaAM == nil else {
            return TimedTranscript(text: try await transcribe(audioURL))
        }
        let transcript = TimedTranscript(try await runASR(audioURL))
        guard !transcript.text.isEmpty else {
            throw TranscriberError.emptyTranscript
        }
        return transcript
    }

    private func runASR(_ audioURL: URL) async throws -> ASRResult {
        guard let manager else {
            throw TranscriberError.notPrepared
        }
        let decoderLayers = await manager.decoderLayerCount
        var decoderState = TdtDecoderState.make(decoderLayers: decoderLayers)
        return try await manager.transcribe(audioURL, decoderState: &decoderState)
    }
}

extension ParakeetUltraTranscriber.TranscriberError: NoSpeechError {
    var meansNoSpeech: Bool { self == .emptyTranscript }
}