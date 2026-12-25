import CoreGraphics
import Foundation

// swipe-eval: reads a set of swipes (sets.py) with Hex's own swipe decoder, on English's keys
// with Romanian beside them, as Bilingual swipe reads a stroke (README.md).
//
//   swipe-eval <set.tsv> [--from N] [--to N]
//
// One JSON line a swipe: the word meant, and its first four readings each way. "ship" mixes the
// two languages as origin/dev did (ShippedMix below), "weight" with one language weight, "spell"
// with Romanian's spellings, "fixed" with both, as the keyboard does now; "en", "ro" and
// "roSpelled" are each decoder alone. score.py turns them into figures.

setvbuf(stdout, nil, _IOFBF, 1 << 20)
let args = CommandLine.arguments
guard args.count >= 2 else { fatalError("usage: swipe-eval <set.tsv> [--from N] [--to N]") }

func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    return args[i + 1]
}

/// HEX_MODELS, or ios/HEXKeyboard/TypingModel beside this benchmark.
let modelDir = ProcessInfo.processInfo.environment["HEX_MODELS"]
    ?? URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../HEXKeyboard/TypingModel").standardizedFileURL.path

/// An iPhone's letter keys at a 39 x 54 pt pitch, q's centre half a pitch in: the grid sets.py
/// writes its points on.
let pitch = CGSize(width: 39, height: 54)
func qwertyKeys() -> TypingDecoder.Keys {
    var centres: [Character: CGPoint] = [:]
    for (r, row) in ["qwertyuiop", "asdfghjkl", "zxcvbnm"].enumerated() {
        let left = (10.0 - Double(row.count)) / 2
        for (i, c) in row.enumerated() {
            centres[c] = CGPoint(x: (left + Double(i) + 0.5) * pitch.width, y: (Double(r) + 0.5) * pitch.height)
        }
    }
    return TypingDecoder.Keys(centres: centres, pitch: pitch, bottomRowY: 2.5 * pitch.height)
}

/// English's commonest contractions, which the keyboard reads beside its model
/// (`AutocorrectEngine.englishContractions`, in a UIKit file: these are the ones the sets hold).
let englishContractions = [
    "i'm", "don't", "it's", "i'll", "can't", "that's", "didn't", "you're", "i've", "doesn't",
    "isn't", "there's", "let's", "won't", "what's", "he's", "she's", "wasn't", "i'd", "we're",
    "they're", "haven't", "couldn't", "wouldn't", "aren't", "you'll", "we'll", "shouldn't", "you've",
    "weren't", "hasn't", "hadn't", "who's", "here's", "it'll", "he'll", "she'll", "they'll", "we've",
    "they've", "he'd", "she'd", "we'd", "they'd", "you'd", "how's", "where's", "ain't", "mustn't",
]

func makeDecoder(_ language: String) -> SwipeDecoder {
    guard let model = TypingDecoderModel(url: URL(fileURLWithPath: "\(modelDir)/\(language).hextm")) else {
        fatalError("no typing model for \(language) in \(modelDir)")
    }
    // English's key calibration, as `KeyGaussians.bundled` gives English alone.
    let calibration = language == "en" ? SwipeDecoder.KeyGaussians(url: URL(fileURLWithPath: "\(modelDir)/en.hxkg")) : nil
    var decoder = SwipeDecoder(model: model, keyGaussians: calibration)
    if language == "en" {
        decoder.extraWords = SwipeDecoder.ExtraWords(
            englishContractions, cost: { SwipeDecoder.costOfContraction($0) }, model: model
        )
    }
    return decoder
}

func json(_ text: String) -> String {
    var out = "\""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        default: out.unicodeScalars.append(scalar)
        }
    }
    return out + "\""
}

func texts(_ list: [SwipeDecoder.Candidate]) -> String {
    "[" + list.prefix(4).map { json($0.text) }.joined(separator: ",") + "]"
}

let limit = 8
let keys = qwertyKeys()
let english = makeDecoder("en"), romanian = makeDecoder("ro")
guard let spellings = HexWordList(path: "\(modelDir)/ro.diacritics") else { fatalError("no ro.diacritics in \(modelDir)") }
let enValid = HexWordList(path: "\(modelDir)/en.valid") ?? HexWordList()

/// `AutocorrectEngine.languageLean` for English's keys with Romanian beside them, with the
/// typing models (and en.valid) saying which words a language has, where the iPhone asks its own
/// dictionary (`UITextChecker`): the one part of these figures that isn't the keyboard's code.
func lean(_ before: String) -> Int {
    let sentence = before.components(separatedBy: ". ").last ?? ""
    var total = 0
    for word in sentence.split(separator: " ").suffix(4) where word.count >= 2 {
        let w = String(word)
        let en = english.model.index(of: w), ro = romanian.model.index(of: w)
        let mine = en != nil || enValid.contains(w), theirs = ro != nil
        if mine != theirs {
            total += theirs ? 1 : -1
        } else if mine, w.count >= 3 {
            let myCommon = en.map { english.model.unigramCost($0) <= 10 } ?? false
            let theirCommon = ro.map { romanian.model.unigramCost($0) <= 10 } ?? false
            if myCommon != theirCommon { total += myCommon ? -1 : 1 }
        }
    }
    return total
}

