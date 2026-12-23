import Foundation

/// The models Settings › Dictation › Speech model offers for English alone, which take English's
/// place in the app and the keyboard alike.
nonisolated enum EnglishModel: String, CaseIterable, Sendable {
    /// NVIDIA's Parakeet TDT 0.6B v2: English's model unless the small one is picked.
    case v2
    /// NVIDIA's Parakeet TDT-CTC 110M: half the download, and room for it on iPhones with 4 GB.
    case small

    static let key = "settings.speechModel.english"

    static func picked(_ defaults: UserDefaults? = KeyboardBridge.sharedDefaults) -> EnglishModel {
        defaults?.string(forKey: key).flatMap(EnglishModel.init(rawValue:)) ?? .v2
    }

    static func pick(_ model: EnglishModel, _ defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        defaults?.set(model.rawValue, forKey: key)
    }

    /// 6 GB iPhones report about 5.5 GB, 4 GB ones about 3.7 GB and 3 GB ones about 2.8 GB.
    var minimumPhysicalMemory: UInt64 {
        switch self {
        case .v2: 5 << 30
        case .small: 3 << 30
        }
    }

    /// Published size of the files Hex downloads.
    var bytes: Int64 {
        switch self {
        case .v2: 464_400_000
        case .small: 227_467_000
        }
    }

    var name: String {
        switch self {
        case .v2: "Parakeet V2"
        case .small: "Parakeet 110M"
        }
    }
}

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
    /// FluidAudio's `Repo.parakeetTdtCtc110m.folderName`, for its `.tdtCtc110m` loader.
    static let parakeetSmallFolder = "parakeet-tdt-ctc-110m"
    /// Hex's own (`GigaAMModel`), no FluidAudio name to match.
    static let gigaAMFolder = "gigaam-multilingual-v2"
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

    static func folder(of model: EnglishModel) -> URL {
        switch model {
        case .v2: parakeetV2
        case .small: root.appendingPathComponent(parakeetSmallFolder, isDirectory: true)
        }
    }

    /// The English model to load: the picked one, or while that still downloads the other if it
    /// is on the iPhone.
    static func englishOnDisk(picked: EnglishModel = .picked()) -> EnglishModel {
        guard !isComplete(folder(of: picked)) else { return picked }
        return EnglishModel.allCases.first { isComplete(folder(of: $0)) } ?? picked
    }

    static func folder(of model: MultilingualModel) -> URL {
        switch model {
        case .ultra: parakeetUltra
        case .v3: root.appendingPathComponent(parakeetV3Folder, isDirectory: true)
        case .gigaAM: root.appendingPathComponent(gigaAMFolder, isDirectory: true)
        }
    }

    /// The multilingual model the keyboard loads: the picked one, or while that still downloads
    /// another on the iPhone that knows `language`, so switching between them never stops
    /// dictation.
    static func multilingualOnDisk(
        picked: MultilingualModel = MultilingualParakeetSettings().model,
        language: String? = MultilingualParakeetSettings().language()
    ) -> MultilingualModel {
        func isHere(_ model: MultilingualModel) -> Bool { isComplete(availableFolder(of: model)) }
        guard !isHere(picked) else { return picked }
        return MultilingualModel.allCases.first {
            isHere($0) && (language == nil || $0.supports(language))
        } ?? picked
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