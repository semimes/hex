import Foundation

/// Settings › Labs › Typing statistics: counts of what the keys typed each day, never the text.
nonisolated struct TypingStatsSettings {
    private enum Key {
        static let enabled = "experiments.typingStats"
        static let days = "keyboard.typingStats.days"
    }

    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults) {
        self.defaults = defaults
    }

    /// Off until turned on.
    var isEnabled: Bool {
        get { defaults?.bool(forKey: Key.enabled) ?? false }
        nonmutating set { defaults?.set(newValue, forKey: Key.enabled) }
    }

    /// Each day's counts, by its local date (`2026-12-23`).
    var days: [String: TypingStatsDay] {
        get {
            guard let data = defaults?.data(forKey: Key.days) else { return [:] }
            return (try? JSONDecoder().decode([String: TypingStatsDay].self, from: data)) ?? [:]
        }
        nonmutating set {
            if newValue.isEmpty {
                defaults?.removeObject(forKey: Key.days)
            } else if let data = try? JSONEncoder().encode(newValue) {
                defaults?.set(data, forKey: Key.days)
            }
        }
    }

    var summary: TypingStatsSummary { TypingStatsSummary(days: days) }

    func reset() { days = [:] }
}

/// One day's counts. `seconds` is the time spent typing: gaps between keys up to
/// `TypingStats.pauseLimit`, so a pause doesn't slow the day's speed.
nonisolated struct TypingStatsDay: Codable, Equatable, Sendable {
    var words = 0
    var keys = 0
    var seconds: Double = 0

    /// Words per minute, once there's half a minute of typing to go on.
    var wordsPerMinute: Int? {
        seconds >= 30 ? Int((Double(words) / (seconds / 60)).rounded()) : nil
    }
}

/// What the stats page shows.
nonisolated struct TypingStatsSummary: Equatable {
    let today: TypingStatsDay
    /// Days in a row with a word typed, up to today; a day with none yet today keeps
    /// yesterday's streak.
    let streak: Int
    /// The fastest day's words per minute.
    let bestWordsPerMinute: Int?
    /// The last seven days' words, oldest first, ending today.
    let week: [Int]

    init(days: [String: TypingStatsDay], now: Date = Date(), calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> TypingStatsDay? {
            calendar.date(byAdding: .day, value: -offset, to: today).flatMap { days[TypingStats.key(for: $0, calendar: calendar)] }
        }
        self.today = day(0) ?? TypingStatsDay()
        var streak = 0
        var offset = self.today.words > 0 ? 0 : 1
        while let counts = day(offset), counts.words > 0 {
            streak += 1
            offset += 1
        }
        self.streak = streak
        bestWordsPerMinute = days.values.compactMap(\.wordsPerMinute).max()
        week = (0..<7).reversed().map { day($0)?.words ?? 0 }
    }
}

/// Counts the keys' typing into today's `TypingStatsDay`, saved every few words and as the
/// keyboard goes. One per process, nil while the lab is off.
@MainActor
final class TypingStats {
    /// A longer gap between keys is a pause, not typing.
    static let pauseLimit: TimeInterval = 3
    /// Days kept.
    static let keptDays = 90

    private let settings: TypingStatsSettings
    private let now: () -> Date
    private let calendar: Calendar
    private var pending = TypingStatsDay()
    private var pendingDay: String?
    private var lastKeyAt: Date?

    init(settings: TypingStatsSettings = TypingStatsSettings(), now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.settings = settings
        self.now = now
        self.calendar = calendar
    }

    private static var shared: TypingStats?

    static func sharedIfEnabled(settings: TypingStatsSettings = TypingStatsSettings()) -> TypingStats? {
        guard settings.isEnabled else {
            shared?.flush()
            shared = nil
            return nil
        }
        if let shared { return shared }
        let stats = TypingStats(settings: settings)
        shared = stats
        return stats
    }

    nonisolated static func key(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// A key that typed: a letter that `startsWord` begins a word.
    func typedKey(startsWord: Bool) {
        let time = now()
        rollOver(at: time)
        pending.keys += 1
        if let last = lastKeyAt {
            let gap = time.timeIntervalSince(last)
            if gap > 0, gap <= Self.pauseLimit { pending.seconds += gap }
        }
        lastKeyAt = time
        if startsWord { addWord() }
        if pending.keys >= 40 { flush() }
    }

    /// A whole word at once: a swipe, or a predicted next word picked from the bar.
    func typedWord() {
        let time = now()
        rollOver(at: time)
        if let last = lastKeyAt {
            let gap = time.timeIntervalSince(last)
            if gap > 0, gap <= Self.pauseLimit { pending.seconds += gap }
        }
        lastKeyAt = time
        addWord()
    }

    private func addWord() {
        pending.words += 1
        if pending.words >= 5 { flush() }
    }

    /// Saves what's counted to the App Group.
    func flush() {
        guard let day = pendingDay, pending != TypingStatsDay() else { return }
        var days = settings.days
        var counts = days[day] ?? TypingStatsDay()
        counts.words += pending.words
        counts.keys += pending.keys
        counts.seconds += pending.seconds
        days[day] = counts
        if days.count > Self.keptDays {
            for old in days.keys.sorted().prefix(days.count - Self.keptDays) { days[old] = nil }
        }
        settings.days = days
        pending = TypingStatsDay()
    }

    /// Past midnight the counts so far go to the day they were typed on.
    private func rollOver(at time: Date) {
        let day = Self.key(for: time, calendar: calendar)
        if pendingDay != day {
            flush()
            pendingDay = day
            lastKeyAt = nil
        }
    }
}
