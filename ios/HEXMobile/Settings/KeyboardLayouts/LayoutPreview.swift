import SwiftUI
import UIKit

/// The layout editor's live preview: Hex's own keyboard on the layout being edited, typing
/// into a line above it, so a change shows at once and a word can be tried, autocorrect and
/// long presses included.
struct LayoutPreview: View {
    let layout: CustomKeyboardLayout
    /// The page being edited, which the keys show.
    var page: KeyboardLayer = .letters
    @State private var typed = ""
    @State private var height: CGFloat = 260
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(typed.isEmpty ? String(localized: "Type here to try it") : typed)
                    .font(.body)
                    .foregroundStyle(typed.isEmpty ? HexTheme.textFaint : HexTheme.textBase)
                    .lineLimit(2)
                    .truncationMode(.head)
                Spacer(minLength: 8)
                if !typed.isEmpty {
                    Button {
                        typed = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(HexTheme.textMuted)
                    }
                    .accessibilityLabel(Text("Clear"))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            LayoutPreviewKeyboard(layout: layout, page: page, dark: colorScheme == .dark, typed: $typed, height: $height)
                .frame(height: height)
        }
        .background(HexTheme.bgBase, in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Preview"))
    }
}

private struct LayoutPreviewKeyboard: UIViewRepresentable {
    let layout: CustomKeyboardLayout
    let page: KeyboardLayer
    let dark: Bool
    @Binding var typed: String
    @Binding var height: CGFloat

    @MainActor
    final class Coordinator {
        let target = PreviewTextTarget()
        let model = KeyboardViewModel()
        /// The editor's page last shown, so a page the preview's own keys open stays.
        var shownPage: KeyboardLayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> FullKeyboardView {
        let coordinator = context.coordinator
        let view = FullKeyboardView(model: coordinator.model, target: coordinator.target)
        coordinator.target.onChange = { text in
            if typed != text { typed = text }
        }
        view.orientationOverride = .portrait
        view.drawsBackdrop = true
        view.offersProfiles = false
        view.appearanceOverride = dark
        apply(to: view, coordinator: coordinator)
        view.prepareForField()
        view.warmUpTextCheckerAsync()
        return view
    }

    func updateUIView(_ view: FullKeyboardView, context: Context) {
        if typed.isEmpty, !context.coordinator.target.text.isEmpty { context.coordinator.target.clear() }
        if view.appearanceOverride != dark { view.appearanceOverride = dark }
        apply(to: view, coordinator: context.coordinator)
    }

    private func apply(to view: FullKeyboardView, coordinator: Coordinator) {
        if view.languageOverride != layout.language { view.languageOverride = layout.language }
        if view.customLayoutOverride != layout { view.customLayoutOverride = layout }
        if coordinator.shownPage != page {
            coordinator.shownPage = page
            view.showPage(page)
        }
        let preferred = view.preferredHeight
        if abs(preferred - height) > 0.5 {
            DispatchQueue.main.async { height = preferred }
        }
    }
}

/// The preview's line: what the keys type, kept as plain text with the cursor at its end.
@MainActor
private final class PreviewTextTarget: KeyboardTextTarget {
    private(set) var text = ""
    var onChange: ((String) -> Void)?

    var documentContextBeforeInput: String? { text }
    var documentContextAfterInput: String? { "" }
    var hasText: Bool { !text.isEmpty }
    var autocapitalizationType: UITextAutocapitalizationType? { .sentences }
    var keyboardType: UIKeyboardType? { .default }
    var returnKeyType: UIReturnKeyType? { .default }
    var keyboardAppearance: UIKeyboardAppearance? { nil }
    var smartQuotesType: UITextSmartQuotesType? { .default }
    var smartDashesType: UITextSmartDashesType? { .default }

    func insertText(_ inserted: String) {
        text += inserted
        onChange?(text)
    }

    func deleteBackward() {
        guard !text.isEmpty else { return }
        text.removeLast()
        onChange?(text)
    }

    func clear() {
        text = ""
    }
}
