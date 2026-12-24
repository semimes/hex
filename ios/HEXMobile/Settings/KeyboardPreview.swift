import SwiftUI
import UIKit

/// Hex's own keyboard in Settings: the keyboard extension's views (`FullKeyboardView` in its
/// Sidekick and one-handed hosts), laid out for this screen at the keyboard's real width and
/// scaled to the column, so it looks as the keyboard does and can't drift from it. It follows
/// Settings (theme, key size, layout, Gboard row, Hex key side) unless a page pins one, and,
/// when `interactive`, its keys type into a line above them.
struct KeyboardPreview: View {
    /// Key size's sliders before they're saved, and a theme page's theme.
    var keySize: KeyboardKeySize?
    var style: KeyboardKeyStyle?
    /// Landscape for Key size's Landscape height; nil the way the screen is now.
    var orientation: KeyboardOrientation?
    /// The themes pages' Light and Dark; nil follows the app.
    var isDark: Bool?
    /// The layout editor's layout and page.
    var customLayout: CustomKeyboardLayout?
    var page: KeyboardLayer?
    var interactive = true
    /// Shift key targets and Adaptive touch, drawn over the keys (`TouchTargetsOverlay`).
    var showsTouchTargets = false
    /// Bumped by a page whose settings the keys read, so they read them again.
    var revision = 0

    @State private var typed = ""
    @State private var appearances = 0
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            if interactive {
                HStack {
                    Text(typed.isEmpty ? String(localized: "Type here to try it") : typed)
                        .font(.body)
                        .foregroundStyle(typed.isEmpty ? HexTheme.textFaint : HexTheme.textBase)
                        .lineLimit(1)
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
                .frame(minHeight: 40)
            }
            PreviewKeyboard(
                keySize: keySize,
                style: style,
                orientation: orientation,
                isDark: isDark ?? (colorScheme == .dark),
                customLayout: customLayout,
                page: page,
                showsTouchTargets: showsTouchTargets,
                interactive: interactive,
                revision: revision &+ appearances,
                typed: $typed
            )
            .allowsHitTesting(interactive)
        }
        .background(HexTheme.bgBase)
        // The keyboard rounds its own corners, no further than its side margin allows, so no
        // key is cut (`KeyboardPreviewStage.layoutSubviews`).
        .clipShape(UnevenRoundedRectangle(
            topLeadingRadius: interactive ? HexTheme.cardRadius : 0, bottomLeadingRadius: 0,
            bottomTrailingRadius: 0, topTrailingRadius: interactive ? HexTheme.cardRadius : 0,
            style: .continuous
        ))
        .accessibilityElement(children: interactive ? .contain : .ignore)
        .accessibilityLabel(Text("Keyboard preview"))
        .onAppear { appearances &+= 1 }
    }
}

private struct PreviewKeyboard: UIViewRepresentable {
    let keySize: KeyboardKeySize?
    let style: KeyboardKeyStyle?
    let orientation: KeyboardOrientation?
    let isDark: Bool
    let customLayout: CustomKeyboardLayout?
    let page: KeyboardLayer?
    let showsTouchTargets: Bool
    /// Off, the keys don't type (Home, the theme tiles), so they skip the text checker and
    /// round all four corners, with no line above them.
    let interactive: Bool
    let revision: Int
    @Binding var typed: String

    @MainActor
    final class Coordinator {
        let target = PreviewTextTarget()
        var revision: Int?
        /// The editor's page last shown, so a page the preview's own keys open stays.
        var shownPage: KeyboardLayer?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> KeyboardPreviewStage {
        let stage = KeyboardPreviewStage(target: context.coordinator.target)
        context.coordinator.target.onChange = { text in
            if typed != text { typed = text }
        }
        apply(to: stage, coordinator: context.coordinator)
        stage.keyboard.prepareForField()
        if interactive { stage.keyboard.warmUpTextCheckerAsync() }
        return stage
    }

