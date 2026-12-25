import AVFAudio
import SwiftUI

/// Settings › Haptics › Labs › Key sounds, while it's on: the packs, your clips and the volume.
/// Choosing a sound, or letting go of the volume, plays it.
struct KeySoundRows: View {
    @Binding var revision: Int
    @State private var player = KeySoundPlayer()
    @State private var draggedVolume: Double?
    @State private var importing = false
    @State private var problem: String?

    private var settings: KeySoundSettings { _ = revision; return KeySoundSettings() }
    private var clips: [KeySoundClip] { _ = revision; return KeySoundClipStore().clips }

    var body: some View {
        ForEach(KeySoundPack.allCases, id: \.self) { pack in
            row(pack.label, sound: .pack(pack))
            SettingsDivider()
        }
        ForEach(clips) { clip in
            HStack(spacing: 0) {
                row(clip.name, sound: .clip(clip.id))
                Button { remove(clip) } label: {
                    Image(systemName: "trash")
                        .font(.body)
                        .foregroundStyle(HexTheme.textMuted)
                        .frame(width: 50, height: 50)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Remove \(clip.name)"))
            }
            SettingsDivider()
        }
        importButton
        SettingsDivider()
        volumeSlider
    }

    private func row(_ name: String, sound: KeySound) -> some View {
        let chosen = settings.sound == sound
        return Button {
            KeySoundSettings().sound = sound
            revision += 1
            preview()
        } label: {
            HStack(spacing: 12) {
                Text(name)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if chosen {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.medium))
                        .foregroundStyle(HexTheme.textBase)
                }
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    private var importButton: some View {
        Button { importing = true } label: {
            Label(String(localized: "Import a sound"), systemImage: "plus")
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(clips.count >= KeySoundClipStore.limit)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result { add(url) }
        }
        .alert(problem ?? "", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(String(localized: "OK")) { problem = nil }
        }
    }

    private var volumeSlider: some View {
        let volume = draggedVolume ?? settings.volume
        return VStack(alignment: .leading, spacing: 6) {
            SettingsRowLabel(
                title: String(localized: "Volume"),
                detail: String(localized: "Key sounds follow silent mode, and stay quiet while you dictate. An imported sound keeps its first half second.")
            )
            Slider(value: Binding(get: { volume }, set: { draggedVolume = $0 }), in: 0.1...1, step: 0.1) { editing in
                guard !editing, let chosen = draggedVolume else { return }
                KeySoundSettings().volume = chosen
                draggedVolume = nil
                revision += 1
                preview()
            }
            .tint(HexTheme.success)
            .accessibilityLabel(String(localized: "Volume"))
            .accessibilityValue(volume.formatted(.percent.precision(.fractionLength(0))))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func preview() {
        let settings = KeySoundSettings()
        player.use(settings.sound, volume: settings.volume)
        player.play(.letter) {}
    }

    private func add(_ url: URL) {
        Task {
            do {
                let wav = try await Task.detached { try KeySoundImport.wav(from: url) }.value
                let clip = try KeySoundClipStore().add(wav, name: url.deletingPathExtension().lastPathComponent)
                KeySoundSettings().sound = .clip(clip.id)
                revision += 1
                preview()
            } catch KeySoundImport.Failure.silent {
                problem = String(localized: "There's no sound in the first 10 seconds of that file.")
            } catch {
                problem = String(localized: "Hex can't read that sound.")
            }
        }
    }

    private func remove(_ clip: KeySoundClip) {
        if settings.sound == .clip(clip.id) { KeySoundSettings().sound = .pack(.thock) }
        KeySoundClipStore().remove(clip)
        revision += 1
    }
}

private extension KeySoundPack {
    var label: String {
        switch self {
        case .thock: String(localized: "Thock")
        case .clicky: String(localized: "Clicky")
        case .typewriter: String(localized: "Typewriter")
        case .bubble: String(localized: "Bubble")
        }
    }
}

/// Reads any sound file iOS can play into a key sound's WAV.
nonisolated enum KeySoundImport {
    enum Failure: Error {
        case unreadable
        case silent
    }

    /// `url` may be a file provider's (iCloud Drive), so the read is coordinated, which downloads
    /// it first.
    static func wav(from url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Data, any Error> = .failure(Failure.unreadable)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: nil) { file in
            result = Result { try read(file) }
        }
        return try result.get()
    }

    /// The start of the file, mixed to one channel at its own rate, then cut to a key press.
    private static func read(_ url: URL) throws -> Data {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let wanted = Int((KeySoundClip.searchSeconds + KeySoundClip.seconds) * format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32768) else { throw Failure.unreadable }
        var samples: [Float] = []
        while samples.count < wanted, file.framePosition < file.length {
            try file.read(into: buffer)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            for frame in 0..<Int(buffer.frameLength) {
                var sum: Float = 0
                for channel in 0..<Int(format.channelCount) { sum += channels[channel][frame] }
                samples.append(sum / Float(format.channelCount))
            }
        }
        guard let clip = KeySoundClip.trimmed(samples, sampleRate: format.sampleRate) else { throw Failure.silent }
        return KeySoundWAV.encoded(clip, sampleRate: Int(format.sampleRate))
    }
}
