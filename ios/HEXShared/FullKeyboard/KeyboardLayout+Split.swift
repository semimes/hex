import CoreGraphics

/// The split keyboard: each half laid out and tiled with its own touch targets.
extension KeyboardLayout {
    /// The split keyboard: each row's halves at the keyboard's sides with Apple's key sizes,
    /// row 2 in half a key from the side and row 3's letters a key and a half, two space bars,
    /// and touch targets that tile each half but leave the middle to no key.
    static func buildSplitKeys(
        width: CGFloat,
        metrics m: KeyboardMetrics,
        layer: KeyboardLayer,
        field: KeyboardFieldKind,
        showsGlobe: Bool,
        showsEmoji: Bool,
        inset: CGFloat,
        language: KeyboardLanguage,
        letters: KeyboardLetterLayout = .own,
        custom: CustomKeyboardLayout? = nil,
        hexPlacement placement: HexKeyPlacement,
        dvorakPunctuation: Bool = false,
        commaPeriodKeys: Bool = false,
        noCommaKey: Bool = false,
        scale: CGFloat = 1,
        keyGap: CGFloat? = nil
    ) -> (keys: [KeyboardKey], split: SplitGeometry) {
        // Apple's Duo sizes, or Settings › Keyboard › Split keyboard's fitted to its halves.
        let g = SplitGeometry(leftEdge: 0, rightEdge: 0, scale: scale, keyGap: keyGap)
        // Dvorak splits like the other layouts, delete ending row 3 (Apple's split Dvorak unobserved).
        let rows = characterRows(for: layer, language: language, letters: letters, custom: custom, noComma: noCommaKey)
        // Settings › Labs › Dvorak punctuation: on the split keyboard, a URL, email or web search
        // field keeps its field-specific punctuation beside space, so its row 1 stays Apple's.
        let punctuation = layer == .letters && letters == .dvorak && dvorakPunctuation
        let punctuationRow = punctuation && field == .text
        let left = inset + m.side
        let right = width - inset - m.side
        let p = g.pitch

        func rowY(_ row: Int) -> CGFloat {
            if row == numberRowIndex { return m.stripArea + m.keysTop }
            return m.stripArea + m.keysTop + m.numberRowPitch + CGFloat(row) * (m.keyHeight + m.rowGap)
        }
        var drawn: [(kind: KeyKind, row: Int, frame: CGRect, label: String, rightHalf: Bool, shifted: String?)] = []
        func add(_ kind: KeyKind, row: Int, x: CGFloat, w: CGFloat, label: String, rightHalf: Bool, shifted: String? = nil) {
            let h = row == numberRowIndex ? m.numberRowHeight : m.keyHeight
            drawn.append((kind, row, CGRect(x: x, y: rowY(row), width: w, height: h), label, rightHalf, shifted))
        }
        func addRow(_ chars: [String], row: Int, leftStart: CGFloat, rightEnd: CGFloat) -> (CGFloat, CGFloat) {
            let (l, r) = SplitGeometry.halves(chars)
            for (i, ch) in l.enumerated() {
                add(.character(ch), row: row, x: leftStart + CGFloat(i) * p, w: g.keyWidth, label: ch, rightHalf: false)
            }
            let rStart = rightEnd - CGFloat(r.count) * p + g.gap
            for (i, ch) in r.enumerated() {
                add(.character(ch), row: row, x: rStart + CGFloat(i) * p, w: g.keyWidth, label: ch, rightHalf: true)
            }
            return (leftStart + CGFloat(l.count) * p - g.gap, rStart)
        }

        // The number row over row 1's halves: 1 to 5 and 6 to 0 (the 123 page's symbols alike).
        let numberRow = drawsNumberRow(m)
        if numberRow {
            _ = addRow(numberRowKeys(for: layer, language: language, custom: custom), row: numberRowIndex, leftStart: left, rightEnd: right)
        }

        // Rows 1 and 2: row 2 sits half a key in from each side. With the experiment, comma and
        // period join row 1's left half on a pitch narrowed so that half keeps its right edge,
        // and the right half stays exactly where it was: the split gap doesn't move.
        let leftEdge: CGFloat
        let rightEdge: CGFloat
        if punctuationRow {
            let (leftChars, rightChars) = SplitGeometry.halves(rows[0])
            let edge = left + CGFloat(leftChars.count) * p - g.gap
            // The half keeps its keys, g on both halves included, and the two punctuation keys
            // take their room from the pitch.
            let chars = [",", "."] + leftChars
            let rowWidth = min(g.keyWidth, (edge - left + g.gap) / CGFloat(chars.count) - g.gap)
            let shifted = [",": "<", ".": ">"]
            for (i, ch) in chars.enumerated() {
                add(.character(ch), row: 0, x: left + CGFloat(i) * (rowWidth + g.gap), w: rowWidth, label: ch, rightHalf: false, shifted: shifted[ch])
            }
            let start = right - CGFloat(rightChars.count) * p + g.gap
            for (i, ch) in rightChars.enumerated() {
                add(.character(ch), row: 0, x: start + CGFloat(i) * p, w: g.keyWidth, label: ch, rightHalf: true)
            }
            leftEdge = edge
            rightEdge = start
        } else {
            let edges = addRow(rows[0], row: 0, leftStart: left, rightEnd: right)
            leftEdge = edges.0
            rightEdge = edges.1
        }
        _ = addRow(rows[1], row: 1, leftStart: left + p / 2, rightEnd: right - p / 2)

        // Row 3: shift (or the page switch) and delete at the sides, the middle keys a key and a
        // half in from each side.
        switch layer {
        case .letters: add(.shift, row: 2, x: left, w: g.modifierWidth, label: "shift", rightHalf: false)
        case .numbers: add(.layerSwitch(.symbols), row: 2, x: left, w: g.modifierWidth, label: "#+=", rightHalf: false)
        case .symbols, .custom: add(.layerSwitch(.numbers), row: 2, x: left, w: g.modifierWidth, label: "123", rightHalf: false)
        }
        _ = addRow(rows[2], row: 2, leftStart: left + 1.5 * p, rightEnd: right - 1.5 * p)
        add(.delete, row: 2, x: right - g.modifierWidth, w: g.modifierWidth, label: "delete", rightHalf: true)

        // Row 4: 123/ABC, globe?, emoji? and a space bar on the left; a space bar, the field's
        // extras, Hex (when it sits in the row) and return on the right.
        var x = left
        let switchKind: KeyKind = layer == .letters ? .layerSwitch(.numbers) : .layerSwitch(.letters)
        add(switchKind, row: 3, x: x, w: g.layerSwitchWidth, label: layer == .letters ? "123" : language.lettersKeyLabel, rightHalf: false)
        x += g.layerSwitchWidth + g.gap
        if showsGlobe {
            add(.globe, row: 3, x: x, w: g.smallKeyWidth, label: "globe", rightHalf: false)
            x += g.smallKeyWidth + g.gap
        }
        if showsEmoji {
            add(.emoji, row: 3, x: x, w: g.smallKeyWidth, label: "emoji", rightHalf: false)
            x += g.smallKeyWidth + g.gap
        }
        // With the experiment, a semicolon sits just before the left space bar, which keeps
        // ending where it did, where the bar holds a key and a space besides.
        var leftSpaceW = max(g.keyWidth, leftEdge - x)
        if punctuation, leftSpaceW >= 2 * g.keyWidth + g.gap {
            add(.character(";"), row: 3, x: x, w: g.keyWidth, label: ";", rightHalf: false, shifted: ":")
            x += g.keyWidth + g.gap
            leftSpaceW -= g.keyWidth + g.gap
        }
        add(.space, row: 3, x: x, w: leftSpaceW, label: "space", rightHalf: false)

        var trailing = field.keysRightOfSpace(width: g.smallKeyWidth)
        if !placement.isInStrip {
            trailing.append((.hex, g.smallKeyWidth, "hex"))
        }
        trailing.append((.returnKey, g.returnWidth, "return"))
        let trailingWidth = trailing.reduce(0) { $0 + $1.1 + g.gap }
        let spaceRightWidth = max(g.keyWidth, right - rightEdge - trailingWidth)
        add(.space, row: 3, x: rightEdge, w: spaceRightWidth, label: "space", rightHalf: true)
        x = rightEdge + spaceRightWidth + g.gap
        for (kind, w, label) in trailing {
            add(kind, row: 3, x: x, w: w, label: label, rightHalf: true)
            x += w + g.gap
        }

        // Settings › Labs › Comma and period keys: a comma just left of the left half's
        // space bar and a period just right of the right half's, taking their width from the
        // bars, where each still holds a letter-wide key and a space besides it.
        if commaPeriodKeys {
            Self.addSplitCommaPeriodKeys(to: &drawn, keyWidth: g.keyWidth, gap: g.gap, comma: !noCommaKey)
        }

        // Touch targets: each half tiles from its side to half a gap past its inner key; the
        // middle between the halves is no key's.
        let top = m.stripArea - max(m.stripBottom, stripTouchBand)
        var keys: [KeyboardKey] = []
        for row in (numberRow ? [numberRowIndex] : []) + Array(0..<4) {
            let y0 = row == numberRowIndex || (row == 0 && !numberRow) ? top : rowY(row) - m.rowGap / 2
            let y1 = row == 3 ? m.totalHeight : rowY(row == numberRowIndex ? 0 : row + 1) - m.rowGap / 2
            for half in [false, true] {
                let items = drawn.filter { $0.row == row && $0.rightHalf == half }.sorted { $0.frame.minX < $1.frame.minX }
                for (i, item) in items.enumerated() {
                    let x0 = i == 0 ? (half ? item.frame.minX - g.gap / 2 : 0) : (items[i - 1].frame.maxX + item.frame.minX) / 2
                    let x1 = i == items.count - 1 ? (half ? width : item.frame.maxX + g.gap / 2) : (item.frame.maxX + items[i + 1].frame.minX) / 2
                    keys.append(KeyboardKey(
                        kind: item.kind,
                        row: row,
                        frame: item.frame,
                        hitFrame: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0),
                        label: item.label,
                        shifted: item.shifted
                    ))
                }
            }
        }
        if placement.isInStrip {
            keys.append(stripHexKey(width: width, metrics: m, inset: inset, placement: placement))
        }
        return (keys, SplitGeometry(leftEdge: leftEdge, rightEdge: rightEdge, scale: scale, keyGap: keyGap))
    }
}

