import Foundation

enum WorkspaceSecurityError: LocalizedError, Sendable {
    case outsideWorkspaceBoundary(String)
    case symlinkEscapesWorkspace(String)
    case unreadableFile(String)
    case fileTooLarge(String, Int)
    case binaryFileUnsupported(String)

    var errorDescription: String? {
        switch self {
        case .outsideWorkspaceBoundary(let path):
            return "Access denied: path is outside the selected project folder (\(path))."
        case .symlinkEscapesWorkspace(let path):
            return "Access denied: symbolic link resolves outside the selected project folder (\(path))."
        case .unreadableFile(let path):
            return "Unable to read file in read-only mode: \(path)."
        case .fileTooLarge(let path, let bytes):
            return "Skipped large file (\(bytes) bytes): \(path)."
        case .binaryFileUnsupported(let path):
            return "Skipped binary file: \(path)."
        }
    }
}

/// Strictly confines every file operation to the single user-selected project folder.
/// Never exposes any write, create, move, or delete APIs.
final class WorkspaceBoundary: @unchecked Sendable {
    let rootURL: URL
    let canonicalRootURL: URL
    let canonicalRootPath: String
    let displayName: String

    private let securityScopedActive: Bool
    private let lock = NSLock()
    private var isClosed = false

    init(rootURL: URL, startSecurityScope: Bool = true) {
        self.rootURL = rootURL.standardizedFileURL
        if startSecurityScope {
            self.securityScopedActive = rootURL.startAccessingSecurityScopedResource()
        } else {
            self.securityScopedActive = false
        }
        let resolved = rootURL.resolvingSymlinksInPath().standardizedFileURL
        self.canonicalRootURL = resolved
        var path = resolved.path
        while path.count > 1 && path.hasSuffix("/") {
            path.removeLast()
        }
        self.canonicalRootPath = path
        self.displayName = rootURL.lastPathComponent.isEmpty ? path : rootURL.lastPathComponent
    }

    deinit {
        close()
    }

    func close() {
        lock.lock()
        defer { lock.unlock() }
        guard !isClosed else { return }
        isClosed = true
        if securityScopedActive {
            rootURL.stopAccessingSecurityScopedResource()
        }
    }

    /// Validates that `url` (after resolving all symlinks and `..` components) stays strictly inside `canonicalRootPath`.
    func validate(_ url: URL) throws -> URL {
        let standardized = url.standardizedFileURL
        let resolved = standardized.resolvingSymlinksInPath().standardizedFileURL
        var candidatePath = resolved.path
        while candidatePath.count > 1 && candidatePath.hasSuffix("/") {
            candidatePath.removeLast()
        }

        let isRoot = candidatePath == canonicalRootPath
        let isInside = canonicalRootPath == "/"
            ? candidatePath.hasPrefix("/")
            : candidatePath.hasPrefix(canonicalRootPath + "/")

        guard isRoot || isInside else {
            if standardized.path.hasPrefix(canonicalRootPath + "/") || standardized.path.hasPrefix(rootURL.path + "/") {
                throw WorkspaceSecurityError.symlinkEscapesWorkspace(standardized.lastPathComponent)
            }
            throw WorkspaceSecurityError.outsideWorkspaceBoundary(standardized.lastPathComponent)
        }
        return resolved
    }

    /// Safely resolves a relative path inside the project root.
    func resolveRelative(_ relativePath: String) throws -> URL {
        let clean = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let candidate = canonicalRootURL.appendingPathComponent(clean)
        return try validate(candidate)
    }

    /// Computes relative path from the project root for display purposes.
    func relativePath(for url: URL) -> String {
        guard let validated = try? validate(url) else {
            return url.lastPathComponent
        }
        let path = validated.path
        if path == canonicalRootPath {
            return ""
        }
        let prefix = canonicalRootPath == "/" ? "/" : canonicalRootPath + "/"
        if path.hasPrefix(prefix) {
            return String(path.dropFirst(prefix.count))
        }
        return validated.lastPathComponent
    }

