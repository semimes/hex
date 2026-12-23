import SwiftUI

/// Settings › Dictation › Speech model: every model of Hex's, each with how it did in public
/// tests (`SpeechModelBenchmark`), its languages, its download and where this iPhone runs it. One
/// is picked at a time. It sits on the settings that were there before
/// (`MultilingualParakeetSettings`, `CohereNanoSettings`), so what someone had stays picked.
enum SpeechModelOption: String, CaseIterable {
    case parakeetUltra
    case parakeetV3
    case gigaAM
    case parakeetV2
    case parakeet110M
    case cohereNano

    static var current: SpeechModelOption {
        if CohereNanoSettings().isEnabled { return .cohereNano }
        let multilingual = MultilingualParakeetSettings()
        guard multilingual.isEnabled else { return EnglishModel.picked() == .small ? .parakeet110M : .parakeetV2 }
        return switch multilingual.model {
        case .ultra: .parakeetUltra
        case .v3: .parakeetV3
        case .gigaAM: .gigaAM
        }
    }

    nonisolated var multilingualModel: MultilingualModel? {
        switch self {
        case .parakeetUltra: .ultra
        case .parakeetV3: .v3
        case .gigaAM: .gigaAM
        case .parakeetV2, .parakeet110M, .cohereNano: nil
        }
    }

    nonisolated var englishModel: EnglishModel? {
        switch self {
        case .parakeetV2: .v2
        case .parakeet110M: .small
        case .parakeetUltra, .parakeetV3, .gigaAM, .cohereNano: nil
        }
    }

    /// The languages it knows (ISO 639-1), measured or not.
    nonisolated var languages: Set<String> {
        multilingualModel?.languages ?? Set(benchmark.errors.keys)
    }

    /// The models' own names, the same in every language.
    var name: String {
        switch self {
        case .parakeetUltra: "Parakeet Ultra"
        case .parakeetV3: "Parakeet V3"
        case .gigaAM: "GigaAM v2"
        case .parakeetV2, .parakeet110M: englishModel?.name ?? ""
        case .cohereNano: "Cohere Nano"
        }
    }

    @MainActor
    var bytes: Int64 {
        switch self {
        case .parakeetUltra, .parakeetV3, .gigaAM: multilingualModel?.expectedBytes ?? 0
        case .parakeetV2, .parakeet110M: englishModel?.bytes ?? 0
        case .cohereNano: CohereNanoModelStore.release.bytes
        }
    }

    var directory: URL {
        if let multilingualModel { return SpeechModelStore.folder(of: multilingualModel) }
        if let englishModel { return SpeechModelStore.folder(of: englishModel) }
        return CohereNanoModelStore.directory
    }

    @MainActor
    var isDownloaded: Bool {
        self == .cohereNano ? CohereNanoDownload.shared.isInstalled : SpeechModelStore.isComplete(directory)
    }

    /// Where this iPhone has the memory for a model: an estimate until it has loaded here.
    enum Support: Equatable {
        case everywhere
        /// Only in Hex: the keyboard has too little memory for it.
        case appOnly
        /// Nowhere: the memory (GB) it needs.
        case needs(Int)
    }

    /// From the iPhone's memory and, once the keyboard has opened here, the limit it measured.
    /// The 14-language one checks what is free as it loads in Hex.
    nonisolated func support(
        physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory,
        keyboardLimit: Int? = KeyboardParakeetSettings().keyboardLimit
    ) -> Support {
        if self == .cohereNano {
            return CohereNanoModelStore.isKeyboardEligible(physicalMemory: physicalMemory) ? .everywhere : .appOnly
        }
        let needed = englishModel?.minimumPhysicalMemory ?? MultilingualParakeetSettings.minimumPhysicalMemory
        guard physicalMemory >= needed else { return .needs(self == .parakeet110M ? 4 : 6) }
        if let keyboardLimit, keyboardLimit < KeyboardParakeetBudget.requiredLimit { return .appOnly }
        return .everywhere
    }

    func runs() -> Bool {
        if case .needs = support() { return false }
        return true
    }

