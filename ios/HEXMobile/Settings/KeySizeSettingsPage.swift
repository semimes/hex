import SwiftUI
import UIKit

extension KeyboardKeySize.Preset {
    var label: String {
        switch self {
        case .compact: String(localized: "Compact")
        case .balanced: String(localized: "Balanced")
        case .roomy: String(localized: "Roomy")
        }
    }
}

/// `SettingsSegments` takes the preset the keys are, or none once a slider moved them off every
/// preset.
private extension Optional where Wrapped == KeyboardKeySize.Preset {
    var presetLabel: String { self?.label ?? "" }
}

/// Settings › Keyboard › Key size: the row that opens the Key size page, its detail the preset
/// the keys are, or Custom.
struct KeySizeRow: View {
    @Binding var revision: Int
    @State private var showsPage = SettingsSnapshotFixture.opensKeySize

    private var summary: String {
        _ = revision
        return FullKeyboardSettings().keySize.preset?.label ?? String(localized: "Custom")
    }

    var body: some View {
        Button {
            showsPage = true
        } label: {
            HStack(spacing: 12) {
                SettingsRowLabel(title: String(localized: "Key size"), detail: summary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HexTheme.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $showsPage) {
            KeySizeSettingsPage()
        }
        .onChange(of: showsPage) { _, shown in
            if !shown { revision += 1 }
        }
    }
}

/// Settings › Keyboard › Key size: Compact, Balanced or Roomy, then height, spacing, roundness
/// and landscape height on their own, over a preview of the keyboard drawn from the layout the
/// keyboard itself builds (`KeyboardLayout`), so what it shows is what you'll type on.
struct KeySizeSettingsPage: View {
    @State private var size = FullKeyboardSettings().keySize
    /// The preview turns while Landscape height moves, and back with the other sliders.
    @State private var turned = SettingsSnapshotFixture.scene?.hasSuffix("-turned") == true
    @State private var practiceText = ""
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func save(_ new: KeyboardKeySize) {
        size = new
        FullKeyboardSettings().keySize = new
    }

    /// A slider's step moves the preview; letting go saves it.
    private func update(_ new: KeyboardKeySize, done: Bool) {
        if done { save(new) } else { size = new }
    }

    var body: some View {
        SettingsPageScaffold(title: "Key size") {
            SettingsCard {
                SettingsAdaptiveRow(title: String(localized: "Preset")) {
                    SettingsSegments(
                        items: KeyboardKeySize.Preset.allCases.map(Optional.some),
                        selected: size.preset,
                        label: \.presetLabel,
                        onSelect: { preset in
                            guard let preset else { return }
                            save(preset.size)
                        }
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 50)
            }

            SettingsCard {
                KeySizeSlider(
                    title: String(localized: "Height"),
                    detail: String(localized: "How tall the keys are"),
                    value: size.height, range: KeyboardKeySize.heightRange
                ) { value, done in
                    turned = false
                    let new = KeyboardKeySize(
                        height: value, spacing: size.spacing, roundness: size.roundness, landscapeHeight: size.landscapeHeight
                    )
                    update(new, done: done)
                }
                SettingsDivider()
                KeySizeSlider(
                    title: String(localized: "Spacing"),
                    detail: String(localized: "The gaps between keys and rows"),
                    value: size.spacing, range: KeyboardKeySize.spacingRange
                ) { value, done in
                    let new = KeyboardKeySize(
                        height: size.height, spacing: value, roundness: size.roundness, landscapeHeight: size.landscapeHeight
                    )
                    update(new, done: done)
                }
                SettingsDivider()
                KeySizeSlider(
                    title: String(localized: "Roundness"),
                    detail: String(localized: "From square corners to round keys"),
                    value: size.roundness, range: KeyboardKeySize.roundnessRange
                ) { value, done in
                    let new = KeyboardKeySize(
                        height: size.height, spacing: size.spacing, roundness: value, landscapeHeight: size.landscapeHeight
                    )
                    update(new, done: done)
                }
                SettingsDivider()
                KeySizeSlider(
                    title: String(localized: "Landscape height"),
                    detail: String(localized: "How tall the keys are with the screen turned"),
                    value: size.landscapeHeight, range: KeyboardKeySize.landscapeHeightRange
                ) { value, done in
                    turned = true
                    let new = KeyboardKeySize(
                        height: size.height, spacing: size.spacing, roundness: size.roundness, landscapeHeight: value
                    )
                    update(new, done: done)
                }
            }

            Text("Balanced is the size of Apple’s keys.")
                .font(.footnote)
                .foregroundStyle(HexTheme.textFaint)
                .padding(.horizontal, 16)

            TextField("Test keyboard…", text: $practiceText, axis: .vertical)
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .lineLimit(1...4)
                .padding(.horizontal, 16)
                .padding(.vertical, 13)
                .background(
                    HexTheme.bgBase,
                    in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
                )
        }
        // Pinned over the sliders, so the keys stay in view while the lower ones move.
        .safeAreaInset(edge: .top, spacing: 0) {
            KeyboardSizePreview(size: size, orientation: turned ? .landscape : .portrait)
                .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: size)
                .animation(HexMotion.settleAnimation(reduceMotion: reduceMotion), value: turned)
                .frame(maxWidth: HexLayout.column(for: sizeClass))
                .padding(.horizontal, HexTheme.pageMargin)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(HexTheme.bgDeep)
        }
    }
}

/// One of Key size's sliders, as a percentage of Apple's keys. `onChange` gets every step while
/// it moves (`done` false) and the value it was let go at (`done` true).
private struct KeySizeSlider: View {
    let title: String
    let detail: String
    let value: CGFloat
    let range: ClosedRange<CGFloat>
    let onChange: (CGFloat, _ done: Bool) -> Void

    private var percent: String {
        Double(value).formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                Spacer(minLength: 8)
                Text(percent)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(HexTheme.textMuted)
            }
            Slider(
                value: Binding(get: { Double(value) }, set: { onChange(CGFloat($0), false) }),
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 0.05
            ) { editing in
                if !editing { onChange(value, true) }
            }
            .tint(HexTheme.success)
            .accessibilityLabel(title)
            .accessibilityValue(String(localized: "\(percent) of Apple’s keys"))
            Text(detail)
                .font(.caption)
                .foregroundStyle(HexTheme.textFaint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// The keyboard as Key size makes it: the keys `KeyboardLayout` lays out for this iPhone's or
/// iPad's screen, with Settings › Keyboard's number row, Gboard layout and Hex key side, scaled to the
/// page's column and drawn in the keyboard's dark colors, or in a theme's (Key colors' pages).
/// Its height is the keyboard's, to scale.
struct KeyboardSizePreview: View {
    let size: KeyboardKeySize
    let orientation: KeyboardOrientation
    var palette = FullKeyboardPalette(isDark: true)

    private var layout: KeyboardLayout {
        let settings = FullKeyboardSettings()
        // On an iPad Hex runs as an iPhone app in a phone-sized window, while its keyboard is the
        // iPad's, docked across the whole screen: the screen's pixels give its real size.
        let iPad = KeyboardSettingsPage.runsOnIPad
        let main = UIScreen.main
        let screen = iPad
            ? CGSize(width: main.nativeBounds.width / main.nativeScale, height: main.nativeBounds.height / main.nativeScale)
            : main.bounds.size
        let width = orientation == .landscape ? max(screen.width, screen.height) : min(screen.width, screen.height)
        return KeyboardLayout(
            width: width,
            orientation: orientation,
            showsEmoji: settings.emojiKey,
            hexPlacement: settings.hexKeyPlacement,
            phoneSize: .current(screenSize: screen),
            pad: iPad ? .docked(.current(screenSize: screen)) : nil,
            numberRow: settings.numberRow,
            gboard: settings.gboardLayout,
            compact: settings.compactKeyboardActive,
            numberRowRatio: settings.numberRowRatio,
            keySize: size
        )
    }

    var body: some View {
        let layout = layout
        let keyboard = CGSize(width: layout.width, height: layout.totalHeight)
        Color.clear
            .aspectRatio(keyboard, contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    let scale = proxy.size.width / keyboard.width
                    Canvas { context, _ in
                        context.scaleBy(x: scale, y: scale)
                        draw(layout, in: &context)
                    }
                }
            }
            .background(Color(uiColor: palette.backdrop))
            .clipShape(RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous))
            .accessibilityElement()
            .accessibilityLabel(String(localized: "Keyboard preview"))
            .accessibilityValue(String(localized: "\(Int(layout.totalHeight.rounded())) points tall"))
    }

    private func draw(_ layout: KeyboardLayout, in context: inout GraphicsContext) {
        let palette = palette
        let m = layout.metrics
        // The suggestion strip's three words, so the keys sit under a strip as they will.
        if m.stripHeight > 0 {
            let words = ["I", "the", "you"]
            let cell = (layout.width - 2 * m.side) / 3
            for (index, word) in words.enumerated() {
                let center = CGPoint(x: m.side + cell * (CGFloat(index) + 0.5), y: m.stripTop + m.stripHeight / 2)
                context.draw(
                    Text(word).font(.system(size: 17)).foregroundColor(Color(uiColor: palette.stripText)),
                    at: center
                )
            }
        }
        for key in layout.keys {
            let isAction = key.kind == .returnKey
            // The keyboard's own keycap drawing, so a theme's material looks as it will.
            context.withCGContext { cg in
                cg.fillKeycap(
                    key.frame, fill: isAction ? palette.actionFill : palette.keyFill,
                    radius: m.cornerRadius, material: palette.material
                )
            }
            let ink = Color(uiColor: isAction ? .white : palette.keyText)
            let center = CGPoint(x: key.frame.midX, y: key.frame.midY)
            if let symbol = Self.symbol(for: key.kind) {
                context.draw(Text(Image(systemName: symbol)).font(.system(size: 17)).foregroundColor(ink), at: center)
            } else if key.kind != .space {
                let fontSize: CGFloat = key.character != nil && !key.isNumberRow ? min(24, key.frame.height * 0.55) : 15
                context.draw(Text(key.label).font(.system(size: fontSize)).foregroundColor(ink), at: center)
            }
        }
    }

    private static func symbol(for kind: KeyKind) -> String? {
        switch kind {
        case .shift: "shift"
        case .delete: "delete.left"
        case .returnKey: "return"
        case .globe: "globe"
        case .emoji: "face.smiling"
        case .hex: "waveform"
        case .dismiss: "keyboard.chevron.compact.down"
        default: nil
        }
    }
}
