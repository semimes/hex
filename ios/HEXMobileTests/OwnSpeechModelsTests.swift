import FluidAudio
import XCTest
@testable import HEX

/// Labs › Only Hex's speech models, the speech model picked, and which of two languages a
/// dictation came out in.
final class OwnSpeechModelsTests: XCTestCase {
    private static let sixGB: UInt64 = 5_500 << 20
    private static let fourGB: UInt64 = 3_700 << 20
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() async throws {
        suiteName = "hex.tests.own.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func plan(memory: UInt64 = sixGB, v2: Bool = true, ultra: Bool = true) -> KeyboardParakeetPlan {
        defaults.set(177 * KeyboardParakeetBudget.megabyte, forKey: KeyboardParakeetSettings.keyboardLimitKey)
        return KeyboardParakeetPlan.current(
            defaults: defaults, preferred: ["en-US"], physicalMemory: memory, v2Downloaded: v2, ultraDownloaded: ultra
        )
    }

    func testOnByDefaultOnlyWhereHexsModelsFit() {
        let own = OwnSpeechModelsSettings(defaults: defaults)
        XCTAssertTrue(own.isActive(physicalMemory: Self.sixGB))
        XCTAssertFalse(own.isActive(physicalMemory: Self.fourGB), "Apple's is the only one a 4 GB iPhone has")
        own.isEnabled = false
        XCTAssertFalse(own.isActive(physicalMemory: Self.sixGB))
    }

    func testAKeyboardWithoutAModelOfHexsSaysSoInsteadOfUsingApples() {
        LanguageSettings(defaults: defaults).chooseDictationLanguage("ja-JP")
        let keyboard = KeyboardSelfDictation(defaults: defaults)
        XCTAssertEqual(keyboard.handoffReason(osMajorVersion: 26, includeRecentHandoff: false), .ownModel)
        XCTAssertTrue(keyboard.dictatesItself(osMajorVersion: 26), "Keep mic warm stays off by default meanwhile")
        let block = KeyboardDictationBlock.resolve(route: .opensHex(.ownModel), language: "ja-JP", osMajorVersion: 26)
        XCTAssertEqual(block, .ownModel)
        XCTAssertEqual(block?.opensHex, true)

        OwnSpeechModelsSettings(defaults: defaults).isEnabled = false
        XCTAssertNil(keyboard.handoffReason(osMajorVersion: 26, includeRecentHandoff: false), "Apple's takes it again")
    }

    func testTwoLanguageDictationNeverTurnsAwayTheOnlyModel() {
        TwoLanguageDictationSettings(defaults: defaults).isEnabled = true
        XCTAssertEqual(plan().modelChoice?.model, .parakeetV2, "English's model keeps English")
        OwnSpeechModelsSettings(defaults: defaults).isEnabled = false
        XCTAssertEqual(plan(), .twoLanguage, "Apple's two readings, as before")
        MultilingualParakeetSettings(defaults: defaults).isEnabled = true
        XCTAssertEqual(plan().modelChoice?.model, .parakeetUltra, "it hears both by itself")
    }

    func testLongRecordingsStayWithHexsModel() {
        let own = OwnSpeechModelsSettings(defaults: defaults)
        XCTAssertEqual(own.longestAudio(cap: 90), 600)
        own.isEnabled = false
        XCTAssertEqual(own.longestAudio(cap: 90), 90)
    }

    func testTheMultilingualModelIsUltraUntilV3IsPicked() {
        let settings = MultilingualParakeetSettings(defaults: defaults)
        XCTAssertEqual(settings.model, .ultra)
        settings.model = .v3
        XCTAssertEqual(MultilingualParakeetSettings(defaults: defaults).model, .v3)
        for model in MultilingualModel.allCases {
            // FluidAudio finds a model by its folder's name.
            if let repo = model.repo {
                XCTAssertEqual(SpeechModelStore.folder(of: model).lastPathComponent, repo.folderName)
            }
            XCTAssertEqual(MultilingualModel(directory: SpeechModelStore.folder(of: model)), model)
        }
    }

    func testTheSmallEnglishModelBringsHexsModelsTo4GB() {
        XCTAssertEqual(plan(memory: Self.fourGB), .off, "V2 is picked")
        EnglishModel.pick(.small, defaults)
        XCTAssertTrue(OwnSpeechModelsSettings(defaults: defaults).isActive(physicalMemory: Self.fourGB))
        XCTAssertEqual(plan(memory: Self.fourGB).modelChoice?.model, .parakeetV2, "in V2's place")
        MultilingualParakeetSettings(defaults: defaults).isEnabled = true
        XCTAssertEqual(plan(memory: Self.fourGB).modelChoice?.model, .parakeetV2, "Ultra still needs 6 GB")
        XCTAssertFalse(OwnSpeechModelsSettings(defaults: defaults).isActive(physicalMemory: 2_800 << 20))
        for model in EnglishModel.allCases {
            // FluidAudio finds a model by its folder's name.
            XCTAssertEqual(SpeechModelStore.folder(of: model).lastPathComponent, model.repo.folderName)
        }
    }