    /// Picks it: its download starts on Wi-Fi (or after Use mobile data), and the model Hex has
    /// keeps dictating until the new one is ready.
    @MainActor
    func select() {
        guard self != Self.current else { return }
        let controller = DictationController.shared
        let cohere = CohereNanoSettings()
        SpeechModelDownloadNetwork.shared.setPaused(false)
        if self == .cohereNano {
            cohere.isEnabled = true
            CohereNanoDownload.shared.switchTurnedOn()
            controller.cohereNanoChanged()
            return
        }
        let leavesCohere = cohere.isEnabled
        if leavesCohere {
            cohere.isEnabled = false
            CohereNanoDownload.shared.switchTurnedOff()
        }
        Task {
            if let model = multilingualModel, model != MultilingualParakeetSettings().model {
                SpeechModelDownloadNetwork.shared.forgetMobileData()
                await controller.pickMultilingualModel(model)
                if MultilingualParakeetSettings().isEnabled { controller.multilingualParakeetChanged() }
            }
            if let model = englishModel, model != .picked() {
                SpeechModelDownloadNetwork.shared.forgetMobileData()
                await controller.pickEnglishModel(model)
                if SpeechModelStore.isComplete(directory) {
                    controller.englishModelDownloaded()
                } else if KeyboardParakeetSettings().isEnabled {
                    controller.startKeyboardParakeetDownloadIfWanted()
                } else if !MultilingualParakeetSettings().isEnabled {
                    // Speech model in keyboard off: Hex downloads it for itself.
                    controller.prepareModel(candidate: ParakeetTranscriber(model: model))
                }
            }
            (multilingualModel == nil ? SpeechModelChoice.english : .multilingual).select()
            if leavesCohere { controller.cohereNanoChanged() }
        }
    }

    /// Whether Remove shows: on the iPhone, not picked, and not what Hex dictates with while the
    /// picked one downloads.
    @MainActor
    var canRemove: Bool {
        guard self != Self.current, isDownloaded else { return false }
        let transcriber = DictationController.shared.transcriber
        if let multilingualModel { return (transcriber as? ParakeetUltraTranscriber)?.model != multilingualModel }
        if let englishModel { return (transcriber as? ParakeetTranscriber)?.model != englishModel }
        return !(transcriber is CohereNanoTranscriber)
    }

    @MainActor
    func remove() {
        if let multilingualModel {
            ParakeetUltraModel.remove(from: SpeechModelStore.folder(of: multilingualModel))
        } else if let englishModel {
            englishModel.remove()
        } else {
            CohereNanoDownload.shared.remove()
        }
    }
}

