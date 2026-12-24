import Foundation

/// How each speech model did in public tests, for Settings › Dictation › Speech model: the
/// numbers T3 Code and Handy show, from `@handy-computer/models` 0.5.0 (MIT,
/// github.com/handy-computer/models). All models ran the same way there: FLEURS's test clips at
/// 8 bits, on one laptop (Ryzen 7 4750U, its graphics). Hex runs Core ML builds of them, so an
/// iPhone's own numbers differ; they compare the models with each other.
nonisolated struct SpeechModelBenchmark {
    /// Percent of words wrong by language (ISO 639-1; characters for Chinese and Japanese).
    let errors: [String: Double]
    /// Seconds to transcribe 30 seconds of speech.
    let secondsPer30s: Double
}

extension SpeechModelOption {
    nonisolated var benchmark: SpeechModelBenchmark {
        switch self {
        case .parakeetUltra:
            SpeechModelBenchmark(errors: [
                "bg": 11.04, "cs": 11.04, "da": 15.98, "de": 4.58, "el": 32.25, "en": 4.26,
                "es": 3.06, "et": 14.44, "fi": 11.14, "fr": 4.66, "hr": 11.3, "hu": 13.09,
                "it": 2.34, "lt": 17.06, "lv": 18.04, "mt": 17.01, "nl": 6.7, "pl": 6.16,
                "pt": 4.16, "ro": 10.12, "ru": 5.63, "sk": 7.83, "sl": 18.98, "sv": 12.83,
                "uk": 5.71,
            ], secondsPer30s: 1.30)
        case .parakeetV3:
            SpeechModelBenchmark(errors: [
                "bg": 12.81, "cs": 12.31, "da": 18.64, "de": 5.24, "el": 35.33, "en": 4.83,
                "es": 3.65, "et": 17.96, "fi": 13.3, "fr": 5.3, "hr": 12.59, "hu": 16.06,
                "it": 3.02, "lt": 22.2, "lv": 23.77, "mt": 20.63, "nl": 7.66, "pl": 7.37,
                "pt": 4.96, "ro": 12.62, "ru": 6.54, "sk": 10.19, "sl": 24.3, "sv": 15.25,
                "uk": 6.84,
            ], secondsPer30s: 1.20)
        case .gigaAM:
            // Bashkir, Tatar and Turkmen aren't in the published numbers.
            SpeechModelBenchmark(errors: [
                "az": 6.67, "be": 4.43, "de": 3.87, "en": 4.52, "es": 2.93, "fr": 4.36,
                "hy": 4.5, "it": 2.04, "ka": 6.51, "kk": 4.79, "ky": 5.9, "nl": 4.58,
                "pl": 4.64, "pt": 4.44, "ro": 4.22, "ru": 4.03, "tg": 8.0, "uz": 28.9,
            ], secondsPer30s: 3.10)
        case .parakeetV2:
            SpeechModelBenchmark(errors: [
                "en": 4.11,
            ], secondsPer30s: 1.09)
        case .parakeet110M:
            SpeechModelBenchmark(errors: [
                "en": 6.11,
            ], secondsPer30s: 0.39)
        case .cohereNano:
            SpeechModelBenchmark(errors: [
                "ar": 10.42, "de": 4.4, "el": 8.07, "en": 4.05, "es": 3.31, "fr": 4.86,
                "it": 2.25, "ja": 4.57, "ko": 4.77, "nl": 5.38, "pl": 6.34, "pt": 4.16,
                "vi": 6.71, "zh": 10.04,
            ], secondsPer30s: 0.96)
        }
    }
}

extension SpeechModelOption {
    /// Home's line under Speech model: the model, its English errors and its speed, numbers only.
    var summary: String {
        let numbers = benchmark
        let seconds = numbers.secondsPer30s.formatted(.number.precision(.fractionLength(1)))
        guard let english = numbers.errors["en"] else { return name }
        let errors = (english / 100).formatted(.percent.precision(.fractionLength(1)))
        return String(localized: "\(name) · \(errors) English errors · \(seconds) s per 30 s")
    }
}