    func testThePickerSaysWhereEachModelRuns() {
        let enough = KeyboardParakeetBudget.requiredLimit
        func support(_ option: SpeechModelOption, _ memory: UInt64, limit: Int? = nil) -> SpeechModelOption.Support {
            option.support(physicalMemory: memory, keyboardLimit: limit)
        }
        XCTAssertEqual(support(.parakeetUltra, Self.fourGB), .needs(6))
        XCTAssertEqual(support(.parakeet110M, Self.fourGB), .everywhere)
        XCTAssertEqual(support(.parakeet110M, 2_800 << 20), .needs(4))
        XCTAssertEqual(support(.parakeetUltra, Self.sixGB, limit: enough), .everywhere)
        XCTAssertEqual(support(.parakeetUltra, Self.sixGB, limit: enough - 1), .appOnly)
        XCTAssertEqual(support(.gigaAM, Self.fourGB), .needs(6))
        XCTAssertEqual(support(.gigaAM, Self.sixGB, limit: enough), .everywhere)
        XCTAssertEqual(support(.cohereNano, Self.sixGB), .appOnly)
    }

    func testTheMultilingualModelsHaveErrorsForEveryLanguageTheyTake() {
        for option in [SpeechModelOption.parakeetUltra, .parakeetV3] {
            XCTAssertEqual(Set(option.benchmark.errors.keys), option.languages)
        }
        XCTAssertEqual(
            SpeechModelOption.gigaAM.languages.symmetricDifference(SpeechModelOption.gigaAM.benchmark.errors.keys),
            ["ba", "tk", "tt"], "the published numbers leave these out, and the picker says so"
        )
    }

    func testThePickedMultilingualModelTakesItsOwnLanguagesOnly() {
        let settings = MultilingualParakeetSettings(defaults: defaults)
        settings.isEnabled = true
        func takes(_ language: String) -> Bool {
            settings.language(set: language, keyboard: nil, preferred: [], physicalMemory: Self.sixGB) != nil
        }
        XCTAssertTrue(takes("cs-CZ"))
        XCTAssertFalse(takes("kk-KZ"))
        settings.model = .gigaAM
        XCTAssertFalse(takes("cs-CZ"))
        XCTAssertTrue(takes("kk-KZ"))
        XCTAssertTrue(takes("ro-RO"))
    }