guard let data = FileManager.default.contents(atPath: args[1]), let text = String(data: data, encoding: .utf8) else {
    fatalError("cannot read \(args[1])")
}
let from = Int(option("--from") ?? "") ?? 0, to = Int(option("--to") ?? "") ?? .max
var before = 0.0, after = 0.0
var count = 0
for line in text.split(separator: "\n") {
    let f = line.split(separator: "\t", omittingEmptySubsequences: false)
    guard f.count == 8, let sentence = Int(f[1]), sentence >= from, sentence < to else { continue }
    var points: [CGPoint] = []
    var times: [TimeInterval] = []
    for sample in f[6].split(separator: " ") {
        let v = sample.split(separator: ",")
        guard v.count == 3, let x = Double(v[0]), let y = Double(v[1]), let t = Double(v[2]) else { continue }
        points.append(CGPoint(x: x * pitch.width, y: y * pitch.height))
        times.append(t)
    }
    let previous = f[5].isEmpty ? nil : String(f[5])
    let startsSentence = previous == nil
    let share = SwipeReadings.partnerShare(lean: lean(String(f[7])))

    var clock = Date()
    let en = english.decode(points, times: times, keys: keys, previous: previous, startsSentence: startsSentence, limit: limit)
    let ro = romanian.decode(points, times: times, keys: keys, previous: previous, startsSentence: startsSentence, limit: limit)
    let ship = ShippedMix.mixed(own: en, partner: ro, partnerShare: share, limit: limit)
    before += Date().timeIntervalSince(clock)

    clock = Date()
    let enNow = english.readings(points, times: times, keys: keys, previous: previous, startsSentence: startsSentence, limit: limit, spellings: spellings)
    let roSpelled = romanian.readings(points, times: times, keys: keys, previous: previous, startsSentence: startsSentence, limit: limit, spellings: spellings)
    let fixed = SwipeReadings.mixed(own: enNow, partner: roSpelled, partnerShare: share, limit: limit)
    after += Date().timeIntervalSince(clock)
    count += 1

    let weight = SwipeReadings.mixed(own: en, partner: ro, partnerShare: share, limit: limit)
    let spell = ShippedMix.mixed(own: en, partner: roSpelled, partnerShare: share, limit: limit)
    print(
        "{\"set\":\(json(String(f[0]))),\"s\":\(f[1]),\"p\":\(f[2]),\"word\":\(json(String(f[3]))),\"lang\":\(json(String(f[4]))),"
            + "\"prev\":\(json(String(f[5]))),\"stop\":\(f[7].hasSuffix(". ")),\"share\":\(String(format: "%.2f", share)),"
            + "\"ship\":\(texts(ship)),\"weight\":\(texts(weight)),\"spell\":\(texts(spell)),\"fixed\":\(texts(fixed)),"
            + "\"en\":\(texts(en)),\"ro\":\(texts(ro)),\"roSpelled\":\(texts(roSpelled))}"
    )
}
let each = 1000 / Double(max(1, count))
FileHandle.standardError.write(
    "\(count) swipes; both languages read and mixed in \(String(format: "%.2f", before * each)) ms a swipe before, \(String(format: "%.2f", after * each)) ms after\n"
        .data(using: .utf8)!
)

/// `SwipeTyping.mixed` as origin/dev had it before `SwipeReadings.mixed` (400d553e): each
/// reading weighed with its own decoder's language weight. Kept for the "before" figures.
enum ShippedMix {
    static func mixed(
        own: [SwipeDecoder.Candidate],
        partner: [SwipeDecoder.Candidate],
        partnerShare: Double,
        limit: Int
    ) -> [SwipeDecoder.Candidate] {
        guard !partner.isEmpty, partnerShare > 0 else { return Array(own.prefix(limit)) }
        struct Entry {
            var candidate: SwipeDecoder.Candidate
            var rest: Double
            var ownLM: Double?
            var partnerLM: Double?
            var order: Int
        }
        var entries: [String: Entry] = [:]
        var order = 0
        func add(_ item: SwipeDecoder.Candidate, partner isPartner: Bool) {
            let rest = item.cost - item.lmWeight * item.lm
            let key = item.text.lowercased()
            if var entry = entries[key] {
                if isPartner { entry.partnerLM = min(entry.partnerLM ?? .infinity, item.lm) } else { entry.ownLM = min(entry.ownLM ?? .infinity, item.lm) }
                if rest < entry.rest {
                    entry.rest = rest
                    entry.candidate = item
                }
                entries[key] = entry
            } else {
                entries[key] = Entry(
                    candidate: item, rest: rest,
                    ownLM: isPartner ? nil : item.lm, partnerLM: isPartner ? item.lm : nil, order: order
                )
                order += 1
            }
        }
        own.forEach { add($0, partner: false) }
        partner.forEach { add($0, partner: true) }
        var result: [(SwipeDecoder.Candidate, Int)] = []
        for entry in entries.values {
            var probability = 0.0
            if let lm = entry.ownLM { probability += (1 - partnerShare) * exp(-lm) }
            if let lm = entry.partnerLM { probability += partnerShare * exp(-lm) }
            var candidate = entry.candidate
            let lm = probability > 0 ? -log(probability) : candidate.lm
            candidate.lm = lm
            candidate.cost = entry.rest + candidate.lmWeight * lm
            result.append((candidate, entry.order))
        }
        return result
            .sorted { $0.0.cost != $1.0.cost ? $0.0.cost < $1.0.cost : $0.1 < $1.1 }
            .prefix(limit)
            .map(\.0)
    }
}
