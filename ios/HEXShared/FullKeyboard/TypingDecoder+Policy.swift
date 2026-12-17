import Foundation

extension TypingDecoder {
    /// Geometric centres, not Gaussian means: a learned offset must not turn a precise
    /// literal into evidence for another word. Missing or stale tap sequences do not count.
    static func areCentered(_ taps: [CGPoint], on word: String, keys: Keys) -> Bool {
        guard !taps.isEmpty, taps.count == word.count else { return false }
        return zip(taps, word.lowercased()).allSatisfy { tap, letter in
            guard let center = keys.centres[letter] else { return false }
            return hypot(tap.x - center.x, tap.y - center.y) <= 0.01
        }
    }

    /// Whether every tap of `word` lands nearer its own geometric key centre than any other
    /// key's and within `maxPitch` normalised key pitches of that centre.
    static func arePrecise(_ taps: [CGPoint], on word: String, keys: Keys, maxPitch: Double) -> Bool {
        guard !taps.isEmpty, taps.count == word.count, keys.pitch.width > 0, keys.pitch.height > 0 else { return false }
        let limitSq = maxPitch * maxPitch
        let pw = Double(keys.pitch.width), ph = Double(keys.pitch.height)
        for (tap, letter) in zip(taps, word.lowercased()) {
            guard let center = keys.centres[letter] else { return false }
            let dx = Double(tap.x - center.x) / pw
            let dy = Double(tap.y - center.y) / ph
            let distSq = dx * dx + dy * dy
            guard distSq <= limitSq else { return false }
            for (other, otherCenter) in keys.centres where other != letter {
                let odx = Double(tap.x - otherCenter.x) / pw
                let ody = Double(tap.y - otherCenter.y) / ph
                if odx * odx + ody * ody <= distSq { return false }
            }
        }
        return true
    }

    /// Keep the seven-nat wall except for a single spatially ambiguous substitution with
    /// strong explicit left context. Edits, short words, unknown pairs and exact taps keep it.
    func contextualMargin(
        _ margin: Double, typed: String, reading: String, previous: String?, literalLM: Double,
        costs: [[Double]], taps: [CGPoint], keys: Keys
    ) -> Double {
        guard supportsContextualSlip(typed: typed, reading: reading, previous: previous,
                                     literalLM: literalLM, taps: taps, keys: keys),
              let literal = model.encode(typed), let candidate = model.encode(reading),
              let changed = literal.indices.first(where: { literal[$0] != candidate[$0] }),
              costs[changed][Int(candidate[changed])] - costs[changed][Int(literal[changed])] <= 1.5 else { return margin }
        return min(margin, parameters.contextualValidMargin)
    }

    func supportsContextualSlip(
        typed: String, reading: String, previous: String?, literalLM: Double? = nil,
        taps: [CGPoint], keys: Keys
    ) -> Bool {
        guard model.language == "en" || model.language == "ro", typed.count >= 3,
              Self.isSingleNeighborSubstitution(from: typed, to: reading, keys: keys),
              let previous, model.hasPair(previous, reading),
              let candidateLM = model.cost(of: reading, after: previous),
              let candidateBackoff = model.cost(of: reading, after: nil),
              candidateBackoff - candidateLM >= 1.5,
              (literalLM ?? model.cost(of: typed, after: previous) ?? parameters.unknownValidCost) - candidateLM >= 3,
              taps.count == typed.count else { return false }
        for (i, pair) in zip(typed, reading).enumerated() where pair.0 != pair.1 {
            guard let center = keys.centres[pair.0], let neighbor = keys.centres[pair.1] else { return false }
            let dx = (neighbor.x - center.x) / keys.pitch.width, dy = (neighbor.y - center.y) / keys.pitch.height
            let tx = (taps[i].x - center.x) / keys.pitch.width, ty = (taps[i].y - center.y) / keys.pitch.height
            return tx * dx + ty * dy >= 0.25 * (dx * dx + dy * dy)
        }
        return false
    }

    static func isSingleNeighborSubstitution(from typed: String, to candidate: String, keys: Keys) -> Bool {
        guard !candidate.contains(" "), keys.pitch.width > 0, keys.pitch.height > 0,
              typed.count == candidate.count else { return false }
        var diff: (Character, Character)?
        for (lhs, rhs) in zip(typed, candidate) where lhs != rhs {
            guard diff == nil else { return false }
            diff = (lhs, rhs)
        }
        guard let (from, to) = diff, let p = keys.centres[from], let q = keys.centres[to] else { return false }
        let dx = abs(p.x - q.x) / keys.pitch.width
        let dy = abs(p.y - q.y) / keys.pitch.height
        return dx <= 1.15 && dy <= 1.15
    }
}
