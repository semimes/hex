import SwiftUI

/// A setup file that was read, on its way to the review sheet.
struct KeyboardSetupIncoming: Identifiable {
    let id = UUID()
    /// The file's name, without its extension.
    let name: String
    let file: KeyboardSetupFile
}

extension View {
    /// Shows `incoming`'s review sheet, and `message` as an alert.
    func keyboardSetupReview(
        _ incoming: Binding<KeyboardSetupIncoming?>, message: Binding<String?>, onImport: @escaping () -> Void
    ) -> some View {
        sheet(item: incoming) { KeyboardSetupReviewSheet(incoming: $0, onImport: onImport) }
            .alert(message.wrappedValue ?? "", isPresented: Binding(
                get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } }
            )) {
                Button(String(localized: "OK")) { message.wrappedValue = nil }
            }
    }
}

/// What a setup file would do here, before it does it: how much is new, how much replaces yours,
/// how many scripts come along, and every item to keep or leave out. Nothing changes until Import.
/// Names from the file are shown as plain text, shortened (`HexWordsText.display`).
struct KeyboardSetupReviewSheet: View {
    let incoming: KeyboardSetupIncoming
    let onImport: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var review: KeyboardSetupReview
    @State private var chosen: Set<KeyboardSetupItem.ID>
    /// After Import: the Labs switches still off that what came in needs, by name.
    @State private var labsToTurnOn: [String]?

    init(incoming: KeyboardSetupIncoming, onImport: @escaping () -> Void) {
        self.incoming = incoming
        self.onImport = onImport
        let review = KeyboardSetupReview(incoming.file)
        _review = State(initialValue: review)
        _chosen = State(initialValue: review.suggested)
    }

