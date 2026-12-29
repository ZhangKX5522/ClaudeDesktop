import Foundation

enum GitFileChangeKind: String, Sendable, Hashable {
    case modified = "M"
    case added = "A"
    case deleted = "D"
    case renamed = "R"
    case copied = "C"
    case untracked = "?"
    case unmerged = "U"

    var label: String {
        switch self {
        case .modified: return "Modified"
        case .added: return "Added"
        case .deleted: return "Deleted"
        case .renamed: return "Renamed"
        case .copied: return "Copied"
        case .untracked: return "Untracked"
        case .unmerged: return "Conflict"
        }
    }
}

struct GitStatusEntry: Identifiable, Hashable, Sendable {
    let id: String
    let path: String
    let originalPath: String?
    let indexStatus: GitFileChangeKind?
    let workTreeStatus: GitFileChangeKind?
    let additions: Int
    let deletions: Int
    let isCodeFile: Bool

    var displayKind: GitFileChangeKind {
        workTreeStatus ?? indexStatus ?? .modified
    }

    var isStaged: Bool {
        indexStatus != nil && indexStatus != .untracked
    }

    var isUnstaged: Bool {
        workTreeStatus != nil
    }

    var fileName: String {
        (path as NSString).lastPathComponent
    }
}

struct GitBranchInfo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let isCurrent: Bool
    let isRemote: Bool
    let commitShortHash: String
    let commitSubject: String
    let relativeDate: String
}

struct GitCommitInfo: Identifiable, Hashable, Sendable {
    let id: String // full hash
    let hash: String
    let shortHash: String
    let subject: String
    let authorName: String
    let relativeDate: String
    let isoDate: String
    let filesChanged: Int
    let insertions: Int
    let deletions: Int
}

enum GitDiffLineKind: Sendable, Hashable {
    case context
    case addition
    case deletion
    case hunkHeader
    case meta
}

struct GitDiffLine: Identifiable, Hashable, Sendable {
    let id: Int
    let kind: GitDiffLineKind
    let oldLineNumber: Int?
    let newLineNumber: Int?
    let text: String
}

struct GitDiffHunk: Identifiable, Hashable, Sendable {
    let id: String
    let header: String
    let oldStart: Int
    let newStart: Int
    let lines: [GitDiffLine]
}

struct GitDiffFile: Identifiable, Hashable, Sendable {
    let id: String
    let path: String
    let oldPath: String?
    let additions: Int
    let deletions: Int
    let isBinary: Bool
    let isCodeFile: Bool
    let hunks: [GitDiffHunk]

    var fileName: String {
        (path as NSString).lastPathComponent
    }
}

struct GitRepositorySnapshot: Sendable {
    let isGitRepository: Bool
    let branchName: String
    let isDetachedHead: Bool
    let headShortHash: String
    let upstreamName: String?
    let aheadCount: Int
    let behindCount: Int
    let remoteName: String?
    let statusEntries: [GitStatusEntry]
    let branches: [GitBranchInfo]
    let commits: [GitCommitInfo]
    let workingTreeDiffs: [GitDiffFile]
    let stagedDiffs: [GitDiffFile]
    let latestCommitDiffs: [GitDiffFile]
    let totalAdditions: Int
    let totalDeletions: Int
    let usedFallbackReader: Bool
    let lastRefreshedAt: Date

    static let notARepository = GitRepositorySnapshot(
        isGitRepository: false,
        branchName: "",
        isDetachedHead: false,
        headShortHash: "",
        upstreamName: nil,
        aheadCount: 0,
        behindCount: 0,
        remoteName: nil,
        statusEntries: [],
        branches: [],
        commits: [],
        workingTreeDiffs: [],
        stagedDiffs: [],
        latestCommitDiffs: [],
        totalAdditions: 0,
        totalDeletions: 0,
        usedFallbackReader: false,
        lastRefreshedAt: Date()
    )

    var hasWorkingChanges: Bool {
        !statusEntries.isEmpty
    }

    var allWorkingDiffs: [GitDiffFile] {
        var combined: [GitDiffFile] = []
        var seen = Set<String>()
        for d in workingTreeDiffs {
            combined.append(d)
            seen.insert(d.path)
        }
        for d in stagedDiffs where !seen.contains(d.path) {
            combined.append(d)
            seen.insert(d.path)
        }
        return combined
    }

    /// Code-only diffs preferred for Claude's code-editing simulation (strictly real diffs, docs excluded).
    var realCodeDiffsForSimulation: [(sourceLabel: String, diff: GitDiffFile)] {
        var result: [(String, GitDiffFile)] = []
        for d in workingTreeDiffs where d.isCodeFile && !d.isBinary && !d.hunks.isEmpty {
            result.append(("Working Tree Diff", d))
        }
        for d in stagedDiffs where d.isCodeFile && !d.isBinary && !d.hunks.isEmpty {
            if !result.contains(where: { $0.1.path == d.path }) {
                result.append(("Staged Diff", d))
            }
        }
        let commitLabel = commits.first.map { "Commit \($0.shortHash)" } ?? "Latest Commit"
        for d in latestCommitDiffs where d.isCodeFile && !d.isBinary && !d.hunks.isEmpty {
            if !result.contains(where: { $0.1.path == d.path }) {
                result.append((commitLabel, d))
            }
        }
        return result
    }
}
