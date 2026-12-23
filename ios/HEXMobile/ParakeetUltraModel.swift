import FluidAudio
import Foundation

extension MultilingualModel {
    /// FluidAudio's names for its models; GigaAM isn't one (`GigaAMModel`).
    var repo: Repo? {
        switch self {
        case .ultra: .parakeetUltra
        case .v3: .parakeetV3
        case .gigaAM: nil
        }
    }

    var version: AsrModelVersion? {
        switch self {
        case .ultra: .ultra
        case .v3: .v3
        case .gigaAM: nil
        }
    }

    /// Published size of the files Hex downloads, for UI copy and progress before every file is
    /// on disk.
    var expectedBytes: Int64 {
        switch self {
        case .ultra: 632_162_964
        case .v3: 483_257_242
        case .gigaAM: GigaAMModel.bytes
        }
    }

    /// The model whose folder `directory` is, by name.
    init?(directory: URL) {
        guard let model = Self.allCases.first(where: { SpeechModelStore.folder(of: $0).lastPathComponent == directory.lastPathComponent }) else {
            return nil
        }
        self = model
    }
}

/// The multilingual model on disk: Parakeet Ultra, or Parakeet V3 where that is picked
/// (`MultilingualParakeetSettings.model`), whose files have the same layout, or GigaAM, whose
/// files `GigaAMModel` gets and compiles. Parakeet Ultra: Moondream's post-training of NVIDIA Parakeet TDT 0.6B v3 (25 European
/// languages, CC BY 4.0), downloaded and loaded through FluidAudio's native `.parakeetUltra` /
/// `AsrModelVersion.ultra` in Hex's shared App Group (`SpeechModelStore.parakeetUltra`).
nonisolated enum ParakeetUltraModel {
    static var expectedBytes: Int64 { MultilingualParakeetSettings().model.expectedBytes }

    /// In the App Group (`SpeechModelStore`), out of backups, so Settings › Dictation › Speech
    /// model in keyboard can load it too; FluidAudio finds it by `Repo.parakeetUltra.folderName`.
    static var directory: URL {
        SpeechModelStore.folder(of: MultilingualParakeetSettings().model)
    }

    /// Where 0.15.5 stored Parakeet Ultra in the app's own Application Support before App Group
    /// storage (`SpeechModelStore.moveLegacyDownloads`).
    static var legacyAppContainerDirectory: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support
            .appendingPathComponent("SpeechModels", isDirectory: true)
            .appendingPathComponent(SpeechModelStore.legacyParakeetUltraFolder, isDirectory: true)
    }

    /// Earlier folders `SpeechModelStore.moveLegacyDownloads` renames into `directory`.
    static var legacyDirectories: [URL] {
        [
            SpeechModelStore.legacyAppGroupParakeetUltra,
            legacyAppContainerDirectory,
            AsrModels.defaultCacheDirectory(for: .ultra),
        ]
    }

    /// Every required `.mlmodelc` bundle and `parakeet_vocab.json` is load-ready with no
    /// `.partial` staging files remaining.
    static func isDownloaded(in directory: URL = directory) -> Bool {
        let model = MultilingualModel(directory: directory)
        if model == .gigaAM { return GigaAMModel.isDownloaded(in: directory) }
        guard !hasPartialFiles(in: directory) else { return false }
        if let version = model?.version {
            return AsrModels.modelsExist(at: directory, version: version)
        }
        return hasCompleteBundleLayout(at: directory)
    }

    /// Bytes on disk so far, finished files and `.partial` weights alike, skipping sidecar
    /// validators and hidden markers.
    static func bytesOnDisk(in directory: URL = directory) -> Int64 {
        let keys: [URLResourceKey] = [.fileSizeKey, .isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: keys
        ) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in enumerator {
            let name = file.lastPathComponent
            if name.hasPrefix(".") || name.hasSuffix(".partial.etag") { continue }
            guard let values = try? file.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    /// Downloads missing files of the folder's model into `directory` via FluidAudio's
    /// `ModelHub`, which streams into `.partial` files and resumes interrupted transfers by byte
    /// range. `progress` receives the bytes downloaded so far.
    static func download(
        to directory: URL = directory,
        progress: @escaping @Sendable (Int64) -> Void
    ) async throws {
        let model = MultilingualModel(directory: directory) ?? .ultra
        let expectedBytes = model.expectedBytes
        SpeechModelStore.prepareRoot()
        excludeFromBackup(directory)
        let initialBytes = bytesOnDisk(in: directory)
        progress(initialBytes)

        guard let repo = model.repo else {
            try await GigaAMModel.download(to: directory, progress: progress)
            SpeechModelStore.markComplete(directory)
            return
        }
        let parent = directory.deletingLastPathComponent()
        // ParakeetUltraDownload runs its own 20 s suspension-aware stall watch around each try.
        let config = DownloadConfig(minStallBytes: 0, stallWindow: 0)
        try await ModelHub.download(repo, to: parent, config: config) { event in
            guard case .downloading = event.phase else { return }
            let downloadFraction = min(1, max(0, event.fractionCompleted * 2))
            let estimatedBytes = Int64((downloadFraction * Double(expectedBytes)).rounded())
            progress(max(initialBytes, estimatedBytes))
        }

        let vocabulary = directory.appendingPathComponent(ModelNames.ASR.vocabularyFile)
        if !FileManager.default.fileExists(atPath: vocabulary.path) {
            let remoteVocabulary = try ModelRegistry.resolveModel(
                repo.remotePath,
                ModelNames.ASR.vocabularyFile
            )
            let data = try await ModelHub.fetchFile(
                from: remoteVocabulary,
                description: ModelNames.ASR.vocabularyFile
            )
            try data.write(to: vocabulary, options: .atomic)
        }

        excludeFromBackup(directory)
        SpeechModelStore.markComplete(directory)
        progress(bytesOnDisk(in: directory))
    }

    /// Settings › Dictation › Model set back to English: a complete download stays, so picking
    /// Multilingual again needs no download; a partial one goes. True when it removed it.
    @discardableResult
    static func removeUnlessComplete(from directory: URL = directory) -> Bool {
        guard !isDownloaded(in: directory) else { return false }
        remove(from: directory)
        return true
    }

    /// Removes the download, partial files included, and any copy left at an earlier path.
    static func remove(from directory: URL = directory) {
        try? FileManager.default.removeItem(at: directory)
        guard let model = MultilingualModel(directory: directory),
              directory.standardizedFileURL == SpeechModelStore.folder(of: model).standardizedFileURL else { return }
        // What Core ML compiled was for these files: a new download compiles again.
        ParakeetCompileRecord(key: ParakeetUltraTranscriber.compileRecordKey(for: model)).forget()
        guard model == .ultra else { return }
        for legacy in legacyDirectories where legacy.standardizedFileURL != directory.standardizedFileURL {
            try? FileManager.default.removeItem(at: legacy)
        }
    }

    /// Removes the multilingual models that aren't picked, once the picked one is on the iPhone.
    static func removeUnpicked(picked: MultilingualModel) {
        guard isDownloaded(in: SpeechModelStore.folder(of: picked)) else { return }
        for model in MultilingualModel.allCases where model != picked {
            remove(from: SpeechModelStore.folder(of: model))
        }
    }

    /// Writes a minimal load-ready `.mlmodelc` + vocabulary layout that satisfies
    /// `AsrModels.modelsExist(at:version: .ultra)` without weights, for UI snapshot scenes and
    /// unit tests that never invoke Core ML inference.
    static func writeStubCompleteModel(in directory: URL = directory) throws {
        let fm = FileManager.default
        let mil = Data(#"program() { "@model_path/weights/weight.bin" }"#.utf8)
        for bundleName in ModelNames.ASR.requiredModelsV3() {
            let bundle = directory.appendingPathComponent(bundleName, isDirectory: true)
            let weights = bundle.appendingPathComponent("weights", isDirectory: true)
            try fm.createDirectory(at: weights, withIntermediateDirectories: true)
            try Data([0x01]).write(to: bundle.appendingPathComponent("coremldata.bin"))
            try mil.write(to: bundle.appendingPathComponent("model.mil"))
            try Data([0x01]).write(to: weights.appendingPathComponent("weight.bin"))
        }
        let vocabulary = directory.appendingPathComponent(ModelNames.ASR.vocabularyFile)
        try Data(#"{"0":"<unk>"}"#.utf8).write(to: vocabulary)
        SpeechModelStore.markComplete(directory)
    }

    private static func excludeFromBackup(_ directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    /// Layout check matching FluidAudio's `ModelCache.isCacheComplete` for folders whose name is
    /// not yet `Repo.parakeetUltra.folderName` (such as 0.15.5's `parakeet-ultra-coreml-95eaa59`
    /// before `moveLegacyDownloads` renames it).
    private static func hasCompleteBundleLayout(at directory: URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directory.appendingPathComponent(ModelNames.ASR.vocabularyFile).path) else {
            return false
        }
        for bundleName in ModelNames.ASR.requiredModelsV3() {
            let bundle = directory.appendingPathComponent(bundleName, isDirectory: true)
            guard fm.fileExists(atPath: bundle.appendingPathComponent("coremldata.bin").path),
                  let mil = fm.contents(atPath: bundle.appendingPathComponent("model.mil").path),
                  let lastNonWhitespace = mil.last(where: { $0 != 0x09 && $0 != 0x0A && $0 != 0x0D && $0 != 0x20 }),
                  lastNonWhitespace == UInt8(ascii: "}"),
                  let weightSize = (try? fm.attributesOfItem(
                      atPath: bundle.appendingPathComponent("weights/weight.bin").path
                  )[.size] as? NSNumber)?.int64Value,
                  weightSize > 0 else {
                return false
            }
        }
        return true
    }

    private static func hasPartialFiles(in directory: URL) -> Bool {
        guard let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: nil
        ) else { return false }
        for case let item as URL in enumerator where item.pathExtension == "partial" {
            return true
        }
        return false
    }
}