import Accelerate
import CoreML
import Foundation

/// GigaAM Multilingual v2 in Hex and in the keyboard, from the App Group folder
/// `GigaAMDownload` filled: a log-mel frontend, the encoder's five Core ML stages, and the
/// transducer head, which is small enough to run here with Accelerate. It hears its languages
/// without being told which. No network and no Core ML package compilation, as the keyboard needs.
///
/// Its memory follows the length of its window, not the size of its files (which stay mapped),
/// so it reads short windows: see `Window.dictation`.
///
/// Callers serialize `transcribe`.
nonisolated final class GigaAMRuntime: @unchecked Sendable {
    enum Failure: Error, Equatable {
        case damagedFiles
        case missingOutput
    }

    /// The encoder's functions, one set of weights: mel frames of 10 ms.
    enum Window: String, CaseIterable {
        case short, main, medium, long

        /// 5, 10 and 20 s. On 300 FLEURS clips a language, 20 s windows made 3.8% Romanian errors
        /// against 5.0% with 10 s ones alone; 30 s ones added memory and no accuracy.
        static let dictation: [Window] = [.short, .main, .medium]

        var frames: Int {
            switch self {
            case .short: 512
            case .main: 1024
            case .medium: 2048
            case .long: 3072
            }
        }

        /// The longest audio it takes, in 16 kHz samples.
        var samples: Int { (frames - 1) * GigaAMRuntime.hop + GigaAMRuntime.fftSize }
    }

    static let stages = 5
    /// The stage its converter keeps on the CPU for numerical stability.
    static let cpuStage = 1
    static func stageName(_ index: Int) -> String { "stage-0\(index)" }
    static let headFile = "e2e.f32"
    static let melFile = "mel.f32"
    static let windowFile = "window.f32"
    static let languagesFile = "languages.f32"
    static let vocabularyFile = "runtime.json"

    fileprivate static let fftSize = 320
    fileprivate static let hop = 160
    private static let bins = 161
    private static let mels = 64
    private static let width = 1024
    private static let hidden = 320
    private static let languageWidth = 128
    private static let maxSymbols = 3

    private let encoders: [(window: Window, stages: [MLModel])]
    private let head: Data
    private let offsets: [Int]
    private let vocabulary: Int
    private let pieces: [String]
    private let melBank: [Float]
    private let cosines: [Float]
    private let sines: [Float]
    /// The converter's row 0: any language.
    private let language: MLMultiArray

    init(directory: URL, windows: [Window] = Window.dictation, computeUnits: MLComputeUnits = .cpuAndNeuralEngine) throws {
        func floats(_ name: String, _ count: Int) throws -> [Float] {
            let data = try Data(contentsOf: directory.appendingPathComponent(name))
            guard data.count >= count * 4 else { throw Failure.damagedFiles }
            return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(count)) }
        }
        struct Vocabulary: Decodable {
            struct Head: Decodable {
                let shapes: [[Int]]
                let pieces: [String]
            }
            let heads: [String: Head]
        }
        guard let spec = try JSONDecoder().decode(
            Vocabulary.self, from: Data(contentsOf: directory.appendingPathComponent(Self.vocabularyFile))
        ).heads["e2e"], spec.shapes.count == 11 else { throw Failure.damagedFiles }
        pieces = spec.pieces
        vocabulary = spec.shapes[0][0]
        var offsets = [0]
        for shape in spec.shapes { offsets.append(offsets.last! + shape.reduce(1, *)) }
        self.offsets = offsets
        head = try Data(contentsOf: directory.appendingPathComponent(Self.headFile), options: .mappedIfSafe)
        guard head.count == offsets.last! * 4, pieces.count == vocabulary - 1,
              spec.shapes[5] == [Self.hidden, Self.width] else { throw Failure.damagedFiles }

        // `mel.f32` is mels × bins; multiplying frames × bins by it needs bins × mels.
        let bank = try floats(Self.melFile, Self.mels * Self.bins)
        var transposed = bank
        vDSP_mtrans(bank, 1, &transposed, 1, vDSP_Length(Self.bins), vDSP_Length(Self.mels))
        melBank = transposed
        let hann = try floats(Self.windowFile, Self.fftSize)
        var cosines = [Float](repeating: 0, count: Self.fftSize * Self.bins)
        var sines = cosines
        for n in 0..<Self.fftSize {
            for k in 0..<Self.bins {
                let angle = 2 * Double.pi * Double(n * k % Self.fftSize) / Double(Self.fftSize)
                cosines[n * Self.bins + k] = Float(cos(angle)) * hann[n]
                sines[n * Self.bins + k] = Float(sin(angle)) * hann[n]
            }
        }
        self.cosines = cosines
        self.sines = sines
        language = try Self.array([1, Self.languageWidth], try floats(Self.languagesFile, Self.languageWidth))

        encoders = try windows.sorted { $0.frames < $1.frames }.map { window in
            (window, try (0..<Self.stages).map { stage in
                try Task.checkCancellation()
                let configuration = MLModelConfiguration()
                configuration.computeUnits = stage == Self.cpuStage ? .cpuOnly : computeUnits
                configuration.functionName = window.rawValue
                return try MLModel(
                    contentsOf: directory.appendingPathComponent("\(Self.stageName(stage)).mlmodelc"),
                    configuration: configuration
                )
            })
        }
        guard !encoders.isEmpty else { throw Failure.damagedFiles }
    }

    /// Recordings longer than the largest window are split at their quietest moments.
    func transcribe(_ samples: [Float]) throws -> String {
        let longest = encoders.last!.window.samples
        let chunks = CohereNanoFrontend.splitChunks(
            samples, maxSamples: longest, searchStart: longest * 6 / 10, searchEnd: longest - 1_600
        )
        var parts: [String] = []
        for chunk in chunks where !CohereNanoFrontend.isSilent(chunk) {
            try Task.checkCancellation()
            parts.append(try autoreleasepool { try read(chunk) })
        }
        return CohereNanoFrontend.joinTranscripts(parts)
    }

    // MARK: - One window

    private func read(_ samples: ArraySlice<Float>) throws -> String {
        guard samples.count >= Self.fftSize,
              let encoder = encoders.first(where: { $0.window.samples >= samples.count }) else { return "" }
        let frames = (samples.count - Self.fftSize) / Self.hop + 1
        let encoded = try encode(samples, frames: frames, with: encoder)
        return decode(encoded, frames: (frames + 3) / 4)
    }

    private func encode(
        _ samples: ArraySlice<Float>, frames: Int, with encoder: (window: Window, stages: [MLModel])
    ) throws -> MLShapedArray<Float16> {
        let total = encoder.window.frames
        var features = [Float](repeating: 0, count: Self.mels * total)
        mel(samples, frames: frames, total: total, into: &features)
        var mask = [Float](repeating: 0, count: total)
        for frame in 0..<frames { mask[frame] = 1 }
        var values: [String: MLFeatureValue] = [
            "features": MLFeatureValue(multiArray: try Self.array([1, Self.mels, total], features)),
            "mask": MLFeatureValue(multiArray: try Self.array([1, total], mask)),
            "lang": MLFeatureValue(multiArray: language),
        ]
        for stage in encoder.stages {
            let wanted = stage.modelDescription.inputDescriptionsByName
            let output = try stage.prediction(from: MLDictionaryFeatureProvider(
                dictionary: values.filter { wanted[$0.key] != nil }
            ))
            for name in output.featureNames { values[name] = output.featureValue(for: name) }
        }
        guard let encoded = values["encoded"]?.multiArrayValue else { throw Failure.missingOutput }
        return MLShapedArray<Float16>(converting: encoded)
    }

    /// Natural-log mel power, mels × `total`. Frames past the audio stay zero: the mask hides them.
    private func mel(_ samples: ArraySlice<Float>, frames: Int, total: Int, into features: inout [Float]) {
        var windows = [Float](repeating: 0, count: frames * Self.fftSize)
        samples.withUnsafeBufferPointer { source in
            for frame in 0..<frames {
                for n in 0..<Self.fftSize { windows[frame * Self.fftSize + n] = source[frame * Self.hop + n] }
            }
        }
        let count = vDSP_Length(frames), bins = vDSP_Length(Self.bins), size = vDSP_Length(Self.fftSize)
        var real = [Float](repeating: 0, count: frames * Self.bins)
        var imaginary = real
        vDSP_mmul(windows, 1, cosines, 1, &real, 1, count, bins, size)
        vDSP_mmul(windows, 1, sines, 1, &imaginary, 1, count, bins, size)
        for i in real.indices { real[i] = real[i] * real[i] + imaginary[i] * imaginary[i] }
        var energy = [Float](repeating: 0, count: frames * Self.mels)
        vDSP_mmul(real, 1, melBank, 1, &energy, 1, count, vDSP_Length(Self.mels), bins)
        for frame in 0..<frames {
            for mel in 0..<Self.mels {
                features[mel * total + frame] = log(min(max(energy[frame * Self.mels + mel], 1e-9), 1e9))
            }
        }
    }

    // MARK: - The transducer head

    /// Greedy decoding. The head file holds, in order: the embedding, the LSTM's input and
    /// recurrent weights and their biases (gates i, f, g, o), then the joint's encoder,
    /// prediction and output layers, each with its bias.
    private func decode(_ encoded: MLShapedArray<Float16>, frames: Int) -> String {
        let n = Self.hidden, steps = encoded.shape[2]
        let values = encoded.scalars
        return head.withUnsafeBytes { raw in
            let base = raw.bindMemory(to: Float.self).baseAddress!
            func weights(_ index: Int) -> UnsafePointer<Float> { base + offsets[index] }
            /// `matrix` (rows × columns) times `x`, plus `bias`.
            func apply(_ matrix: Int, _ bias: Int, _ x: [Float], rows: Int) -> [Float] {
                var y = [Float](repeating: 0, count: rows)
                vDSP_mmul(weights(matrix), 1, x, 1, &y, 1, vDSP_Length(rows), 1, vDSP_Length(x.count))
                vDSP_vadd(y, 1, weights(bias), 1, &y, 1, vDSP_Length(rows))
                return y
            }
            var state = [Float](repeating: 0, count: n), cell = state
            func predict(_ x: [Float]) -> [Float] {
                let input = apply(1, 3, x, rows: 4 * n), recurrent = apply(2, 4, state, rows: 4 * n)
                func sigmoid(_ v: Float) -> Float { 1 / (1 + exp(-v)) }
                for i in 0..<n {
                    let into = sigmoid(input[i] + recurrent[i])
                    let forget = sigmoid(input[n + i] + recurrent[n + i])
                    let candidate = tanh(input[2 * n + i] + recurrent[2 * n + i])
                    let out = sigmoid(input[3 * n + i] + recurrent[3 * n + i])
                    cell[i] = forget * cell[i] + into * candidate
                    state[i] = out * tanh(cell[i])
                }
                return apply(7, 8, state, rows: n)
            }
            var predicted = predict([Float](repeating: 0, count: n))
            var text = ""
            for step in 0..<min(frames, steps) {
                let heard = apply(5, 6, (0..<Self.width).map { Float(values[$0 * steps + step]) }, rows: n)
                for _ in 0..<Self.maxSymbols {
                    let joined = (0..<n).map { max(0, heard[$0] + predicted[$0]) }
                    let logits = apply(9, 10, joined, rows: vocabulary)
                    var best: Float = 0
                    var token: vDSP_Length = 0
                    vDSP_maxvi(logits, 1, &best, &token, vDSP_Length(vocabulary))
                    guard Int(token) < pieces.count else { break }
                    if token > 0 { text += pieces[Int(token)] }
                    predicted = predict(Array(UnsafeBufferPointer(start: weights(0) + Int(token) * n, count: n)))
                }
            }
            return text.replacingOccurrences(of: "\u{2581}", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func array(_ shape: [Int], _ values: [Float]) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: shape.map { NSNumber(value: $0) }, dataType: .float16)
        array.withUnsafeMutableBufferPointer(ofType: Float16.self) { buffer, _ in
            for i in values.indices { buffer[i] = Float16(values[i]) }
        }
        return array
    }
}
