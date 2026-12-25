import Foundation
import Observation

/// Reads setup files from Files, iCloud Drive or another provider. Only the app does this; the
/// keyboard has none of it. A file iCloud hasn't brought down yet downloads as it's read
/// (`NSFileCoordinator`), which waits, so every read here is off the main thread.
nonisolated enum KeyboardSetupReader {
    static let maxBytes = 8 * 1024 * 1024

    enum Failure: Error, Equatable {
        case couldNotOpen
        case tooLarge
        case refused(KeyboardSetupFile.ImportError)

        var message: String {
            switch self {
            case .couldNotOpen: String(localized: "Hex couldn’t open that file.")
            case .tooLarge: String(localized: "This file is larger than 8 MB, too large for a keyboard setup.")
            case .refused(.newerVersion): String(localized: "This file is from a newer Hex. Update Hex to import it.")
            case .refused(.empty): String(localized: "There's nothing in this file Hex can import.")
            case .refused(.unreadable): String(localized: "This isn't a Hex keyboard file.")
            }
        }
    }

    typealias Contents = Result<KeyboardSetupFile, Failure>

    private static let queue = DispatchQueue(label: "anomaly.hex.mobile.keyboard-setup", qos: .userInitiated, attributes: .concurrent)

    private static func background<Value: Sendable>(_ work: @escaping @Sendable () -> Value) async -> Value {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// A file picked in Files, or one in a folder whose access is already open.
    static func open(_ url: URL) async -> Contents {
        await background {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            var contents = Contents.failure(.couldNotOpen)
            try? HexInbox.AccessHooks.defaultCoordinate(url, registerCancel: { _ in }) { contents = read($0) }
            return contents
        }
    }

    static func read(_ url: URL) -> Contents {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .failure(.couldNotOpen) }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxBytes + 1) else { return .failure(.couldNotOpen) }
        guard data.count <= maxBytes else { return .failure(.tooLarge) }
        do {
            return .success(try KeyboardSetupFile.read(data))
        } catch {
            return .failure(.refused(error))
        }
    }

    /// A folder opened from its bookmark. `close` ends the access.
    struct Folder: Sendable {
        let url: URL
        let scoped: Bool
        /// A new bookmark, where iOS says the saved one is out of date.
        let refreshed: Data?
        /// The `.json` files in it, by name; nil when the folder can't be read.
        let files: [URL]?

        func close() {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
    }

    static func openFolder(_ bookmark: Data) async -> Folder? {
        await background {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale) else { return nil }
            let scoped = url.startAccessingSecurityScopedResource()
            var files: [URL]?
            try? HexInbox.AccessHooks.defaultCoordinate(url, registerCancel: { _ in }) { files = packs(in: $0) }
            return Folder(url: url, scoped: scoped, refreshed: stale ? (try? self.bookmark(url)) : nil, files: files)
        }
    }

    static func bookmark(_ url: URL) throws -> Data {
        try url.bookmarkData(options: .minimalBookmark)
    }

    /// The `.json` files right in `folder`. One iCloud hasn't downloaded can show as
    /// `.name.json.icloud`; it's listed under its own name, and reading that downloads it.
    static func packs(in folder: URL) -> [URL]? {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return nil }
        let json = names.compactMap { name -> String? in
            let real = name.hasPrefix(".") && name.hasSuffix(".icloud") ? String(name.dropFirst().dropLast(".icloud".count)) : name
            return !real.hasPrefix(".") && real.lowercased().hasSuffix(".json") ? real : nil
        }
        return Set(json).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { folder.appendingPathComponent($0) }
    }
}

/// Keyboard setup file › Packs folder: a folder in Files or iCloud Drive whose setup files Hex
/// lists, to import one at a time. Hex only reads it, and only while its page shows.
@MainActor
@Observable
final class KeyboardPackFolder {
    static let bookmarkKey = "keyboardSetup.packsFolder"

    struct Pack: Identifiable {
        let url: URL
        /// Nil while it's being read or downloaded.
        var contents: KeyboardSetupReader.Contents?
        var id: String { url.lastPathComponent }
        var name: String { url.deletingPathExtension().lastPathComponent }
    }

    /// The folder's name, once it opened.
    private(set) var name: String?
    private(set) var packs: [Pack] = []
    /// The folder was moved, deleted, or its provider is gone.
    private(set) var isMissing = false
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isChosen: Bool { name != nil || isMissing }

    /// Remembers a folder picked in Files; false when iOS won't let Hex keep it.
    func choose(_ url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bookmark = try? KeyboardSetupReader.bookmark(url) else { return false }
        defaults.set(bookmark, forKey: Self.bookmarkKey)
        packs = []
        return true
    }

    func forget() {
        defaults.removeObject(forKey: Self.bookmarkKey)
        (name, packs, isMissing) = (nil, [], false)
    }

    /// Lists the folder, then reads its files, each showing as it's ready.
    func reload() async {
        guard let bookmark = defaults.data(forKey: Self.bookmarkKey) else { return }
        let folder = await KeyboardSetupReader.openFolder(bookmark)
        defer { folder?.close() }
        guard !Task.isCancelled, defaults.data(forKey: Self.bookmarkKey) == bookmark else { return }
        if let refreshed = folder?.refreshed { defaults.set(refreshed, forKey: Self.bookmarkKey) }
        guard let folder, let files = folder.files else {
            (name, packs, isMissing) = (nil, [], true)
            return
        }
        let read = Dictionary(packs.map { ($0.id, $0.contents) }, uniquingKeysWith: { first, _ in first })
        (name, isMissing) = (folder.url.lastPathComponent, false)
        packs = files.map { Pack(url: $0, contents: read[$0.lastPathComponent] ?? nil) }
        await withTaskGroup(of: (URL, KeyboardSetupReader.Contents).self) { group in
            for file in files { group.addTask { (file, await KeyboardSetupReader.open(file)) } }
            for await (file, contents) in group {
                if let index = packs.firstIndex(where: { $0.url == file }) { packs[index].contents = contents }
            }
        }
    }
}