/// The picker's rows in the speech model card.
struct SpeechModelPicker: View {
    let selected: SpeechModelOption
    let onSelect: (SpeechModelOption) -> Void
    /// The model whose languages are open.
    @State private var open: SpeechModelOption?
    @State private var revision = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let _ = revision
        let languages = Self.languages()
        VStack(alignment: .leading, spacing: 0) {
            SettingsRowLabel(
                title: String(localized: "Speech model"),
                detail: String(localized: "This iPhone has \(Self.memoryGB()) GB of memory")
            )
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 4)
            ForEach(SpeechModelOption.allCases, id: \.self) { option in
                row(option, languages: languages)
                if open == option { details(option) }
            }
            VStack(alignment: .leading, spacing: 4) {
                let used = SpeechModelOption.allCases.filter(\.isDownloaded)
                    .reduce(Int64(0)) { $0 + KeyboardParakeetDownload.bytesOnDisk($1.directory) }
                if used >= 1_000_000 {
                    Text("Models use \(KeyboardParakeetDownload.wholeMegabytes(used)) on this iPhone.")
                }
                Text("Errors are words wrong in the FLEURS test. Times are from one laptop, the same for every model, not an iPhone. Published by Handy.")
            }
            .font(.footnote)
            .foregroundStyle(HexTheme.textFaint)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 12)
        }
    }

    /// The languages whose errors a row shows: the dictation language, the keyboard's and the
    /// iPhone's others, then English, two at most.
    static func languages(
        settings: LanguageSettings = LanguageSettings(),
        preferred: [String] = Locale.preferredLanguages
    ) -> [String] {
        let wanted = [settings.wantedDictationLanguage(preferred: preferred)].compactMap { $0 }
            + settings.keyboardLanguages.map(\.inputModeLanguage) + preferred + ["en"]
        var codes: [String] = []
        for code in wanted.compactMap({ Locale(identifier: $0).language.languageCode?.identifier })
        where !codes.contains(code) {
            codes.append(code)
        }
        return Array(codes.prefix(2))
    }

    /// 5.5 GB is a 6 GB iPhone: iOS keeps some for itself.
    static func memoryGB(_ physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Int {
        Int((Double(physicalMemory) / Double(1 << 30)).rounded(.up))
    }

    private static func name(_ code: String) -> String {
        Locale.current.localizedString(forLanguageCode: code) ?? code
    }

    private static func percent(_ error: Double) -> String {
        (error / 100).formatted(.percent.precision(.fractionLength(1)))
    }

    private static func errors(_ error: Double?) -> String {
        error.map(percent) ?? String(localized: "Not measured")
    }

    private func row(_ option: SpeechModelOption, languages: [String]) -> some View {
        let isSelected = option == selected
        let runs = option.runs()
        let benchmark = option.benchmark
        return HStack(alignment: .top, spacing: 0) {
            Button {
                onSelect(option)
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? HexTheme.success : HexTheme.textFaint)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(option.name)
                                .font(.body)
                                .foregroundStyle(runs ? HexTheme.textBase : HexTheme.textMuted)
                            Spacer(minLength: 8)
                            Text(option.isDownloaded
                                ? String(localized: "On this iPhone")
                                : KeyboardParakeetDownload.wholeMegabytes(option.bytes))
                                .font(.footnote)
                                .foregroundStyle(HexTheme.textMuted)
                        }
                        ForEach(languages, id: \.self) { code in
                            stat(
                                String(localized: "\(Self.name(code)) errors"),
                                option.languages.contains(code)
                                    ? Self.errors(benchmark.errors[code]) : String(localized: "Not supported"),
                                isMissing: benchmark.errors[code] == nil
                            )
                        }
                        stat(
                            String(localized: "Time for 30 s of speech"),
                            String(localized: "\(benchmark.secondsPer30s.formatted(.number.precision(.fractionLength(1)))) s")
                        )
                        support(option.support())
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.leading, 16)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!runs)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("speech-model-\(option.rawValue)")

            Button {
                withAnimation(HexMotion.settleAnimation(reduceMotion: reduceMotion)) {
                    open = open == option ? nil : option
                }
            } label: {
                Image(systemName: open == option ? "chevron.up" : "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(option.name) languages"))
            .accessibilityValue(open == option ? Text("Expanded") : Text("Collapsed"))
            .accessibilityIdentifier("speech-model-languages-\(option.rawValue)")
        }
    }

    private func stat(_ label: String, _ value: String, isMissing: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .foregroundStyle(HexTheme.textMuted)
            Spacer(minLength: 8)
            Text(value)
                .monospacedDigit()
                .foregroundStyle(isMissing ? HexTheme.textFaint : HexTheme.textBase)
        }
        .font(.footnote)
    }

    private func support(_ support: SpeechModelOption.Support) -> some View {
        let (icon, text, color): (String, String, Color) = switch support {
        case .everywhere:
            ("checkmark", String(localized: "Should run in Vox and the keyboard"), HexTheme.success)
        case .appOnly:
            ("minus", String(localized: "Should run in Vox, not in the keyboard"), HexTheme.textMuted)
        case .needs(let memory):
            ("xmark", String(localized: "Can't run here: needs \(memory) GB"), HexTheme.danger)
        }
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: icon).font(.caption2.weight(.bold))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(color)
        .padding(.top, 1)
    }

    /// Every language it knows, the fewest errors first, and Remove.
    private func details(_ option: SpeechModelOption) -> some View {
        let errors = option.benchmark.errors
        let languages = option.languages.sorted { (errors[$0] ?? .infinity, $0) < (errors[$1] ?? .infinity, $1) }
        return VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 130), spacing: 16, alignment: .leading)], alignment: .leading, spacing: 5
            ) {
                ForEach(languages, id: \.self) { code in
                    stat(Self.name(code), errors[code].map(Self.percent) ?? "–", isMissing: errors[code] == nil)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Self.name(code))
                        .accessibilityValue(Self.errors(errors[code]))
                }
            }
            if option.canRemove {
                Button("Remove (\(KeyboardParakeetDownload.wholeMegabytes(KeyboardParakeetDownload.bytesOnDisk(option.directory))))") {
                    option.remove()
                    revision += 1
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textBase)
                .buttonStyle(MultilingualStatusButtonStyle())
                .accessibilityIdentifier("speech-model-remove-\(option.rawValue)")
            }
        }
        .padding(.leading, 50)
        .padding(.trailing, 44)
        .padding(.bottom, 12)
    }
}
