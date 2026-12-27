import Foundation

/// A sound you imported, by the name of the file it came from.
nonisolated struct KeySoundClip: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    let name: String

    static let nameLimit = 40
    /// How much of a file is kept, from where its sound starts.
    static let seconds = 0.5
    /// How far into a file its sound may start.
    static let searchSeconds = 10.0
    /// Where a clip's loudest sample ends up, so the volume means the same for a quiet recording.
    static let peak: Float = 0.7

    static func fileName(_ id: UUID) -> String { "\(id.uuidString).wav" }

    /// A key press's worth of `samples`: the silence before the sound goes, since it would play as
    /// a delay on every key, then at most `seconds`, faded out and brought to `peak`. nil when
    /// there is no sound to keep.
    static func trimmed(_ samples: [Float], sampleRate: Double) -> [Float]? {
        guard let loudest = samples.lazy.map(abs).max(), loudest > 0.001 else { return nil }
        // A twentieth of the loudest sample (-26 dB) is the sound itself, not the room before it.
        guard let start = samples.firstIndex(where: { abs($0) >= loudest / 20 }) else { return nil }
        var clip = Array(samples[start...].prefix(Int(seconds * sampleRate)))
        guard let kept = clip.lazy.map(abs).max(), kept > 0 else { return nil }
        let fade = min(clip.count, Int(0.03 * sampleRate))
        for index in clip.indices {
            let left = clip.count - 1 - index
            clip[index] *= peak / kept * (left < fade ? Float(left) / Float(fade) : 1)
        }
        return clip
    }
}

/// Mono 16-bit WAVs with a plain 44-byte header, the only kind Hex's key sounds are kept in.
nonisolated enum KeySoundWAV {
    private static let headerSize = 44

    static func encoded(_ samples: [Float], sampleRate: Int) -> Data {
        var data = Data(capacity: headerSize + samples.count * 2)
        func append(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8)
        append(UInt32(headerSize - 8 + samples.count * 2))
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(UInt32(samples.count * 2))
        for sample in samples {
            append(UInt16(bitPattern: Int16((min(max(sample, -1), 1) * 32767).rounded())))
        }
        return data
    }

    /// `wav` at `volume` (0 to 1): iOS plays a system sound at one level, so its volume has to be
    /// in the file. Squared, so the slider's steps sound even. nil for any other kind of file.
    static func scaled(_ wav: Data, volume: Double) -> Data? {
        let bytes = [UInt8](wav)
        guard bytes.count > headerSize, bytes.count.isMultiple(of: 2),
              bytes[0..<4].elementsEqual("RIFF".utf8), bytes[8..<16].elementsEqual("WAVEfmt ".utf8),
              bytes[36..<40].elementsEqual("data".utf8)
        else { return nil }
        var scaled = bytes
        let gain = volume * volume
        for index in stride(from: headerSize, to: bytes.count, by: 2) {
            let sample = Int16(bitPattern: UInt16(bytes[index]) | UInt16(bytes[index + 1]) << 8)
            let quieter = UInt16(bitPattern: Int16((Double(sample) * gain).rounded()))
            scaled[index] = UInt8(truncatingIfNeeded: quieter)
            scaled[index + 1] = UInt8(truncatingIfNeeded: quieter >> 8)
        }
        return Data(scaled)
    }
}

/// Your clips: their names in the App Group's settings, and a WAV each in its `KeySounds` folder
/// for the keyboard to read.
@MainActor
struct KeySoundClipStore {
    nonisolated static let key = "settings.keyboardKeySoundClips"
    nonisolated static let limit = 20

    nonisolated static var defaultDirectory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardBridge.appGroup)?
            .appendingPathComponent("Library/Application Support/KeySounds", isDirectory: true)
    }

    private let defaults: UserDefaults?
    private let directory: URL?

    init(defaults: UserDefaults? = KeyboardBridge.sharedDefaults, directory: URL? = Self.defaultDirectory) {
        self.defaults = defaults
        self.directory = directory
    }

    var clips: [KeySoundClip] {
        defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([KeySoundClip].self, from: $0) } ?? []
    }

    /// Saves a clip (`KeySoundWAV`) under `name`.
    func add(_ wav: Data, name: String) throws -> KeySoundClip {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        let clip = KeySoundClip(id: UUID(), name: String(name.prefix(KeySoundClip.nameLimit)))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try wav.write(to: directory.appendingPathComponent(KeySoundClip.fileName(clip.id)), options: .atomic)
        save(clips + [clip])
        return clip
    }

    func remove(_ clip: KeySoundClip) {
        save(clips.filter { $0.id != clip.id })
        if let directory {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(KeySoundClip.fileName(clip.id)))
        }
    }

    private func save(_ clips: [KeySoundClip]) {
        defaults?.set(try? JSONEncoder().encode(clips), forKey: Self.key)
    }
}
