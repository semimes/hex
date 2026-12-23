import SwiftUI

/// Settings › Dictation › Speech model: every model of Hex's, each with its languages, its
/// download and whether this iPhone can run it. One is picked at a time. It sits on the settings
/// that were there before (`MultilingualParakeetSettings`, `CohereNanoSettings`), so what
/// someone had stays picked.
enum SpeechModelOption: String, CaseIterable {
    case parakeetUltra
    case parakeetV3
    case parakeetV2
    case cohereNano

    static var current: SpeechModelOption {
        if CohereNanoSettings().isEnabled { return .cohereNano }
        let multilingual = MultilingualParakeetSettings()
        guard multilingual.isEnabled else { return .parakeetV2 }
        return multilingual.model == .ultra ? .parakeetUltra : .parakeetV3
    }

    var multilingualModel: MultilingualModel? {
        switch self {
        case .parakeetUltra: .ultra
        case .parakeetV3: .v3
        case .parakeetV2, .cohereNano: nil
        }
    }

    /// The models' own names, the same in every language.
    var name: String {
        switch self {
        case .parakeetUltra: "Parakeet Ultra"
        case .parakeetV3: "Parakeet V3"
        case .parakeetV2: "Parakeet V2"
        case .cohereNano: "Cohere Nano"
        }
    }

    var detail: String {
        switch self {
        case .parakeetUltra:
            String(localized: "25 European languages, even mixed in one sentence. The most accurate for them.")
        case .parakeetV3:
            String(localized: "The same 25 languages in a smaller download, a little less accurate.")
        case .parakeetV2:
            String(localized: "English only.")
        case .cohereNano:
            String(localized: "14 languages, with Arabic, Chinese, Japanese, Korean and Vietnamese.")
        }
    }

    @MainActor
    var bytes: Int64 {
        switch self {
        case .parakeetUltra, .parakeetV3: multilingualModel?.expectedBytes ?? 0
        case .parakeetV2: KeyboardParakeetDownload.bytes
        case .cohereNano: CohereNanoModelStore.release.bytes
        }
    }

    @MainActor
    var isDownloaded: Bool {
        switch self {
        case .parakeetUltra, .parakeetV3:
            multilingualModel.map { SpeechModelStore.isComplete(SpeechModelStore.folder(of: $0)) } ?? false
        case .parakeetV2: KeyboardParakeetDownload.shared.isDownloaded
        case .cohereNano: CohereNanoDownload.shared.isInstalled
        }
    }

    /// Whether an iPhone with this memory can run it at all. The 14-language one checks what is
    /// free as it loads instead.
    func runs(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> Bool {
        self == .cohereNano || KeyboardParakeetSettings.fits(physicalMemory: physicalMemory)
    }

    /// Where it dictates on this iPhone, when that isn't everywhere.
    func limit(physicalMemory: UInt64 = ProcessInfo.processInfo.physicalMemory) -> String? {
        guard runs(physicalMemory: physicalMemory) else {
            return String(localized: "Needs an iPhone with 6 GB of memory or more")
        }
        guard self == .cohereNano, !CohereNanoModelStore.isKeyboardEligible(physicalMemory: physicalMemory) else {
            return nil
        }
        return String(localized: "Only in the Hex app here: the keyboard needs an iPhone with 8 GB for it")
    }

    /// Picks it: its download starts on Wi-Fi (or after Use mobile data), and the model Hex has
    /// keeps dictating until the new one is ready.
    @MainActor
    func select() {
        guard self != Self.current else { return }
        let controller = DictationController.shared
        let cohere = CohereNanoSettings()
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
            (multilingualModel == nil ? SpeechModelChoice.english : .multilingual).select()
            if leavesCohere { controller.cohereNanoChanged() }
        }
    }
}

/// The picker's rows in the speech model card.
struct SpeechModelPicker: View {
    let selected: SpeechModelOption
    let onSelect: (SpeechModelOption) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRowLabel(title: String(localized: "Speech model"))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)
            ForEach(SpeechModelOption.allCases, id: \.self) { option in
                row(option)
            }
            Text(OwnSpeechModelsSettings().isActive()
                ? "Models download on Wi-Fi. The one you had is removed once the new one works."
                : "Models download on Wi-Fi. Other languages use Apple's speech recognition.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 12)
        }
    }

    private func row(_ option: SpeechModelOption) -> some View {
        let isSelected = option == selected
        let runs = option.runs()
        return Button {
            onSelect(option)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? HexTheme.success : HexTheme.textFaint)
                VStack(alignment: .leading, spacing: 2) {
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
                    Text(option.detail)
                        .font(.footnote)
                        .foregroundStyle(HexTheme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    if let limit = option.limit() {
                        Text(limit)
                            .font(.footnote)
                            .foregroundStyle(HexTheme.textFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!runs)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("speech-model-\(option.rawValue)")
    }
}
