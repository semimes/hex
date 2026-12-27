import AudioToolbox
import XCTest
@testable import HEX

/// Settings › Labs › Key sounds: what is stored, how a clip is cut, and what a key press plays.
@MainActor
final class KeySoundsTests: XCTestCase {
    private var folder: URL!
    private var defaults: UserDefaults!
    private var suite = ""

    override func setUp() async throws {
        suite = "hex.tests.key-sounds.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }

    /// Stands in for iOS's sound server.
    private final class Server: @unchecked Sendable {
        private let lock = NSLock()
        private var files: [SystemSoundID: URL] = [:]
        private var next: SystemSoundID = 1
        private var heard: [URL] = []

        var played: [URL] { lock.withLock { heard } }
        var loaded: Int { lock.withLock { files.count } }

        var system: KeySoundPlayer.System {
            KeySoundPlayer.System(
                create: { [self] url in
                    lock.withLock {
                        defer { next += 1 }
                        files[next] = url
                        return next
                    }
                },
                play: { [self] id in lock.withLock { if let file = files[id] { heard.append(file) } } },
                dispose: { [self] id in lock.withLock { files[id] = nil } }
            )
        }
    }

    private func samples(_ wav: Data) -> [Int16] {
        let bytes = [UInt8](wav.dropFirst(44))
        return stride(from: 0, to: bytes.count, by: 2).map { Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8) }
    }

    private func wait(until done: () -> Bool) async throws {
        for _ in 0..<200 where !done() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(done())
    }

    func testOffUntilTurnedOnAndKeepsWhatYouChoose() {
        let settings = KeySoundSettings(defaults: defaults)
        XCTAssertFalse(settings.isEnabled)
        XCTAssertFalse(KeySoundSettings(defaults: nil).isEnabled, "nothing to read without the App Group")
        XCTAssertEqual(settings.volume, 0.5)
        let clip = KeySound.clip(UUID())
        settings.sound = clip
        settings.volume = 0.8
        XCTAssertEqual(KeySoundSettings(defaults: defaults).sound, clip)
        XCTAssertEqual(KeySoundSettings(defaults: defaults).volume, 0.8)
        defaults.set("a pack from a newer Hex", forKey: KeySoundSettings.soundKey)
        XCTAssertEqual(settings.sound, .pack(.thock))
    }

    /// The silence at the start of a recording would be a delay on every key.
    func testAClipStartsAtItsSoundAndIsCutToAKeyPress() throws {
        let rate = 1000.0
        let hiss = [Float](repeating: 0.002, count: 700)
        let sound = [Float](repeating: -0.2, count: 900)
        let clip = try XCTUnwrap(KeySoundClip.trimmed(hiss + sound, sampleRate: rate))
        XCTAssertEqual(clip.count, 500, "half a second, from the sound")
        XCTAssertEqual(clip[0], -0.7, accuracy: 0.001, "a quiet recording is brought up")
        XCTAssertEqual(clip[400], -0.7, accuracy: 0.001)
        XCTAssertEqual(clip[499], 0, "it ends in silence, not a click")

        XCTAssertEqual(KeySoundClip.trimmed([0, 0, 0.5, 0.1, 0.1], sampleRate: rate)?.count, 3, "a short clip stays short")
        XCTAssertNil(KeySoundClip.trimmed([Float](repeating: 0.0005, count: 900), sampleRate: rate), "silence")
        XCTAssertNil(KeySoundClip.trimmed([], sampleRate: rate))
    }

    func testVolumeIsWrittenIntoTheSound() throws {
        let wav = KeySoundWAV.encoded([0, 1, -1, 0.5, 2], sampleRate: 48000)
        XCTAssertEqual(samples(wav), [0, 32767, -32767, 16384, 32767])
        XCTAssertEqual(samples(try XCTUnwrap(KeySoundWAV.scaled(wav, volume: 0.5))), [0, 8192, -8192, 4096, 8192])
        XCTAssertEqual(KeySoundWAV.scaled(wav, volume: 1), wav)
        XCTAssertNil(KeySoundWAV.scaled(Data("ID3".utf8), volume: 1))
        XCTAssertNil(KeySoundWAV.scaled(Data(repeating: 7, count: 400), volume: 1))
    }