    /// Strictly read-only file data access with size cap and boundary verification.
    func readData(at url: URL, maxBytes: Int = 512 * 1024) throws -> Data {
        let safeURL = try validate(url)

        let values = try safeURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true else {
            throw WorkspaceSecurityError.unreadableFile(relativePath(for: safeURL))
        }
        if let size = values.fileSize, size > maxBytes {
            throw WorkspaceSecurityError.fileTooLarge(relativePath(for: safeURL), size)
        }

        let handle = try FileHandle(forReadingFrom: safeURL)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        if data.count > maxBytes {
            throw WorkspaceSecurityError.fileTooLarge(relativePath(for: safeURL), data.count)
        }
        return data
    }

    /// Strictly read-only UTF-8 text loader that automatically rejects binary files.
    func readText(at url: URL, maxBytes: Int = 512 * 1024) throws -> String {
        let data = try readData(at: url, maxBytes: maxBytes)
        // Binary heuristic: NUL byte in first 4KB means binary
        let probeCount = min(data.count, 4096)
        if data.prefix(probeCount).contains(0) {
            throw WorkspaceSecurityError.binaryFileUnsupported(relativePath(for: url))
        }
        if let text = String(data: data, encoding: .utf8) {
            return text
        }
        if let latin = String(data: data, encoding: .isoLatin1) {
            return latin
        }
        throw WorkspaceSecurityError.binaryFileUnsupported(relativePath(for: url))
    }

    /// Checks whether `.git` exists directly inside the selected project root (never inspects parent folders).
    func localGitEntryURL() -> URL? {
        let gitURL = canonicalRootURL.appendingPathComponent(".git")
        guard FileManager.default.fileExists(atPath: gitURL.path) else {
            return nil
        }
        return try? validate(gitURL)
    }

    /// Parent directory path used exclusively for `GIT_CEILING_DIRECTORIES` so `git` never traverses above the selected folder.
    var gitCeilingDirectoryPath: String {
        canonicalRootURL.deletingLastPathComponent().path
    }
}

/// Persists only user-approved security-scoped folder bookmarks so the user can reopen their chosen project.
enum WorkspaceBookmarkStore {
    private static let recentBookmarksKey = "com.personal.claudedesktop.recentProjectBookmarks"

    struct SavedBookmark: Codable, Identifiable, Hashable {
        var id: String { path }
        let name: String
        let path: String
        let bookmarkData: Data
        let lastOpened: Date
    }

    static func save(url: URL) {
        guard let data = try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else {
            // Fallback when running non-sandboxed in unit tests or dev launch
            guard let fallback = try? url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            ) else { return }
            persist(name: url.lastPathComponent, path: url.path, data: fallback)
            return
        }
        persist(name: url.lastPathComponent, path: url.path, data: data)
    }

    private static func persist(name: String, path: String, data: Data) {
        var list = loadBookmarks().filter { $0.path != path }
        list.insert(SavedBookmark(name: name, path: path, bookmarkData: data, lastOpened: Date()), at: 0)
        if list.count > 6 {
            list = Array(list.prefix(6))
        }
        if let encoded = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(encoded, forKey: recentBookmarksKey)
        }
    }

    static func loadBookmarks() -> [SavedBookmark] {
        guard let data = UserDefaults.standard.data(forKey: recentBookmarksKey),
              let decoded = try? JSONDecoder().decode([SavedBookmark].self, from: data) else {
            return []
        }
        return decoded
    }

    static func resolve(_ bookmark: SavedBookmark) -> URL? {
        var stale = false
        if let url = try? URL(
            resolvingBookmarkData: bookmark.bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            return url
        }
        if let url = try? URL(
            resolvingBookmarkData: bookmark.bookmarkData,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            return url
        }
        return nil
    }

    static func remove(path: String) {
        let list = loadBookmarks().filter { $0.path != path }
        if let encoded = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(encoded, forKey: recentBookmarksKey)
        }
    }
}
