import SwiftUI

/// Settings › Typing and gestures › Learned words (Labs › Edit learned words): how many words the
/// keyboard learned, opening the page that edits them.
struct LearnedWordsRow: View {
    @State private var count = 0
    @State private var showsPage = SettingsSnapshotFixture.opensLearnedWords

    var body: some View {
        Button {
            showsPage = true
        } label: {
            HStack(spacing: 12) {
                SettingsRowLabel(
                    title: String(localized: "Learned words"),
                    detail: count == 0
                        ? String(localized: "None yet")
                        : String(localized: "\(count) learned words")
                )
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(HexTheme.textMuted)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $showsPage) { LearnedWordsPage() }
        .onAppear(perform: recount)
        .onChange(of: showsPage) { _, shown in
            if !shown { recount() }
        }
    }

    private func recount() {
        let words = LearnedWordsPage.languages.map { LearnedWordsStore(language: $0?.rawValue).words }
        count = Set(words.joined().map { $0.lowercased() }).count
    }
}

/// The words the keyboard learned, a list for each language with Learn each language separately
/// on: find one, add one, tap it to fix its capitals, or delete it for good. The keyboard takes
/// the changes the next time it shows.
struct LearnedWordsPage: View {
    @Environment(\.scenePhase) private var scenePhase
    /// Nil is the one list every language shares.
    @State private var language: KeyboardLanguage? = Self.languages.first.flatMap { $0 }
    @State private var words: [String] = []
    @State private var deleted: [String] = []
    @State private var query = ""
    @State private var editing: String?
    @State private var draft = ""

    /// The languages with a list of their own: the ones you type in, then any that learned words
    /// before. Only the shared list while Learn each language separately is off.
    static var languages: [KeyboardLanguage?] {
        guard TypingJournalSettings().learnsPerLanguage else { return [nil] }
        let typed = LanguageSettings().keyboardLanguages
        let learned = KeyboardLanguage.allCases.filter {
            !typed.contains($0) && KeyboardBridge.sharedDefaults?.data(forKey: LearnedWordsStore.key(for: $0.rawValue)) != nil
        }
        return typed.isEmpty && learned.isEmpty ? [.english] : typed + learned
    }

    private var found: [String] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? words : words.filter { $0.localizedStandardContains(query) }
    }

    /// The word typed in the field, when it could join the list.
    private var addable: String? {
        guard let word = LearnedWordsStore.word(from: query),
              !words.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) else { return nil }
        return word
    }

    var body: some View {
        SettingsPageScaffold(title: "Learned words") {
            if Self.languages.count > 1 {
                languagePicker
            }
            SettingsCard {
                field
                if let addable {
                    SettingsDivider()
                    addButton(addable)
                }
            }
            if found.isEmpty {
                note(words.isEmpty ? String(localized: "No words yet") : String(localized: "No learned word matches"))
            } else {
                SettingsCard {
                    LazyVStack(spacing: 0) {
                        ForEach(found, id: \.self) { word in
                            if word != found.first { SettingsDivider() }
                            wordRow(word)
                        }
                    }
                }
            }
            note(String(localized: "Hex learns a word you keep over autocorrect, or one no dictionary knows that you type on three occasions. Words stay on this device."))
            if !deleted.isEmpty {
                deletedWords
            }
        }
        .onAppear(perform: reload)
        .onChange(of: language) { reload() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { reload() }
        }
        .alert("Edit word", isPresented: isEditing, presenting: editing) { word in
            TextField(word, text: $draft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Save") { save(draft, over: word) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The keyboard suggests it with these capitals, and puts them in when you type it in lowercase.")
        }
    }

    // MARK: - Rows

    private var languagePicker: some View {
        SettingsCard {
            HStack {
                Text("Language")
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                Spacer(minLength: 8)
                Menu {
                    Picker("Language", selection: $language) {
                        ForEach(Self.languages, id: \.self) { language in
                            Text(language?.displayName ?? "").tag(language)
                        }
                    }
                } label: {
                    SettingsMenuValue(value: language?.displayName ?? "")
                }
                .accessibilityLabel(String(localized: "Language"))
                .accessibilityValue(language?.displayName ?? "")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(HexTheme.textMuted)
                .accessibilityHidden(true)
            TextField("Find or add a word", text: $query)
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { if let addable { add(addable) } }
                .accessibilityIdentifier("learned-words-field")
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
    }

    private func addButton(_ word: String) -> some View {
        Button {
            add(word)
        } label: {
            Label(String(localized: "Add “\(word)”"), systemImage: "plus")
                .font(.body)
                .foregroundStyle(HexTheme.textBase)
                .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("learned-words-add")
    }

    private func wordRow(_ word: String) -> some View {
        HStack(spacing: 0) {
            Button {
                draft = word
                editing = word
            } label: {
                Text(word)
                    .font(.body)
                    .foregroundStyle(HexTheme.textBase)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .padding(.leading, 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "Edits its capitals"))
            Button {
                delete(word)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(HexTheme.textMuted)
                    .frame(width: 48, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Delete \(word)"))
        }
    }

    @ViewBuilder
    private var deletedWords: some View {
        SettingsSectionHeader(title: "Deleted words")
        SettingsCard {
            LazyVStack(spacing: 0) {
                ForEach(deleted, id: \.self) { word in
                    if word != deleted.first { SettingsDivider() }
                    HStack {
                        Text(word)
                            .font(.body)
                            .foregroundStyle(HexTheme.textMuted)
                        Spacer(minLength: 8)
                        Button("Allow again") { edit { $0.allowAgain(word) } }
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(HexTheme.textBase)
                            .frame(minHeight: 48)
                            .accessibilityLabel(String(localized: "Allow \(word) again"))
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        note(String(localized: "Never learned or suggested, even after Delete what Hex learned."))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(HexTheme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
    }

    // MARK: - Edits

    private var isEditing: Binding<Bool> {
        Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })
    }

    private func add(_ word: String) {
        edit { $0.add(word) }
        TypingJournal.forgetKeeps(of: word)
        query = ""
    }

    private func delete(_ word: String) {
        edit { $0.remove(word, in: [language?.rawValue ?? RemovedWordsStore.everyLanguage]) }
        TypingJournal.forgetKeeps(of: word)
    }

    /// New capitals for `word`; with other letters, the new word takes its place.
    private func save(_ draft: String, over word: String) {
        guard let new = LearnedWordsStore.word(from: draft), new != word else { return }
        if new.lowercased() == word.lowercased() {
            edit { $0.respell(as: new) }
            TypingJournal.forgetKeeps(of: new)
            return
        }
        delete(word)
        add(new)
    }

    /// Reads the list as the keyboard left it, changes it and shows it: a word learned since the
    /// page opened isn't lost.
    private func edit(_ change: (LearnedWordsStore) -> Void) {
        change(LearnedWordsStore(language: language?.rawValue))
        reload()
    }

    private func reload() {
        let store = LearnedWordsStore(language: language?.rawValue)
        words = store.words.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        deleted = store.removed.words(in: language?.rawValue)
    }
}
