import AudioToolbox
import Foundation

/// Plays Key sounds as system sounds, the way iOS plays its own click: they follow the silent
/// switch, play over music, and never touch the app's audio session, which in the keyboard is
/// dictation's. A keyboard may play them only with Full Access (Apple's custom keyboard guide).
///
/// Everything happens on the player's own queue, so a key press only hands over which sound it
/// wants and typing never waits for a file or the audio server.
nonisolated final class KeySoundPlayer: @unchecked Sendable {
    /// iOS's calls, which tests replace.
    struct System: Sendable {
        var create: @Sendable (URL) -> SystemSoundID? = { url in
            var id: SystemSoundID = 0
            return AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError ? id : nil
        }
        var play: @Sendable (SystemSoundID) -> Void = { AudioServicesPlaySystemSound($0) }
        var dispose: @Sendable (SystemSoundID) -> Void = { AudioServicesDisposeSystemSoundID($0) }
    }

    private struct Choice: Equatable {
        let sound: KeySound
        let volume: Double
    }

    private let queue = DispatchQueue(label: "anomaly.hex.key-sounds", qos: .userInteractive)
    private let system: System
    private let bundle: Bundle
    private let clips: URL?
    private let scratch: URL
    /// What was last asked for.
    @MainActor private var choice: Choice?
    /// The sounds loaded for it. `queue` only.
    private var loaded: [KeySoundRole: SystemSoundID] = [:]

    init(
        system: System = System(),
        bundle: Bundle = .main,
        clips: URL? = KeySoundClipStore.defaultDirectory,
        scratch: URL = FileManager.default.temporaryDirectory.appendingPathComponent("KeySounds", isDirectory: true)
    ) {
        self.system = system
        self.bundle = bundle
        self.clips = clips
        self.scratch = scratch
    }

    deinit {
        loaded.values.forEach(system.dispose)
    }

    /// Loads `sound` at `volume`, unless it already is; nil unloads and leaves keys to iOS's click.
    @MainActor
    func use(_ sound: KeySound?, volume: Double) {
        let wanted = sound.map { Choice(sound: $0, volume: volume) }
        guard wanted != choice else { return }
        choice = wanted
        queue.async { [self] in
            loaded.values.forEach(system.dispose)
            loaded = [:]
            guard let wanted else { return }
            for role in KeySoundRole.allCases {
                loaded[role] = load(wanted, role: role)
            }
        }
    }

    @MainActor
    var isInUse: Bool { choice != nil }

    /// Plays the chosen sound for `role`; `otherwise` runs if there is none or it couldn't load.
    @MainActor
    func play(_ role: KeySoundRole, otherwise: @escaping @MainActor @Sendable () -> Void) {
        guard isInUse else { return otherwise() }
        queue.async { [self] in
            if let id = loaded[role] {
                system.play(id)
            } else {
                DispatchQueue.main.async { otherwise() }
            }
        }
    }

    /// The sound's file at the chosen volume, in the temporary folder. The volume is in the name,
    /// so two levels never share a file.
    private func load(_ choice: Choice, role: KeySoundRole) -> SystemSoundID? {
        guard let source = choice.sound.file(for: role, bundle: bundle, clips: clips),
              let wav = try? Data(contentsOf: source),
              let scaled = KeySoundWAV.scaled(wav, volume: choice.volume)
        else { return nil }
        let percent = Int((choice.volume * 100).rounded())
        let file = scratch.appendingPathComponent("\(source.deletingPathExtension().lastPathComponent)-\(percent).wav")
        do {
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
            try scaled.write(to: file, options: .atomic)
        } catch {
            return nil
        }
        return system.create(file)
    }
}