    /// Until GigaAM is on the iPhone, V3 keeps dictating, but never a language it doesn't know.
    func testAModelFromBeforeStandsInOnlyForLanguagesItKnows() throws {
        let v3 = SpeechModelStore.folder(of: .v3)
        for model in MultilingualModel.allCases {
            try XCTSkipIf(SpeechModelStore.isComplete(SpeechModelStore.availableFolder(of: model)), "a model is here")
        }
        try FileManager.default.createDirectory(at: v3, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: v3) }
        SpeechModelStore.markComplete(v3)
        XCTAssertEqual(SpeechModelStore.multilingualOnDisk(picked: .gigaAM, language: "ro-RO"), .v3)
        XCTAssertEqual(SpeechModelStore.multilingualOnDisk(picked: .gigaAM, language: "kk-KZ"), .gigaAM)
    }

    func testGigaAMsDownloadResumesChecksEachFileAndCompilesItsStages() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        // SHA-256 of "head" and "weights", from `shasum -a 256`.
        let head = GigaAMModel.File(
            path: "head.bin", bytes: 4, sha256: "9f2e6d33a3717ee826353a404ba4618d1aeeb6879ad7936bce8ed5f46814924d"
        )
        let weights = GigaAMModel.File(
            path: "stage-00.mlpackage/weight.bin", bytes: 7,
            sha256: "9a129038d9a00aed0cf6a7ea059ca50a813449061ab87848cf1a13eafdf33b2c"
        )
        let fetched = FetchedFiles()
        func download(_ contents: [String: String]) async throws {
            try await GigaAMModel.download(
                to: folder, headFiles: [head], stageFiles: [[weights]],
                fetch: { file, partial, progress in
                    fetched.add(file.path)
                    guard let text = contents[file.path] else { throw URLError(.networkConnectionLost) }
                    try Data(text.utf8).write(to: partial)
                    progress(Int64(text.utf8.count))
                },
                compile: { package in
                    XCTAssertEqual(try String(contentsOf: package.appendingPathComponent("weight.bin"), encoding: .utf8), "weights")
                    let built = package.deletingLastPathComponent().appendingPathComponent("built")
                    try FileManager.default.createDirectory(at: built, withIntermediateDirectories: true)
                    return built
                },
                progress: { fetched.bytes = $0 }
            )
        }
        func isThere(_ name: String) -> Bool {
            FileManager.default.fileExists(atPath: folder.appendingPathComponent(name).path)
        }
        do {
            try await download([head.path: "head"])
            XCTFail("the connection dropped")
        } catch is URLError {}
        XCTAssertTrue(isThere("head.bin"))

        do {
            try await download([weights.path: "wEights"])
            XCTFail("damaged")
        } catch DownloadError.invalidArtifact {}
        XCTAssertFalse(isThere("stage-00.mlpackage/weight.bin.partial"), "a damaged file starts over")
        XCTAssertFalse(isThere("stage-00.mlmodelc"))

        try await download([weights.path: "weights"])
        XCTAssertEqual(fetched.paths, [head.path, weights.path, weights.path, weights.path], "head.bin came once")
        XCTAssertEqual(fetched.bytes, 11)
        XCTAssertTrue(isThere("stage-00.mlmodelc"))
        XCTAssertFalse(isThere("stage-00.mlpackage"), "compiled: the package goes")
    }

    @MainActor
    func testARowShowsTheErrorsOfThePersonsTwoLanguages() {
        let settings = LanguageSettings(defaults: defaults)
        settings.chooseDictationLanguage("ro-RO")
        XCTAssertEqual(SpeechModelPicker.languages(settings: settings, preferred: ["ro-RO", "en-RO"]), ["ro", "en"])
        settings.chooseDictationLanguage("en-US")
        settings.keyboardLanguages = [.english]
        XCTAssertEqual(SpeechModelPicker.languages(settings: settings, preferred: ["en-US"]), ["en"])
    }

    @MainActor
    func testAPausedDownloadWaitsForResumeOnAnyConnection() {
        let network = SpeechModelDownloadNetwork(defaults: defaults, isUnmetered: true, watchesConnection: false)
        network.allowMobileData(for: .multilingual)
        network.setPaused(true)
        XCTAssertFalse(network.mayDownload(.multilingual))
        let relaunched = SpeechModelDownloadNetwork(defaults: defaults, isUnmetered: true, watchesConnection: false)
        XCTAssertFalse(relaunched.mayDownload(.english), "at the next launch too")
        for plan in [KeyboardParakeetPlan.unmeasured(language: "en-US", v2Downloaded: false), .awaitingV2Download(language: "en-US")] {
            XCTAssertEqual(
                KeyboardParakeetDownload.hold(plan: plan, unmetered: false, freeBytes: 0, paused: true),
                .paused, "Resume shows whatever else would hold it"
            )
        }
        relaunched.setPaused(false)
        XCTAssertTrue(relaunched.mayDownload(.english))
    }

    func testTheTextSaysWhichOfTwoLanguagesWasSpoken() {
        let settings = MultilingualParakeetSettings(defaults: defaults)
        LanguageSettings(defaults: defaults).keyboardLanguages = [.english, .romanian]
        func heard(_ text: String, in language: String) -> String {
            String(settings.language(of: text, dictatedIn: language, preferred: []).prefix(2))
        }
        let romanian = "Mâine dimineață mergem la piață să cumpărăm pâine și lapte."
        let english = "Tomorrow morning we are going to the market to buy some bread."
        XCTAssertEqual(heard(romanian, in: "en-US"), "ro", "Automatic, with nothing to turn on")
        XCTAssertEqual(heard(english, in: "en-US"), "en")
        LanguageSettings(defaults: defaults).keyboardLanguages = [.english, .polish, .romanian]
        XCTAssertEqual(heard(romanian, in: "en-US"), "ro", "a third keyboard language too")
        LanguageSettings(defaults: defaults).keyboardLanguages = [.english, .romanian]

        LanguageSettings(defaults: defaults).dictationLanguage = "en-US"
        XCTAssertEqual(heard(romanian, in: "en-US"), "en", "picked by hand")
        TwoLanguageDictationSettings(defaults: defaults).isEnabled = true
        XCTAssertEqual(heard(romanian, in: "en-US"), "ro", "unless Two-language dictation is on")
        XCTAssertEqual(heard(romanian, in: "ro-RO"), "ro")
        XCTAssertEqual(heard(english, in: "ro-RO"), "en")
        XCTAssertEqual(heard("OK", in: "ro-RO"), "ro", "too short to tell")
        LanguageSettings(defaults: defaults).keyboardLanguages = [.english]
        XCTAssertEqual(heard(romanian, in: "en-US"), "en", "no other language to pick")
    }

    /// Rares: "why do I still have to select" the language: Automatic says what it hears with each
    /// model, and offers one that knows both where the picked one doesn't.
    func testAutomaticSaysWhatItHearsWithThePickedModel() throws {
        let languages = LanguageSettings(defaults: defaults)
        languages.keyboardLanguages = [.english, .romanian]
        // What the iPhone's last Automatic was doesn't matter.
        languages.automaticDictationLanguage = "en-US"
        func automatic(_ preferred: [String] = ["en-US", "ro-RO"], onDisk: MultilingualModel? = nil, memory: UInt64 = Self.sixGB) -> AutomaticDictation? {
            .current(defaults: defaults, preferred: preferred, physicalMemory: memory) { _, _ in onDisk }
        }

        let english = try XCTUnwrap(automatic())
        XCTAssertEqual(english.hears, ["en-US"])
        XCTAssertEqual(english.misses, ["ro-RO"])
        XCTAssertTrue(english.hasBetterModel)
        XCTAssertEqual(english.summary(), "English only")
        XCTAssertEqual(english.missing(), "Română")
        let romanianFirst = try XCTUnwrap(automatic(["ro-RO", "en-US"]))
        XCTAssertNil(romanianFirst.summary(), "English's model takes no dictation meant to be Romanian")
        XCTAssertTrue(romanianFirst.hasBetterModel)

        let multilingual = MultilingualParakeetSettings(defaults: defaults)
        multilingual.isEnabled = true
        for model in MultilingualModel.allCases {
            multilingual.model = model
            let both = try XCTUnwrap(automatic(onDisk: model))
            XCTAssertEqual(both, AutomaticDictation(hears: ["en-US", "ro-RO"], misses: [], hasBetterModel: false))
            XCTAssertEqual(both.summary(), "English + Română")
        }
        languages.dictationLanguage = "ro-RO"
        XCTAssertEqual(automatic(onDisk: .gigaAM)?.summary(), "English + Română", "what Automatic would hear, under a pick")
        languages.dictationLanguage = nil
        let downloading = try XCTUnwrap(automatic())
        XCTAssertEqual(downloading.summary(), "English only", "English's model dictates meanwhile")
        XCTAssertFalse(downloading.hasBetterModel, "it is already picked")

        // GigaAM doesn't know Czech; Ultra knows all three.
        languages.keyboardLanguages = [.english, .romanian, .czech]
        let czech = try XCTUnwrap(automatic(onDisk: .gigaAM))
        XCTAssertEqual(czech.misses, ["cs-CZ"])
        XCTAssertTrue(czech.hasBetterModel)
        multilingual.model = .ultra
        XCTAssertEqual(automatic(onDisk: .ultra)?.summary(), "English + 2 more")

        XCTAssertNil(automatic(memory: Self.fourGB), "Apple's hears one language")
        OwnSpeechModelsSettings(defaults: defaults).isEnabled = false
        XCTAssertNil(automatic(onDisk: .ultra))
    }

    func testDictateSaysTheLanguageNeedsAnotherModel() {
        func block(_ language: String, _ automatic: AutomaticDictation?) -> KeyboardDictationBlock? {
            .resolve(route: .opensHex(.ownModel), language: language, automatic: automatic, osMajorVersion: 26)
        }
        let english = AutomaticDictation(hears: ["en-US"], misses: ["ro-RO"], hasBetterModel: true)
        XCTAssertEqual(block("ro-RO", english), .languageNotKnown(language: "ro-RO"))
        XCTAssertEqual(block("en-US", english), .ownModel, "English's model isn't here yet")
        XCTAssertEqual(block("ro-RO", nil), .ownModel)
    }

    func testOnlyHexsModelsAskForAModelThatKnowsTheLanguage() async {
        let transcriber = DictationController.ownTranscriber(multilingual: nil, wanted: "ja-JP")
        do {
            try await transcriber.prepare { _ in }
            XCTFail("English's model would hear Japanese as English")
        } catch {
            guard case .languageNotTaken = error as? ParakeetUltraTranscriber.TranscriberError else {
                return XCTFail("\(error)")
            }
        }
        XCTAssertTrue(DictationController.ownTranscriber(multilingual: nil, wanted: "en-GB") is ParakeetTranscriber)
        XCTAssertTrue(DictationController.ownTranscriber(multilingual: "ro-RO", wanted: "ro-RO") is ParakeetUltraTranscriber)
    }
}

private final class FetchedFiles: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    private var last: Int64 = 0

    var paths: [String] { lock.withLock { stored } }
    var bytes: Int64 {
        get { lock.withLock { last } }
        set { lock.withLock { last = newValue } }
    }

    func add(_ path: String) { lock.withLock { stored.append(path) } }
}
