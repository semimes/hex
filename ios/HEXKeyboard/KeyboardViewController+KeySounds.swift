import UIKit

/// Labs › Key sounds in the full keyboard and the dictation bar.
extension KeyboardViewController {
    /// Reads the sound and its volume with the other settings. Without Full Access iOS lets a
    /// keyboard play nothing of its own, so the keys keep asking for its click.
    func syncKeySounds() {
        let settings = KeySoundSettings()
        keySounds.use(hasFullAccess && settings.isEnabled ? settings.sound : nil, volume: settings.volume)
    }

    /// The keyboard is leaving the screen: lets go of its sounds and haptics.
    func tearDownKeyFeedback() {
        fullKeyboard?.tearDownKeyHaptics()
        barCoreHaptics?.tearDown()
        barCoreHaptics = nil
        keySounds.use(nil, volume: 0)
    }

    /// Plays the chosen sound for a key; false leaves it to iOS's click. While Hex records, a
    /// chosen sound stays quiet: the microphone would hear it.
    func playKeySound(_ kind: KeyKind?) -> Bool {
        guard keySounds.isInUse else { return false }
        if viewModel.stagePhase != .starting, viewModel.stagePhase != .recording {
            keySounds.play(KeySoundRole(kind)) { UIDevice.current.playInputClick() }
        }
        return true
    }
}
