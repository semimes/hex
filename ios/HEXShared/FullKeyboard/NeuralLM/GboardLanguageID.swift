import Accelerate
import Foundation

nonisolated struct GboardLanguageID: Sendable {
    struct Odds: Equatable, Sendable {
        let english: Double
        let romanian: Double

        var romanianPreference: Double { romanian - english }
    }

    private struct Quantization: Sendable {
        let scale: Float
        let zero: Int

        func encode(_ value: Float) -> UInt8 {
            UInt8(clamping: Int((value / scale).rounded()) + zero)
        }

        func decode(_ value: UInt8) -> Float { Float(Int(value) - zero) * scale }
    }

    private struct Layer: Sendable {
        let weights: [Float]
        let bias: [Float]
        let output: Quantization
        let width: Int

        func apply(_ input: [Float], frames: Int) -> [UInt8] {
            let channels = bias.count
            var result = [Float](repeating: 0, count: frames * channels)
            weights.withUnsafeBufferPointer { w in
                input.withUnsafeBufferPointer { x in
                    result.withUnsafeMutableBufferPointer { y in
                        vDSP_mmul(x.baseAddress!, 1, w.baseAddress!, 1, y.baseAddress!, 1,
                                  vDSP_Length(frames), vDSP_Length(channels), vDSP_Length(width))
                    }
                }
            }
            return result.enumerated().map { output.encode($0.element + bias[$0.offset % channels]) }
        }

        func convolve(_ input: [Float], frames: Int, kernel: Int) -> [UInt8] {
            let depth = width / kernel
            if kernel == 1 { return apply(input, frames: frames) }
            let padded = input + [Float](repeating: 0, count: (kernel - 1) * depth)
            var windows: [Float] = []
            windows.reserveCapacity(frames * width)
            for frame in 0..<frames { windows.append(contentsOf: padded[(frame * depth)..<(frame * depth + width)]) }
            return apply(windows, frames: frames)
        }
    }

    private struct Branch: Sendable {
        let attention: Layer
        let values: Layer
        let pool: Quantization
    }

    private let projection: Quantization
    private let joined: Quantization
    private let attention: Layer
    private let values: Layer
    private let branches: [Branch]
    private let output: Layer

    init?(data input: Data) {
        let data = Data(input)
        guard data.count == 219_432, data.prefix(4) == Data("GLI1".utf8) else { return nil }
        var cursor = 4
        func u32() -> UInt32 {
            defer { cursor += 4 }
            return data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: cursor, as: UInt32.self)) }
        }
        func quantization() -> Quantization? {
            let scale = Float(bitPattern: u32()), zero = Int(Int32(bitPattern: u32()))
            guard scale.isFinite, (0.00001...1).contains(scale), (0...255).contains(zero) else { return nil }
            return Quantization(scale: scale, zero: zero)
        }
        func layer(_ width: Int, _ channels: Int, input: Quantization) -> Layer? {
            guard let quant = quantization(), let output = quantization() else { return nil }
            let count = width * channels
            let raw = data[cursor..<(cursor + count)]
            cursor += count
            let weights = (0..<width).flatMap { column in
                (0..<channels).map { row in quant.decode(raw[raw.startIndex + row * width + column]) }
            }
            let bias = (0..<channels).map { _ in Float(Int32(bitPattern: u32())) * input.scale * quant.scale }
            return Layer(weights: weights, bias: bias, output: output, width: width)
        }
        guard let projection = quantization(), let joined = quantization(),
              let values = layer(256, 40, input: projection), let attention = layer(256, 40, input: projection) else { return nil }
        var branches: [Branch] = []
        for kernel in 1...5 {
            guard let logits = layer(40 * kernel, 32 * kernel, input: attention.output),
                  let terms = layer(40 * kernel, 32 * kernel, input: values.output),
                  let pool = quantization() else { return nil }
            branches.append(Branch(attention: logits, values: terms, pool: pool))
        }
        guard let output = layer(480, 111, input: joined), cursor == data.count else { return nil }
        self.projection = projection
        self.joined = joined
        self.attention = attention
        self.values = values
        self.branches = branches
        self.output = output
    }

    func odds(for text: String) -> Odds? {
        let tokens = text.unicodeScalars.prefix(128)
        guard tokens.filter({ $0.properties.isAlphabetic }).count >= 3 else { return nil }
        let frames = tokens.count + 1
        let projected = (tokens.map { $0.properties.lowercaseMapping } + ["<EOS>"])
            .flatMap { Self.project($0).map(projection.decode) }
        let attentionRows = attention.apply(projected, frames: frames).map(attention.output.decode)
        let valueRows = values.apply(projected, frames: frames).map(values.output.decode)
        var joinedInput: [Float] = []
        joinedInput.reserveCapacity(480)
        for (index, branch) in branches.enumerated() {
            let channels = branch.values.bias.count
            let logits = branch.attention.convolve(attentionRows, frames: frames, kernel: index + 1)
            let terms = branch.values.convolve(valueRows, frames: frames, kernel: index + 1)
            for channel in 0..<channels {
                let positions = stride(from: channel, to: logits.count, by: channels)
                let maxLogit = positions.map { logits[$0] }.max() ?? 0
                var numerator: Float = 0, denominator: Float = 0
                for position in positions {
                    let weight = expf(Float(Int(logits[position]) - Int(maxLogit)) * branch.attention.output.scale)
                    numerator += weight * branch.values.output.decode(terms[position])
                    denominator += weight
                }
                joinedInput.append(joined.decode(joined.encode(branch.pool.decode(branch.pool.encode(numerator / denominator)))))
            }
        }
        let logits = output.apply(joinedInput, frames: 1).map { Double(output.output.decode($0)) }
        guard let maxLogit = logits.max() else { return nil }
        let probabilities = logits.map { exp($0 - maxLogit) }
        let total = probabilities.reduce(0, +)
        return Odds(english: probabilities[20] / total, romanian: probabilities[80] / total)
    }

    /// Character projection adapted from TensorFlow Models' seq_flow_lite, Copyright
    /// 2020 The TensorFlow Authors. Licensed under Apache 2.0
    /// (https://www.apache.org/licenses/LICENSE-2.0).
    static func project(_ token: String) -> [UInt8] {
        let multiplier: UInt64 = 0xc6a4a7935bd1e995
        let alternate: UInt64 = 0x9e3779b97f4a7835
        let bytes = Array(token.utf8)
        func mix(_ value: UInt64) -> UInt64 { value ^ (value >> 47) }
        var low = UInt64(bytes.count) &* multiplier, high: UInt64 = 0
        for offset in stride(from: 0, to: bytes.count, by: 8) {
            let chunk = bytes[offset..<min(offset + 8, bytes.count)]
            let word = chunk.reversed().reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
            low ^= chunk.count == 8 ? mix(word &* multiplier) &* multiplier : word
            low = low &* multiplier
            high ^= low
        }
        low = mix(low) &* multiplier
        high = mix((high ^ low) &* alternate) &* alternate
        low = mix(low)
        let map: [UInt8] = [127, 255, 0, 127]
        var features: [UInt8] = []
        features.reserveCapacity(256)
        for _ in 0..<4 {
            for word in [low, high] {
                features.append(contentsOf: stride(from: 0, to: 64, by: 2).map { map[Int((word >> $0) & 3)] })
            }
            let mixed = mix(low) &* multiplier
            low = mix((high ^ mixed) &* alternate) &* alternate
            high = mix(mixed)
        }
        return features
    }
}

