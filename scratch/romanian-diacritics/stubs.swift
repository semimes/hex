import Foundation
// Stand-ins for the app's types, with the signatures the Romanian extension uses, so its file
// type-checks on Linux. Bodies are irrelevant.
enum KeyboardLanguage: String { case english = "en", romanian = "ro" }
struct TypingLearning { var rejected: Set<String> = [] }
final class TypingDecoderModel { let language = "en"; func index(of word: String) -> Int? { nil }; func unigramCost(_ i: Int) -> Double { 0 } }
final class TypingDecoder { let model = TypingDecoderModel() }
@MainActor final class AutocorrectEngine {
    var contextModel: TypingDecoderModel?
    var decoder: TypingDecoder?
    var isEnabled = true
    private(set) var language: KeyboardLanguage = .english
    var workingPartner: AutocorrectEngine? { nil }
    private(set) var suppressedInSession: Set<String> = []
    private(set) var learning = TypingLearning()
    var beforeInput: String?
    func knowsAsTyped(_ token: String) -> Bool { true }
    func isCommon(_ word: String, useContextModel: Bool = true) -> Bool { false }
    func languageLean(_ partner: AutocorrectEngine, before: String, commonFrom: Int = 3, usePartnerContextModel: Bool = false) -> Int { 0 }
    func modelSpelling(of word: String) -> String? { nil }
    static func matchCase(of typed: String, onto target: String) -> String { target }
    static func previousWord(_ before: String, token: String) -> String? { nil }
    static func startsSentence(before: String, token: String) -> Bool { false }
}
extension HexWordList {
    @MainActor static func bundled(_ language: String, _ kind: String = "valid") -> HexWordList? { nil }
}
