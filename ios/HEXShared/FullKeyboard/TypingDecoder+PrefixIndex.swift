import Foundation

/// Two-level prefix range index (`depth == 0` and `depth == 1`) and miss-pruned galloping
/// `narrow` for `TypingDecoderModel` and `TypingDecoderWords`.
///
/// Built once from the immutable memory-mapped `.hextm` word table (6–16 KB for bundled
/// languages; capped at `maxSecondLevelLetters` for wide alphabets), eliminating top-of-tree
/// binary searches across 100k+ words while returning the exact same `(lo, hi)` range as a
/// two-pass binary search on every hit and miss.
nonisolated extension TypingDecoderModel {
    struct PrefixRange: Equatable, Sendable {
        let lo: Int32
        let hi: Int32
    }

    struct PrefixIndex: Sendable {
        /// Cap the dense two-letter table so even a synthetic wide alphabet stays within ~34 KB.
        static let maxSecondLevelLetters = 64

        let stride: Int
        let first: [PrefixRange]
        let second: [PrefixRange]

        func range(_ lo: Int, _ hi: Int, wordCount: Int, depth: Int, target: Int, firstByte: () -> Int) -> PrefixRange? {
            guard lo < hi, target > 0, target < stride else { return nil }
            if depth == 0, lo == 0, hi == wordCount { return first[target] }
            guard depth == 1, !second.isEmpty else { return nil }
            let code = firstByte()
            guard code > 0, code < stride, Int(first[code].lo) == lo, Int(first[code].hi) == hi else { return nil }
            return second[code * stride + target]
        }

        static func build(
            base: UnsafeRawPointer,
            offsetsAt: Int,
            blobAt: Int,
            blobSize: Int,
            wordCount: Int,
            letters: Int
        ) -> PrefixIndex {
            guard wordCount <= Int(Int32.max), letters > 0 else {
                return PrefixIndex(stride: 0, first: [], second: [])
            }
            let stride = letters + 1

            @inline(__always) func byteAt(_ i: Int, _ depth: Int) -> Int {
                let s = Int(base.loadUnaligned(fromByteOffset: offsetsAt + 4 * i, as: UInt32.self))
                let e = Int(base.loadUnaligned(fromByteOffset: offsetsAt + 4 * (i + 1), as: UInt32.self))
                guard e <= blobSize, depth < e - s else { return -1 }
                return Int(base.load(fromByteOffset: blobAt + s + depth, as: UInt8.self))
            }

            func fillLevel(
                parentLo: Int,
                parentHi: Int,
                depth: Int,
                into table: inout [PrefixRange],
                offset: Int
            ) {
                var cursor = parentLo
                while cursor < parentHi, byteAt(cursor, depth) < 1 {
                    cursor += 1
                }
                for code in 1..<stride {
                    let start = cursor
                    if cursor < parentHi, byteAt(cursor, depth) == code {
                        cursor = TypingDecoderModel.gallopingUpperBound(
                            after: cursor, upTo: parentHi, byte: code
                        ) { byteAt($0, depth) }
                    }
                    table[offset + code] = PrefixRange(lo: Int32(start), hi: Int32(cursor))
                }
            }

            let empty = PrefixRange(lo: 0, hi: 0)
            var first = [PrefixRange](repeating: empty, count: stride)
            fillLevel(parentLo: 0, parentHi: wordCount, depth: 0, into: &first, offset: 0)

            guard letters <= maxSecondLevelLetters else {
                return PrefixIndex(stride: stride, first: first, second: [])
            }
            var second = [PrefixRange](repeating: empty, count: stride * stride)
            for c1 in 1..<stride {
                let pLo = Int(first[c1].lo)
                let pHi = Int(first[c1].hi)
                guard pLo < pHi else { continue }
                fillLevel(parentLo: pLo, parentHi: pHi, depth: 1, into: &second, offset: c1 * stride)
            }
            return PrefixIndex(stride: stride, first: first, second: second)
        }
    }

    /// Galloping upper bound for `target` in `(first + 1)..<hi`, given `read(first) == target`.
    @inline(__always)
    static func gallopingUpperBound(
        after first: Int,
        upTo hi: Int,
        byte target: Int,
        read: (Int) -> Int
    ) -> Int {
        var lo = first + 1
        guard lo < hi else { return hi }
        var step = 1
        var probe = lo
        while probe < hi {
            if read(probe) <= target {
                lo = probe + 1
                if hi - lo <= step {
                    probe = hi
                    break
                }
                probe = lo + step
                step *= 2
            } else {
                break
            }
        }
        var upper = min(probe, hi)
        while lo < upper {
            let mid = lo + ((upper - lo) / 2)
            if read(mid) <= target { lo = mid + 1 } else { upper = mid }
        }
        return lo
    }
}
