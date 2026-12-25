import Foundation

// chooser LIST < cases > choices. A case: plain<TAB>previous<TAB>next ("-" for none); prints the
// spelling `RomanianDiacritics.choice` leaves (typed plain), then each spelling's score.
let list = HexWordList(url: URL(fileURLWithPath: CommandLine.arguments[1]))!
while let line = readLine() {
    let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
    let previous = parts[1] == "-" ? nil : parts[1], next = parts[2] == "-" ? nil : parts[2]
    let spelled = RomanianDiacritics.choice(for: parts[0], current: parts[0], previous: previous, next: next, in: list) ?? parts[0]
    let scores = RomanianDiacritics.scores(for: parts[0], previous: previous, next: next, in: list)
        .map { "\($0.0) \(String(format: "%.6f", $0.1))" }.joined(separator: " ")
    let other = RomanianDiacritics.alternative(to: spelled, previous: previous, next: next, in: list) ?? "-"
    print("\(parts[0])\t\(spelled)\t\(other)\t\(scores)")
}