    func updateUIView(_ stage: KeyboardPreviewStage, context: Context) {
        if typed.isEmpty, !context.coordinator.target.text.isEmpty {
            context.coordinator.target.clear()
            stage.keyboard.textDidChange()
        }
        apply(to: stage, coordinator: context.coordinator)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView stage: KeyboardPreviewStage, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: stage.height(forWidth: width))
    }

    private func apply(to stage: KeyboardPreviewStage, coordinator: Coordinator) {
        let keyboard = stage.keyboard
        if coordinator.revision != revision {
            coordinator.revision = revision
            keyboard.syncSettings()
        }
        stage.orientation = orientation
        if keyboard.keySizeOverride != keySize { keyboard.keySizeOverride = keySize }
        if keyboard.keyStyleOverride != style { keyboard.keyStyleOverride = style }
        if keyboard.appearanceOverride != isDark { keyboard.appearanceOverride = isDark }
        if let customLayout {
            if keyboard.languageOverride != customLayout.language { keyboard.languageOverride = customLayout.language }
            if keyboard.customLayoutOverride != customLayout { keyboard.customLayoutOverride = customLayout }
        }
        if let page, coordinator.shownPage != page {
            coordinator.shownPage = page
            keyboard.showPage(page)
        }
        stage.showsTouchTargets = showsTouchTargets
        stage.layer.maskedCorners = !interactive
            ? [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
            : [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        stage.setNeedsLayout()
    }
}

/// Holds the keyboard at the width it has on this screen and scales it to the preview's, so
/// every key, label and gap is the keyboard's own, only smaller.
@MainActor
final class KeyboardPreviewStage: UIView {
    let keyboard: FullKeyboardView
    private let host: UIView
    private var overlay: TouchTargetsOverlay?
    var orientation: KeyboardOrientation?

    var showsTouchTargets = false {
        didSet {
            guard showsTouchTargets != oldValue else { return }
            if showsTouchTargets {
                let overlay = TouchTargetsOverlay(engine: keyboard.engine)
                keyboard.plane.addSubview(overlay)
                keyboard.onKeysChange = { [weak overlay] in overlay?.refresh() }
                self.overlay = overlay
            } else {
                overlay?.removeFromSuperview()
                keyboard.onKeysChange = nil
                overlay = nil
            }
            setNeedsLayout()
        }
    }

    init(target: KeyboardTextTarget) {
        let model = KeyboardViewModel()
        // What the space bar names, as the keyboard reads it (`syncLanguageState`).
        let languages = LanguageSettings()
        let translation = DictationTranslationSettings()
        model.dictationLanguage = languages.dictationLanguage
        model.automaticLanguage = languages.keyboardDictationLanguage() ?? languages.automaticDictationLanguage
        model.automatic = AutomaticDictation.current()
        model.languageChoices = languages.keyboardLanguageChoices(
            hinglish: HinglishSettings().isEnabled, greeklish: GreeklishSettings().isEnabled
        )
        model.translationTarget = translation.isEnabled ? translation.targetLanguage : nil
        keyboard = FullKeyboardView(model: model, target: target)
        host = SidekickHost(content: OneHandedKeyboardHost(keyboard: keyboard), keyboard: keyboard)
        super.init(frame: .zero)
        clipsToBounds = true
        keyboard.drawsBackdrop = true
        keyboard.offersProfiles = false
        addSubview(host)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    /// The screen the keyboard is shown on, the way up the preview shows it.
    private var screen: KeyboardPreviewScreen {
        let main = window?.windowScene?.screen ?? UIScreen.main
        // An iPad runs Hex in a phone-sized window when it isn't a universal app, while its
        // keyboard is the iPad's, docked across the whole screen: the screen's pixels give it.
        let isPad = UIDevice.current.model.hasPrefix("iPad")
        let native = CGSize(width: main.nativeBounds.width / main.nativeScale, height: main.nativeBounds.height / main.nativeScale)
        let landscape = switch orientation {
        case .landscape?: true
        case .portrait?: false
        case nil: window?.windowScene?.effectiveGeometry.interfaceOrientation.isLandscape ?? false
        }
        let short = min(native.width, native.height), long = max(native.width, native.height)
        let upright = KeyboardPreviewScreen(size: CGSize(width: short, height: long), isPad: isPad, width: short, landscapeInset: 0)
        guard landscape else { return upright }
        // Turned, the keyboard is as wide as iOS made it when it was last turned here; the whole
        // screen on an iPad or an iPhone with a Home button. A Face ID iPhone's keyboard that was
        // never turned leaves it unknown, so the preview stays upright rather than guess.
        let faceID = (window?.safeAreaInsets.bottom ?? 0) > 0
        let turned = CGSize(width: long, height: short)
        guard let given = KeyboardPreviewScreen.landscape(screen: turned) ?? (isPad || !faceID ? (long, 0) : nil) else {
            return upright
        }
        return KeyboardPreviewScreen(size: turned, isPad: isPad, width: given.width, landscapeInset: given.inset)
    }

    /// How tall the preview is at `width`: the keyboard's own height, to scale.
    func height(forWidth width: CGFloat) -> CGFloat {
        let size = layoutKeyboard()
        guard size.width > 0 else { return 0 }
        return (size.height * width / size.width).rounded(.up)
    }

    /// Lays the keyboard out at its real size and returns it.
    @discardableResult
    private func layoutKeyboard() -> CGSize {
        let screen = screen
        if keyboard.preview != screen { keyboard.preview = screen }
        let orientation = screen.size.width > screen.size.height ? KeyboardOrientation.landscape : .portrait
        if keyboard.orientationOverride != orientation { keyboard.orientationOverride = orientation }
        // Hex's globe key where iOS asks a keyboard for one: an iPad, the foldable, and an iPhone
        // with a Home button.
        let globe = screen.isPad || FullKeyboardView.isFoldable
            || KeyboardPhoneSize.current(screenSize: screen.size) == .homeButton
        if keyboard.model.needsGlobeKey != globe { keyboard.model.needsGlobeKey = globe }
        let width = screen.width
        // Twice: the first pass reads the posture, the second takes the height it gives.
        for _ in 0..<2 {
            let size = CGSize(width: width, height: keyboard.preferredHeight)
            if host.bounds.size != size {
                host.transform = .identity
                host.bounds = CGRect(origin: .zero, size: size)
            }
            host.layoutIfNeeded()
        }
        return host.bounds.size
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = layoutKeyboard()
        guard size.width > 0 else { return }
        let scale = bounds.width / size.width
        host.transform = CGAffineTransform(scaleX: scale, y: scale)
        host.center = CGPoint(x: bounds.midX, y: bounds.midY)
        // A card's corners, but none round enough to reach a corner key: its keycap's own
        // corner sits `side + radius × (1 − 1/√2)` in from both edges.
        let m = keyboard.engine.layout.metrics
        let shave = 1 - 1 / 2.squareRoot()
        let keySafe = (m.side + m.cornerRadius * shave) / shave
        layer.cornerRadius = min(HexTheme.cardRadius, keySafe * scale)
        layer.cornerCurve = .circular
        if let overlay {
            overlay.frame = keyboard.plane.bounds
            overlay.refresh()
        }
        let height = (size.height * scale).rounded(.up)
        if abs(height - bounds.height) > 0.5 { invalidateIntrinsicContentSize() }
    }
}

/// The preview's line: what the keys type, kept as plain text with the cursor at its end. A
/// message field's, so the return key is Send in a theme's return key color, and sends (clears).
@MainActor
final class PreviewTextTarget: KeyboardTextTarget {
    private(set) var text = ""
    var onChange: ((String) -> Void)?

    var documentContextBeforeInput: String? { text }
    var documentContextAfterInput: String? { "" }
    var hasText: Bool { !text.isEmpty }
    var autocapitalizationType: UITextAutocapitalizationType? { .sentences }
    var keyboardType: UIKeyboardType? { .default }
    var returnKeyType: UIReturnKeyType? { .send }
    var keyboardAppearance: UIKeyboardAppearance? { nil }
    var smartQuotesType: UITextSmartQuotesType? { .default }
    var smartDashesType: UITextSmartDashesType? { .default }

    func insertText(_ inserted: String) {
        text = inserted == "\n" ? "" : text + inserted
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
