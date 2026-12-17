import Foundation

nonisolated final class GboardEnglishLM: @unchecked Sendable {
    private let url: URL
    private let queue = DispatchQueue(label: "hex.gboard-english-lm", qos: .userInitiated)
    private let lock = NSLock()
    private var generation = 0
    private var requestedKey: String?
    private var ready: TypingLMSnapshot?
    private var model: ContextLanguageModel?
    private var unavailable = false

    init(url: URL) { self.url = url }

    func snapshot(leftContext: String) -> TypingLMSnapshot? {
        let key = TypingLMContext.key(leftContext)
        return lock.withLock { ready?.contextKey == key ? ready : nil }
    }

    func prefetch(leftContext: String, completion: @escaping @Sendable (String) -> Void) {
        let key = TypingLMContext.key(leftContext)
        let sentence = ContextLanguageModel.sentenceWords(key, dropsLast: false)
        guard !sentence.isEmpty else { return }
        let ticket = lock.withLock { () -> Int? in
            guard requestedKey != key, !unavailable else { return nil }
            requestedKey = key
            generation += 1
            return generation
        }
        guard let ticket else { return }
        queue.async { [weak self] in
            guard let self, self.lock.withLock({ self.generation == ticket }) else { return }
            let start = DispatchTime.now()
            if self.model == nil { self.model = ContextLanguageModel(url: self.url) }
            guard let model = self.model else {
                self.lock.withLock { self.unavailable = true }
                return
            }
            let row = model.nextLogProbs(after: sentence)
            let top = model.nextWords(after: sentence, count: 24, allowing: { _ in true }).compactMap { word in
                model.logProbability(of: word, in: row).map { TypingLMSnapshot.Word(text: word, logProb: $0) }
            }
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
            let snapshot = TypingLMSnapshot(contextKey: key, prefetchMS: elapsed, topWords: top, isGboardEnglish: true) { word, _ in
                model.logProbability(of: word, in: row)
            }
            let publish = self.lock.withLock {
                guard self.generation == ticket else { return false }
                self.ready = snapshot
                return true
            }
            if publish { completion(key) }
        }
    }

    func clear() {
        let shouldUnload = lock.withLock {
            guard requestedKey != nil || ready != nil else { return false }
            generation += 1
            requestedKey = nil
            ready = nil
            return true
        }
        if shouldUnload { queue.async { [weak self] in self?.model = nil } }
    }
}
