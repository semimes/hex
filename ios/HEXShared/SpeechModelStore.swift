import Foundation

/// Where Hex keeps Parakeet's Core ML files: in the App Group, so the keyboard can load them too
/// (Settings › Dictation › Speech model in keyboard). Before, they were in the app's own Application
/// Support, which the keyboard can't read; the app moves them here (`moveLegacyDownloads`),
/// never downloading them again. Each folder is marked complete once every file is on disk,
/// and the keyboard loads only a marked folder.
nonisolated enum SpeechModelStore {
    /// FluidAudio's `Repo.parakeetV2.folderName`: its loader finds the files by this name.
    static let parakeetV2Folder = "parakeet-tdt-0.6b-v2"
    /// FluidAudio's `Repo.parakeetUltra.folderName`: its `.ultra` loader finds the files by this name.
    static let parakeetUltraFolder = "parakeet-ultra"
    /// FluidAudio's `Repo.parakeetV3.folderName`, for its `.v3` loader.
    static let parakeetV3Folder = "parakeet-tdt-0.6b-v3"
    /// Where 0.15.5 kept Parakeet Ultra before FluidAudio added `.ultra`; renamed in place by
    /// `moveLegacyDownloads`, and read by the keyboard until Hex next opens.
    static let legacyParakeetUltraFolder = "parakeet-ultra-coreml-95eaa59"
    static let completeMarker = ".hex-complete"

    /// `Library/Application Support/SpeechModels` in the App Group (where devicectl can list it
    /// too, which a group container's root isn't); the process's own Application Support where
    /// there is no App Group (an unsigned simulator build).
    static var root: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardBridge.appGroup)?
            .appendingPathComponent("Library/Application Support", isDirectory: true)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("SpeechModels", isDirectory: true)
    }

    static var parakeetV2: URL { root.appendingPathComponent(parakeetV2Folder, isDirectory: true) }
    static var parakeetUltra: URL { root.appendingPathComponent(parakeetUltraFolder, isDirectory: true) }
    static var legacyAppGroupParakeetUltra: URL {
        root.appendingPathComponent(legacyParakeetUltraFolder, isDirectory: true)
    }

    /// The App Group folder the keyboard loads Parakeet Ultra from: `parakeet-ultra` once
    /// downloaded or moved there, or a complete `parakeet-ultra-coreml-95eaa59` folder from
    /// 0.15.5 before the host app has opened to rename it.
    static var availableParakeetUltra: URL {
        availableParakeetUltra(in: root)
    }

    static func availableParakeetUltra(in speechModelsRoot: URL) -> URL {
        let current = speechModelsRoot.appendingPathComponent(parakeetUltraFolder, isDirectory: true)
        if isComplete(current) { return current }
        let legacy = speechModelsRoot.appendingPathComponent(legacyParakeetUltraFolder, isDirectory: true)
        if isComplete(legacy) { return legacy }
        return current
    }

    static func folder(of model: MultilingualModel) -> URL {
        switch model {
        case .ultra: parakeetUltra
        case .v3: root.appendingPathComponent(parakeetV3Folder, isDirectory: true)
        }
    }

    /// The multilingual model the keyboard loads: the picked one, or while that still downloads
    /// the other if it is on the iPhone, so switching between them never stops dictation.
    static func multilingualOnDisk(picked: MultilingualModel = MultilingualParakeetSettings().model) -> MultilingualModel {
        func isHere(_ model: MultilingualModel) -> Bool { isComplete(availableFolder(of: model)) }
        guard !isHere(picked) else { return picked }
        return MultilingualModel.allCases.first(where: isHere) ?? picked
    }

    static func availableFolder(of model: MultilingualModel) -> URL {
        model == .ultra ? availableParakeetUltra : folder(of: model)
    }

    /// Every file of the model in `directory` is on disk.
    static func isComplete(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(completeMarker).path)
    }

    static func markComplete(_ directory: URL) {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        FileManager.default.createFile(atPath: directory.appendingPathComponent(completeMarker).path, contents: Data())
    }

    static func clearComplete(_ directory: URL) {
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(completeMarker))
    }

    /// Creates `root`, out of backups (the models download again).
    static func prepareRoot() {
        var folder = root
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }
}