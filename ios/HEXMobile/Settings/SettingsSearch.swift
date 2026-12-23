import SwiftUI

/// Home's search field over the settings pages: finds a setting by its title, its description,
/// its page or another word for it, and opens its page at that row.
@MainActor
enum SettingsSearch {
    static let enabledKey = "experiments.settingsSearch"

    /// Settings › Labs › Your tweaks › Settings search. On until turned off.
    static var isEnabled: Bool {
        get { KeyboardBridge.sharedDefaults?.object(forKey: enabledKey) as? Bool ?? true }
        set { KeyboardBridge.sharedDefaults?.set(newValue, forKey: enabledKey) }
    }

    /// The scroll `id` of the row with this title.
    nonisolated static func anchor(_ title: String) -> String { "settings-search:\(title)" }

    struct Item: Identifiable {
        let page: SettingsPage
        let title: String
        var detail: String?
        /// Other words people look for it by, in English.
        var keywords = ""
        /// The row whose switch or choice shows this one, on the same page.
        var under: String?
        var isShown: @MainActor () -> Bool = { true }

        nonisolated var id: String { "\(page.rawValue)/\(title)" }

        /// The row to open the page at: this one, or the one that shows it while it's hidden.
        @MainActor
        var target: String {
            guard !isShown(), let under,
                  let parent = SettingsSearch.items.first(where: { $0.page == page && $0.title == under }) else {
                return title
            }
            return parent.target
        }
    }

    /// The settings `query` finds, best first: titles that start with it, then titles with a word
    /// that does, then descriptions, pages and other words. Every word of the query has to match.
    static func results(for query: String, in items: [Item] = items) -> [Item] {
        let wanted = words(query)
        guard !wanted.isEmpty else { return [] }
        let phrase = fold(query).trimmingCharacters(in: .whitespacesAndNewlines)
        let ranked = items.enumerated().compactMap { index, item -> (rank: Int, index: Int, item: Item)? in
            let title = fold(item.title)
            let rest = fold([item.detail ?? "", item.page.title, item.keywords].joined(separator: " "))
            let titleWords = words(title)
            let allWords = titleWords + words(rest)
            func starts(_ word: String, in words: [String]) -> Bool { words.contains { $0.hasPrefix(word) } }
            if title.hasPrefix(phrase) { return (0, index, item) }
            if wanted.allSatisfy({ starts($0, in: titleWords) }) { return (1, index, item) }
            // Chinese has no spaces between words, so its text matches anywhere.
            if !phrase.allSatisfy(\.isASCII), title.contains(phrase) { return (1, index, item) }
            if wanted.allSatisfy({ starts($0, in: allWords) }) { return (2, index, item) }
            if !phrase.allSatisfy(\.isASCII), rest.contains(phrase) { return (2, index, item) }
            return nil
        }
        return ranked.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.item)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    private static func words(_ text: String) -> [String] {
        fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
}

extension EnvironmentValues {
    /// The title of the row Home's search opened the page at.
    @Entry var settingsSearchTarget: String?
}

extension View {
    /// Marks a row's title as the place Home's search scrolls to, lit for a moment when it did.
    @ViewBuilder
    func settingsSearchTarget(_ title: String?) -> some View {
        if let title {
            modifier(SettingsSearchTarget(title: title))
        } else {
            self
        }
    }
}

private struct SettingsSearchTarget: ViewModifier {
    let title: String
    @Environment(\.settingsSearchTarget) private var target
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLit = false
    @State private var wasLit = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
                    .fill(HexTheme.success.opacity(0.28))
                    .padding(.horizontal, -6)
                    .padding(.vertical, -3)
                    .opacity(isLit ? 1 : 0)
            }
            .task {
                guard target == title, !wasLit else { return }
                wasLit = true
                isLit = true
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(HexMotion.settleAnimation(reduceMotion: reduceMotion)) { isLit = false }
            }
            .id(SettingsSearch.anchor(title))
    }
}

/// The field itself, with Cancel while searching.
struct SettingsSearchField: View {
    @Binding var query: String
    var focused: FocusState<Bool>.Binding
    let isSearching: Bool
    let submit: () -> Void
    let cancel: () -> Void
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 48

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.body)
                    .foregroundStyle(HexTheme.textMuted)
                    .accessibilityHidden(true)
                TextField(
                    "Search settings",
                    text: $query,
                    prompt: Text("Search settings").foregroundStyle(HexTheme.textMuted)
                )
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused(focused)
                .onSubmit(submit)
                .accessibilityIdentifier("settings-search")
                if !query.isEmpty {
                    Button {
                        query = ""
                        focused.wrappedValue = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.body)
                            .foregroundStyle(HexTheme.textMuted)
                            .frame(minWidth: 32, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, query.isEmpty ? 16 : 8)
            .frame(minHeight: minHeight)
            .background(
                HexTheme.bgBase,
                in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
            )
            .contentShape(Rectangle())
            .onTapGesture { focused.wrappedValue = true }

            if isSearching {
                Button("Cancel", action: cancel)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings-search-cancel")
            }
        }
    }
}

struct SettingsSearchResults: View {
    let query: String
    let open: (SettingsSearch.Item) -> Void

    var body: some View {
        let results = SettingsSearch.results(for: query)
        if results.isEmpty {
            Text("No settings found")
                .font(.subheadline)
                .foregroundStyle(HexTheme.textMuted)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else {
            SettingsCard {
                ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { SettingsDivider(leading: 50) }
                    Button { open(item) } label: { SettingsSearchResultLabel(item: item) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("settings-search-result")
                }
            }
        }
    }
}

private struct SettingsSearchResultLabel: View {
    let item: SettingsSearch.Item
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.page.icon)
                .font(.body)
                .foregroundStyle(HexTheme.textMuted)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                Text([item.page.title, item.detail].compactMap(\.self).joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(HexTheme.textMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(HexTheme.textMuted)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}