nonisolated final class GboardLanguageIDCache: @unchecked Sendable {
    private let url: URL
    private let queue = DispatchQueue(label: "hex.gboard-language-id", qos: .userInitiated)
    private let lock = NSLock()
    private var stamp = 0
    private var requested: String?
    private var ready: (String, GboardLanguageID.Odds)?
    private var model: GboardLanguageID?
    private var unavailable = false

    init(url: URL) { self.url = url }

    static func sentence(in before: String) -> String {
        String(before.suffix(120).reversed().prefix {
            $0 != "." && $0 != "!" && $0 != "?" && !$0.isNewline
        }.reversed()).trimmingCharacters(in: .whitespaces)
    }

    func odds(before: String) -> GboardLanguageID.Odds? {
        let text = Self.sentence(in: before)
        return lock.withLock { ready?.0 == text ? ready?.1 : nil }
    }

    func prefetch(before: String, completion: @escaping @Sendable () -> Void) {
        let text = Self.sentence(in: before)
        guard text.unicodeScalars.filter({ $0.properties.isAlphabetic }).count >= 3 else { return }
        let ticket = lock.withLock { () -> Int? in
            guard requested != text else { return nil }
            requested = text
            stamp += 1
            return stamp
        }
        guard let ticket else { return }
        queue.async { [weak self] in
            guard let self, !self.unavailable, self.lock.withLock({ self.stamp == ticket }) else { return }
            if self.model == nil {
                self.model = (try? Data(contentsOf: self.url)).flatMap { GboardLanguageID(data: $0) }
                self.unavailable = self.model == nil
            }
            guard let odds = self.model?.odds(for: text) else { return }
            let publish = self.lock.withLock {
                guard self.stamp == ticket else { return false }
                self.ready = (text, odds)
                return true
            }
            if publish { completion() }
        }
    }

    func clear() {
        let changed = lock.withLock {
            guard requested != nil else { return false }
            stamp += 1
            requested = nil
            ready = nil
            return true
        }
        if changed { queue.async { [weak self] in self?.model = nil } }
    }
}
