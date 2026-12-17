import CoreHaptics
import Foundation

/// Key-tap haptic driver backed directly by Core Haptics (`CHHapticEngine`), behind
/// Settings › Labs › Steadier key haptics (`experiments.coreHapticsKeyTicks`, on by default).
///
/// Builds one transient `CHHapticPatternPlayer` per feel it plays (Settings › Keyboard ›
/// Haptics' feel pad, `KeyHapticFeel`), keeping the last few, sets
/// `playsHapticsOnly = true` (no audio graph overhead or key-click interference) and
/// `isAutoShutdownEnabled = true` (powers down when idle), and handles `stoppedHandler`,
/// `resetHandler`, and lazy restart on the next key tap.
@MainActor
final class CoreHapticsKeyTickDriver {
    struct Profile: Equatable, Hashable, Sendable {
        let intensity: Float
        let sharpness: Float
    }

    /// The transient for a feel.
    static func profile(for feel: KeyHapticFeel) -> Profile {
        Profile(intensity: Float(feel.intensity), sharpness: Float(feel.sharpness))
    }

    /// Light, Medium and Strong, as the picker before the feel pad played them.
    static func profile(for strength: KeyHapticStrength) -> Profile {
        profile(for: KeyHapticFeel(strength))
    }

    /// How many feels keep a player: dragging the pad plays many, typing one.
    private static let playerLimit = 4

    /// Minimum pause after a failed rebuild before trying again, so an unavailable haptic
    /// server (for example during an audio interruption) never stalls typing.
    private static let failureCooldown: TimeInterval = 0.5

    private let supportsHaptics: Bool
    private let makeEngine: () throws -> CHHapticEngine
    private let uptime: () -> TimeInterval
    private var engine: CHHapticEngine?
    private var players: [Profile: CHHapticPatternPlayer] = [:]
    private var playerOrder: [Profile] = []
    private var needsStart = true
    private var needsRebuild = false
    private var lastFailureAt: TimeInterval = -.infinity

    init(
        supportsHaptics: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics,
        makeEngine: @escaping () throws -> CHHapticEngine = { try CHHapticEngine() },
        uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) {
        self.supportsHaptics = supportsHaptics
        self.makeEngine = makeEngine
        self.uptime = uptime
    }

    var hasActiveEngine: Bool {
        engine != nil
    }

    /// Warms up the engine asynchronously when the keyboard appears, without blocking the
    /// first frame.
    func prepare() {
        guard uptime() - lastFailureAt >= Self.failureCooldown,
              ensureReady(), needsStart, let engine else { return }
        needsStart = false
        engine.start { [weak self] error in
            guard error != nil else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.needsStart = true
                }
            }
        }
    }

    /// Plays the transient tap for `strength`'s feel.
    func tick(strength: KeyHapticStrength) {
        tick(feel: KeyHapticFeel(strength))
    }

    /// Plays the transient tap for `feel`, lazily starting or rebuilding the engine once if iOS
    /// stopped or reset it. An unavailable engine leaves the tap to the fallback.
    func tick(feel: KeyHapticFeel, fallback: () -> Void = {}) {
        guard supportsHaptics, uptime() - lastFailureAt >= Self.failureCooldown else {
            fallback()
            return
        }
        let profile = Self.profile(for: feel)
        if playIfReady(profile) { return }

        tearDown()
        if !playIfReady(profile) {
            lastFailureAt = uptime()
            tearDown()
            fallback()
        }
    }

    /// Stops the engine and releases prebuilt players so idle/hidden memory and Taptic power
    /// stay zero.
    func tearDown() {
        players.removeAll()
        playerOrder.removeAll()
        engine?.stop(completionHandler: nil)
        engine = nil
        needsStart = true
        needsRebuild = false
    }

    private func playIfReady(_ profile: Profile) -> Bool {
        guard ensureReady(), let engine else { return false }
        if needsStart {
            do {
                try engine.start()
                needsStart = false
            } catch {
                needsStart = true
                return false
            }
        }
        guard let player = player(for: profile, engine: engine) else { return false }
        do {
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            needsStart = true
            return false
        }
    }

    private func ensureReady() -> Bool {
        guard supportsHaptics else { return false }
        if engine == nil {
            do {
                let created = try makeEngine()
                created.playsHapticsOnly = true
                created.isAutoShutdownEnabled = true
                created.stoppedHandler = { [weak self] _ in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self?.needsStart = true
                        }
                    }
                }
                created.resetHandler = { [weak self] in
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            self?.handleReset()
                        }
                    }
                }
                engine = created
                needsStart = true
                needsRebuild = true
            } catch {
                return false
            }
        }
        if needsRebuild {
            players.removeAll()
            playerOrder.removeAll()
            needsRebuild = false
        }
        return engine != nil
    }

    /// The player for `profile`, built the first time it plays; the oldest goes past
    /// `playerLimit`.
    private func player(for profile: Profile, engine: CHHapticEngine) -> CHHapticPatternPlayer? {
        if let player = players[profile] { return player }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: profile.intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: profile.sharpness),
            ],
            relativeTime: 0
        )
        guard let pattern = try? CHHapticPattern(events: [event], parameters: []),
              let player = try? engine.makePlayer(with: pattern) else {
            needsRebuild = true
            return nil
        }
        players[profile] = player
        playerOrder.append(profile)
        if playerOrder.count > Self.playerLimit { players[playerOrder.removeFirst()] = nil }
        return player
    }

    private func handleReset() {
        players.removeAll()
        playerOrder.removeAll()
        needsRebuild = true
        needsStart = true
    }
}
