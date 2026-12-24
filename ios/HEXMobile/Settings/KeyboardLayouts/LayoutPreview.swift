import SwiftUI

/// The layout editor's live preview: Hex's own keyboard on the layout being edited, typing
/// into a line above it, so a change shows at once and a word can be tried, autocorrect and
/// long presses included.
struct LayoutPreview: View {
    let layout: CustomKeyboardLayout
    /// The page being edited, which the keys show.
    var page: KeyboardLayer = .letters

    var body: some View {
        KeyboardPreview(customLayout: layout, page: page)
    }
}