    func testEveryPackHasItsThreeSoundsReadyToPlay() throws {
        for pack in KeySoundPack.allCases {
            var sounds: Set<Data> = []
            for role in KeySoundRole.allCases {
                let file = try XCTUnwrap(KeySound.pack(pack).file(for: role, bundle: .main, clips: nil), "\(pack) \(role)")
                let wav = try Data(contentsOf: file)
                XCTAssertNotNil(KeySoundWAV.scaled(wav, volume: 0.5), "\(pack) \(role)")
                XCTAssertTrue(samples(wav).prefix(44).contains { abs(Int($0)) > 3000 }, "\(pack) \(role) starts within 1 ms")
                sounds.insert(wav)
            }
            XCTAssertEqual(sounds.count, 3, "\(pack)")
        }
    }

    func testPlaysTheKeysOwnSoundAtTheVolumeAndTheClickWithoutOne() async throws {
        let server = Server()
        let store = KeySoundClipStore(defaults: defaults, directory: folder.appendingPathComponent("clips"))
        let player = KeySoundPlayer(
            system: server.system, clips: folder.appendingPathComponent("clips"), scratch: folder.appendingPathComponent("scratch")
        )
        var clicks = 0
        player.play(.letter) { clicks += 1 }
        XCTAssertEqual(clicks, 1, "nothing chosen")

        player.use(.pack(.clicky), volume: 0.5)
        player.play(KeySoundRole(.character("a"))) { clicks += 1 }
        player.play(KeySoundRole(.delete)) { clicks += 1 }
        player.play(KeySoundRole(.space)) { clicks += 1 }
        try await wait { server.played.count == 3 }
        XCTAssertEqual(server.played.map(\.lastPathComponent), [
            "key-clicky-letter-50.wav", "key-clicky-delete-50.wav", "key-clicky-modifier-50.wav",
        ])
        let half = try Data(contentsOf: server.played[0])
        let full = try Data(contentsOf: XCTUnwrap(KeySound.pack(.clicky).file(for: .letter, bundle: .main, clips: nil)))
        XCTAssertEqual(half, KeySoundWAV.scaled(full, volume: 0.5))

        let clip = try store.add(KeySoundWAV.encoded([0.5, 0.2], sampleRate: 44100), name: "Desk")
        XCTAssertEqual(store.clips, [clip])
        player.use(.clip(clip.id), volume: 1)
        player.play(.delete) { clicks += 1 }
        try await wait { server.played.count == 4 }
        XCTAssertEqual(server.loaded, 3, "the pack's sounds were let go")
        XCTAssertEqual(clicks, 1)

        store.remove(clip)
        XCTAssertEqual(store.clips, [])
        player.use(nil, volume: 0)
        player.use(.clip(clip.id), volume: 1)
        player.play(.letter) { clicks += 1 }
        try await wait { clicks == 2 }
        XCTAssertEqual(server.played.count, 4, "a clip that's gone leaves the key its click")
    }
}

// MARK: - In the keyboard and the app

import AVFAudio

@MainActor
final class KeySoundsKeyboardTests: XCTestCase {
    func testAKeySoundReplacesTheClickAndKnowsItsKey() {
        let view = FullKeyboardView(model: KeyboardViewModel(), target: FixtureTextTarget())
        view.frame = CGRect(x: 0, y: 0, width: 393, height: 262)
        view.layoutIfNeeded()
        var clicks = 0
        var kinds: [KeyKind?] = []
        view.playInputClick = { clicks += 1 }
        view.playKeySound = { kinds.append($0); return true }
        for kind in [KeyKind.character("a"), .delete, .space] {
            let key = view.engine.layout.key(kind)!
            let sample = TypingLogTouchSample(point: CGPoint(x: key.frame.midX, y: key.frame.midY), timestamp: 0)
            view.plane.began(id: 1, sample: sample)
            view.plane.ended(id: 1, sample: sample)
        }
        XCTAssertEqual(kinds, [.character("a"), .delete, .space])
        XCTAssertEqual(clicks, 0)
    }

    /// A stereo 48 kHz m4a, whose encoder adds silence at the start.
    func testImportsACompressedStereoFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        let frames: AVAudioFrameCount = 48000
        do {
            let file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2,
            ])
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames))
            buffer.frameLength = frames
            for channel in 0..<2 {
                for frame in 0..<Int(frames) {
                    buffer.floatChannelData![channel][frame] = frame < 24000 ? 0 : 0.2 * sin(Float(frame) * 0.1)
                }
            }
            try file.write(from: buffer)
        }
        let wav = try KeySoundImport.wav(from: url)
        XCTAssertEqual(Double(wav.count - 44) / 2 / 48000, 0.5, accuracy: 0.05, "the silent half second is gone")
        XCTAssertNotNil(KeySoundWAV.scaled(wav, volume: 0.5))

        try Data("not a sound".utf8).write(to: url)
        XCTAssertThrowsError(try KeySoundImport.wav(from: url))
    }
}