    var body: some View {
        NavigationStack {
            SettingsPageScaffold(title: labsToTurnOn == nil ? "Import setup" : "Setup imported") {
                Text(verbatim: HexWordsText.display(incoming.name))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(HexTheme.textBase)
                    .lineLimit(2)
                    .padding(.horizontal, 4)
                if let labsToTurnOn { imported(labsToTurnOn) } else { reviewing }
            }
            .toolbar {
                if labsToTurnOn == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Import", action: importChosen)
                            .disabled(review.incoming(chosen).isEmpty || !review.overfull(chosen).isEmpty)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
        .interactiveDismissDisabled(labsToTurnOn == nil && chosen != review.suggested)
    }

    @ViewBuilder
    private var reviewing: some View {
        counts
        ForEach(review.overfull(chosen), id: \.self) { kind in
            note(String(localized: "\(kind.title): Hex keeps \(kind.limit ?? 0) at most. Leave some out to import the rest."), color: HexTheme.danger)
        }
        if incoming.file.skipped > 0 {
            note(String(localized: "Left out because this Hex can't read them: \(incoming.file.skipped)"), color: HexTheme.warmMic)
        }
        KeyboardSetupItemList(
            items: review.items, chosen: $chosen, needed: review.needed(by: chosen),
            isFixed: { review.change($0) == .same }, detail: detail
        )
        if !review.settingChanges.isEmpty { settingChanges }
    }

    private var counts: some View {
        let incoming = review.incoming(chosen)
        let new = incoming.filter { review.change($0) == .new }.count
        let scripts = incoming.filter(\.hasScript).count
        return SettingsCard {
            TweakInfoRow(title: String(localized: "New"), detail: String(localized: "Added beside yours"), status: "\(new)")
            SettingsDivider()
            TweakInfoRow(
                title: String(localized: "Replaced"), detail: String(localized: "The file's version takes the place of yours"),
                status: "\(incoming.count - new)"
            )
            SettingsDivider()
            TweakInfoRow(
                title: String(localized: "Scripts"),
                detail: String(localized: "JavaScript in macros and panels. It runs only when you use them, and can read the text around the cursor, and the clipboard if a macro asks for it."),
                status: "\(scripts)"
            )
        }
    }

    private func detail(_ item: KeyboardSetupItem) -> String? {
        let change: String = switch review.change(item) {
        case .new: String(localized: "New")
        case .same: String(localized: "Already on this device")
        case .replaces:
            if case .settings = item {
                String(localized: "Changes your settings, listed below")
            } else if case .replaces(let mine) = review.change(item), mine != item.name {
                String(localized: "Replaces yours, \(HexWordsText.display(mine))")
            } else {
                String(localized: "Replaces yours")
            }
        }
        return item.hasScript ? change + " · " + String(localized: "Has a script") : change
    }

    @ViewBuilder
    private var settingChanges: some View {
        SettingsSectionHeader(title: "Settings it changes")
        SettingsCard {
            ForEach(Array(review.settingChanges.enumerated()), id: \.offset) { index, change in
                if index > 0 { SettingsDivider() }
                HStack(spacing: 12) {
                    Text(change.title)
                        .foregroundStyle(HexTheme.textBase)
                    Spacer(minLength: 8)
                    Text(change.value ?? String(localized: "Changes"))
                        .foregroundStyle(HexTheme.textMuted)
                }
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
        }
        .opacity(chosen.contains { $0.kind == .settings } ? 1 : 0.45)
    }

    @ViewBuilder
    private func imported(_ labs: [String]) -> some View {
        note(String(localized: "The keyboard uses it the next time it opens."), color: HexTheme.textBase)
        if !labs.isEmpty {
            note(String(localized: "To use all of it, turn these on in Labs: \(labs.formatted(.list(type: .and)))"), color: HexTheme.textMuted)
        }
    }

    private func note(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 4)
    }

    private func importChosen() {
        let file = review.importing(chosen)
        let kinds = Set(file.items.map(\.id.kind))
        file.importAll()
        var labs: [String] = []
        for kind in KeyboardSetupItem.Kind.allCases where kinds.contains(kind) {
            if let lab = kind.lab(), !lab.isOn, !labs.contains(lab.title) { labs.append(lab.title) }
        }
        labsToTurnOn = labs
        onImport()
    }
}

/// Setup items by kind, each with a check to pick it. One that something picked needs is checked
/// and stays so, saying what needs it; one that's fixed can't be picked.
struct KeyboardSetupItemList: View {
    let items: [KeyboardSetupItem]
    @Binding var chosen: Set<KeyboardSetupItem.ID>
    let needed: [KeyboardSetupItem.ID: String]
    var isFixed: (KeyboardSetupItem) -> Bool = { _ in false }
    let detail: (KeyboardSetupItem) -> String?

    var body: some View {
        ForEach(KeyboardSetupItem.Kind.allCases, id: \.self) { kind in
            let group = items.filter { $0.id.kind == kind }
            if !group.isEmpty {
                header(kind, ids: group.filter { !isFixed($0) }.map(\.id))
                SettingsCard {
                    ForEach(Array(group.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { SettingsDivider() }
                        row(item)
                    }
                }
            }
        }
    }

    private func header(_ kind: KeyboardSetupItem.Kind, ids: [KeyboardSetupItem.ID]) -> some View {
        HStack(alignment: .lastTextBaseline) {
            SettingsSectionHeader(title: LocalizedStringKey(kind.title))
            Spacer(minLength: 8)
            if ids.count > 1 {
                let all = chosen.isSuperset(of: ids)
                Button(all ? String(localized: "Select none") : String(localized: "Select all")) {
                    if all { chosen.subtract(ids) } else { chosen.formUnion(ids) }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
                .padding(.trailing, 16)
                .accessibilityLabel(all ? Text("Select no \(kind.title)") : Text("Select all \(kind.title)"))
            }
        }
    }

    private func row(_ item: KeyboardSetupItem) -> some View {
        let fixed = isFixed(item)
        let needer = needed[item.id]
        let isIn = !fixed && (needer != nil || chosen.contains(item.id))
        let lines = [detail(item), needer.map { String(localized: "Goes with \(HexWordsText.display($0))") }]
        return Button {
            if chosen.remove(item.id) == nil { chosen.insert(item.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isIn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isIn ? HexTheme.success : HexTheme.textMuted)
                    .opacity(fixed ? 0 : 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: HexWordsText.display(item.name))
                        .font(.body)
                        .foregroundStyle(fixed ? HexTheme.textMuted : HexTheme.textBase)
                        .lineLimit(1)
                    let line = lines.compactMap { $0 }.joined(separator: " · ")
                    if !line.isEmpty {
                        Text(verbatim: line)
                            .font(.footnote)
                            .foregroundStyle(HexTheme.textMuted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(fixed || needer != nil)
        .accessibilityAddTraits(isIn ? .isSelected : [])
    }
}
