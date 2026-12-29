import Foundation

/// Strictly read-only Git inspector.
/// - Confines inspection strictly to the selected `WorkspaceBoundary` (never climbs into parent folders).
/// - Uses `--no-optional-locks`, `GIT_OPTIONAL_LOCKS=0`, `GIT_CONFIG_NOSYSTEM=1`, `GIT_CONFIG_GLOBAL=/dev/null`.
/// - Exposes an allowlist of strictly read-only operations; zero write commands exist.
enum ReadOnlyGitService {
    private enum AllowedSubcommand: String {
        case revParse = "rev-parse"
        case status = "status"
        case branch = "branch"
        case log = "log"
        case diff = "diff"
        case show = "show"
    }

    private struct CommandOutput {
        let exitCode: Int32
        let stdout: String
        let stderr: String
    }

    /// Probes real `git` executables directly to avoid `xcrun` shim overhead/issues inside sandboxed apps.
    private static func resolveGitExecutable() -> URL? {
        let candidates = [
            "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
            "/Library/Developer/CommandLineTools/usr/bin/git",
            "/opt/homebrew/bin/git",
            "/usr/local/bin/git",
            "/usr/bin/git"
        ]
        let fm = FileManager.default
        for path in candidates {
            if fm.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }

    private static func runReadOnly(
        _ subcommand: AllowedSubcommand,
        args: [String],
        boundary: WorkspaceBoundary,
        timeoutSeconds: TimeInterval = 5.0
    ) -> CommandOutput? {
        guard let executable = resolveGitExecutable() else {
            return nil
        }

        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = boundary.canonicalRootURL
        process.arguments = [
            "--no-optional-locks",
            "-C", boundary.canonicalRootPath,
            subcommand.rawValue
        ] + args

        // Hermetic read-only environment: never reads ~/.gitconfig or climbs past selected folder.
        var env: [String: String] = [
            "PATH": "/usr/bin:/bin",
            "LC_ALL": "C",
            "GIT_OPTIONAL_LOCKS": "0",
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CEILING_DIRECTORIES": boundary.gitCeilingDirectoryPath
        ]
        if let home = ProcessInfo.processInfo.environment["HOME"] {
            // Keep HOME benign while GIT_CONFIG_GLOBAL=/dev/null blocks reading ~/.gitconfig
            env["HOME"] = home
        }
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return nil
        }

        final class DataBox: @unchecked Sendable {
            var data = Data()
        }

        let outGroup = DispatchGroup()
        let outBox = DataBox()
        let errBox = DataBox()

        outGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            outBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            outGroup.leave()
        }

        outGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            outGroup.leave()
        }

        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            return nil
        }

        _ = outGroup.wait(timeout: .now() + 1.0)
        let stdout = String(data: outBox.data, encoding: .utf8) ?? String(data: outBox.data, encoding: .isoLatin1) ?? ""
        let stderr = String(data: errBox.data, encoding: .utf8) ?? ""
        return CommandOutput(exitCode: process.terminationStatus, stdout: stdout, stderr: stderr)
    }

    static func inspect(boundary: WorkspaceBoundary) async -> GitRepositorySnapshot {
        await Task.detached(priority: .userInitiated) {
            // Strict boundary check: ONLY recognize a git repository if `.git` exists directly inside the selected folder.
            guard let localGitURL = boundary.localGitEntryURL() else {
                return .notARepository
            }

            // Try genuine read-only `git` CLI first
            if let probe = runReadOnly(.revParse, args: ["--is-inside-work-tree"], boundary: boundary),
               probe.exitCode == 0,
               probe.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "true" {
                return inspectViaCLI(boundary: boundary)
            }

            // Graceful fallback: parse `.git` metadata directly in pure Swift (strictly read-only inside boundary)
            return inspectFallbackDotGit(dotGitURL: localGitURL, boundary: boundary)
        }.value
    }

    static func loadCommitDiff(hash: String, boundary: WorkspaceBoundary) async -> [GitDiffFile] {
        // Validate hex hash strictly to prevent argument injection
        let validHash = hash.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !validHash.isEmpty,
              validHash.count <= 64,
              validHash.allSatisfy({ $0.isHexDigit }) else {
            return []
        }

        return await Task.detached(priority: .userInitiated) {
            guard boundary.localGitEntryURL() != nil else { return [] }
            guard let out = runReadOnly(
                .show,
                args: ["--no-color", "--patch", "--format=", "-U3", validHash],
                boundary: boundary,
                timeoutSeconds: 6.0
            ), out.exitCode == 0 else {
                return []
            }
            return parseUnifiedDiff(out.stdout, boundary: boundary)
        }.value
    }

    // MARK: - CLI Inspection (Read-Only)

    private static func inspectViaCLI(boundary: WorkspaceBoundary) -> GitRepositorySnapshot {
        // 1. Status + Branch + Ahead/Behind
        let statusOut = runReadOnly(.status, args: ["--porcelain=v2", "--branch", "-uall"], boundary: boundary)
        var branchName = "HEAD"
        var isDetached = false
        var headShort = ""
        var upstream: String?
        var ahead = 0
        var behind = 0
        var rawEntries: [(path: String, orig: String?, idx: GitFileChangeKind?, wt: GitFileChangeKind?)] = []

        if let s = statusOut, s.exitCode == 0 {
            for line in s.stdout.components(separatedBy: .newlines) where !line.isEmpty {
                if line.hasPrefix("# branch.oid ") {
                    let oid = String(line.dropFirst("# branch.oid ".count)).trimmingCharacters(in: .whitespaces)
                    if oid != "(initial)" {
                        headShort = String(oid.prefix(7))
                    }
                } else if line.hasPrefix("# branch.head ") {
                    let head = String(line.dropFirst("# branch.head ".count)).trimmingCharacters(in: .whitespaces)
                    if head == "(detached)" {
                        isDetached = true
                        branchName = headShort.isEmpty ? "HEAD (detached)" : "HEAD @ \(headShort)"
                    } else {
                        branchName = head
                    }
                } else if line.hasPrefix("# branch.upstream ") {
                    upstream = String(line.dropFirst("# branch.upstream ".count)).trimmingCharacters(in: .whitespaces)
                } else if line.hasPrefix("# branch.ab ") {
                    let ab = String(line.dropFirst("# branch.ab ".count)).split(separator: " ")
                    for token in ab {
                        if token.hasPrefix("+"), let val = Int(token.dropFirst()) { ahead = val }
                        if token.hasPrefix("-"), let val = Int(token.dropFirst()) { behind = val }
                    }
                } else if line.hasPrefix("1 ") {
                    // 1 XY sub mH mI mW hH hI path
                    let parts = line.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: false)
                    if parts.count >= 9 {
                        let xy = String(parts[1])
                        let path = String(parts[8])
                        let idxChar = xy.first
                        let wtChar = xy.dropFirst().first
                        rawEntries.append((path, nil, mapPorcelainChar(idxChar), mapPorcelainChar(wtChar)))
                    }
                } else if line.hasPrefix("2 ") {
                    // 2 XY sub mH mI mW hH hI Xscore path\torigPath
                    let parts = line.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: false)
                    if parts.count >= 10 {
                        let xy = String(parts[1])
                        let pathPair = String(parts[9]).split(separator: "\t", maxSplits: 1)
                        let path = String(pathPair.first ?? "")
                        let orig = pathPair.count > 1 ? String(pathPair[1]) : nil
                        let idxChar = xy.first
                        let wtChar = xy.dropFirst().first
                        rawEntries.append((path, orig, mapPorcelainChar(idxChar), mapPorcelainChar(wtChar)))
                    }
                } else if line.hasPrefix("? ") {
                    let path = String(line.dropFirst(2))
                    rawEntries.append((path, nil, nil, .untracked))
                } else if line.hasPrefix("u ") {
                    let parts = line.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: false)
                    if parts.count >= 11 {
                        rawEntries.append((String(parts[10]), nil, .unmerged, .unmerged))
                    }
                }
            }
        }

        // 2. Working tree & staged diffs
        let wtDiffOut = runReadOnly(.diff, args: ["--no-color", "-U3"], boundary: boundary)
        let stagedDiffOut = runReadOnly(.diff, args: ["--cached", "--no-color", "-U3"], boundary: boundary)
        let wtDiffs = wtDiffOut?.exitCode == 0 ? parseUnifiedDiff(wtDiffOut!.stdout, boundary: boundary) : []
        let stagedDiffs = stagedDiffOut?.exitCode == 0 ? parseUnifiedDiff(stagedDiffOut!.stdout, boundary: boundary) : []

        var numstatByPath: [String: (add: Int, del: Int)] = [:]
        for d in wtDiffs {
            let prev = numstatByPath[d.path] ?? (0, 0)
            numstatByPath[d.path] = (prev.add + d.additions, prev.del + d.deletions)
        }
        for d in stagedDiffs {
            let prev = numstatByPath[d.path] ?? (0, 0)
            numstatByPath[d.path] = (prev.add + d.additions, prev.del + d.deletions)
        }

        let statusEntries: [GitStatusEntry] = rawEntries.map { entry in
            let stats = numstatByPath[entry.path] ?? (0, 0)
            let fileURL = boundary.canonicalRootURL.appendingPathComponent(entry.path)
            let isCode = CodeFileClassifier.classify(url: fileURL) != nil
            return GitStatusEntry(
                id: entry.path,
                path: entry.path,
                originalPath: entry.orig,
                indexStatus: entry.idx,
                workTreeStatus: entry.wt,
                additions: stats.add,
                deletions: stats.del,
                isCodeFile: isCode
            )
        }

        // 3. Branches
        let branchesOut = runReadOnly(
            .branch,
            args: ["-a", "--format=%(HEAD)%09%(refname:short)%09%(refname)%09%(objectname:short)%09%(contents:subject)%09%(committerdate:relative)"],
            boundary: boundary
        )
        var branches: [GitBranchInfo] = []
        if let b = branchesOut, b.exitCode == 0 {
            for line in b.stdout.components(separatedBy: .newlines) where !line.isEmpty {
                let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard cols.count >= 6 else { continue }
                let isCurrent = cols[0].trimmingCharacters(in: .whitespaces) == "*"
                let name = cols[1]
                let fullRef = cols[2]
                if name.contains("->") || fullRef.hasSuffix("/HEAD") { continue }
                let isRemote = fullRef.hasPrefix("refs/remotes/")
                branches.append(
                    GitBranchInfo(
                        id: fullRef,
                        name: name,
                        isCurrent: isCurrent,
                        isRemote: isRemote,
                        commitShortHash: cols[3],
                        commitSubject: cols[4],
                        relativeDate: cols[5]
                    )
                )
            }
        }

        // 4. Commit History (with real shortstat)
        let logFormat = "COMMIT%x1f%H%x1f%h%x1f%s%x1f%an%x1f%cr%x1f%cI"
        let logOut = runReadOnly(
            .log,
            args: ["-n", "35", "--shortstat", "--format=\(logFormat)"],
            boundary: boundary
        )
        let commits = logOut?.exitCode == 0 ? parseGitLog(logOut!.stdout) : []
        if headShort.isEmpty, let first = commits.first {
            headShort = first.shortHash
        }

        // 5. Latest commit diff (helpful when working tree is clean so user & Claude can inspect real recent changes)
        var latestCommitDiffs: [GitDiffFile] = []
        if let latest = commits.first {
            if let showOut = runReadOnly(.show, args: ["--no-color", "--patch", "--format=", "-U3", latest.hash], boundary: boundary),
               showOut.exitCode == 0 {
                latestCommitDiffs = parseUnifiedDiff(showOut.stdout, boundary: boundary)
            }
        }

        let totalAdd = wtDiffs.reduce(0) { $0 + $1.additions } + stagedDiffs.reduce(0) { $0 + $1.additions }
        let totalDel = wtDiffs.reduce(0) { $0 + $1.deletions } + stagedDiffs.reduce(0) { $0 + $1.deletions }

        return GitRepositorySnapshot(
            isGitRepository: true,
            branchName: branchName,
            isDetachedHead: isDetached,
            headShortHash: headShort,
            upstreamName: upstream,
            aheadCount: ahead,
            behindCount: behind,
            remoteName: upstream?.split(separator: "/").first.map(String.init),
            statusEntries: statusEntries,
            branches: branches,
            commits: commits,
            workingTreeDiffs: wtDiffs,
            stagedDiffs: stagedDiffs,
            latestCommitDiffs: latestCommitDiffs,
            totalAdditions: totalAdd,
            totalDeletions: totalDel,
            usedFallbackReader: false,
            lastRefreshedAt: Date()
        )
    }

    private static func mapPorcelainChar(_ ch: Character?) -> GitFileChangeKind? {
        guard let ch else { return nil }
        switch ch {
        case "M": return .modified
        case "A": return .added
        case "D": return .deleted
        case "R": return .renamed
        case "C": return .copied
        case "?": return .untracked
        case "U": return .unmerged
        default: return nil
        }
    }

    private static func parseGitLog(_ output: String) -> [GitCommitInfo] {
        var commits: [GitCommitInfo] = []
        let lines = output.components(separatedBy: .newlines)

        var current: (hash: String, short: String, subject: String, author: String, relDate: String, iso: String, files: Int, ins: Int, del: Int)?

        func flush() {
            guard let c = current else { return }
            commits.append(
                GitCommitInfo(
                    id: c.hash,
                    hash: c.hash,
                    shortHash: c.short,
                    subject: c.subject,
                    authorName: c.author,
                    relativeDate: c.relDate,
                    isoDate: c.iso,
                    filesChanged: c.files,
                    insertions: c.ins,
                    deletions: c.del
                )
            )
            current = nil
        }

        for line in lines {
            if line.hasPrefix("COMMIT\u{1f}") {
                flush()
                let parts = line.split(separator: "\u{1f}", omittingEmptySubsequences: false).map(String.init)
                if parts.count >= 7 {
                    current = (parts[1], parts[2], parts[3], parts[4], parts[5], parts[6], 0, 0, 0)
                }
            } else if var c = current, line.contains("changed") {
                let segments = line.split(separator: ",")
                for seg in segments {
                    let s = seg.trimmingCharacters(in: .whitespaces)
                    let num = Int(s.split(separator: " ").first ?? "") ?? 0
                    if s.contains("file") { c.files = num }
                    else if s.contains("insertion") { c.ins = num }
                    else if s.contains("deletion") { c.del = num }
                }
                current = c
            }
        }
        flush()
        return commits
    }

    static func parseUnifiedDiff(_ output: String, boundary: WorkspaceBoundary) -> [GitDiffFile] {
        let lines = output.components(separatedBy: .newlines)
        var files: [GitDiffFile] = []

        var currentPath: String?
        var currentOldPath: String?
        var currentIsBinary = false
        var currentHunks: [GitDiffHunk] = []
        var currentHunkHeader: String?
        var currentHunkOldStart = 0
        var currentHunkNewStart = 0
        var currentHunkLines: [GitDiffLine] = []
        var oldLine = 0
        var newLine = 0
        var fileAdditions = 0
        var fileDeletions = 0
        var lineCounter = 0

        let hunkRegex = try! NSRegularExpression(pattern: #"^@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@"#, options: [])

        func flushHunk() {
            guard let header = currentHunkHeader else { return }
            currentHunks.append(
                GitDiffHunk(
                    id: "\(currentPath ?? ""):\(currentHunks.count):\(header)",
                    header: header,
                    oldStart: currentHunkOldStart,
                    newStart: currentHunkNewStart,
                    lines: currentHunkLines
                )
            )
            currentHunkHeader = nil
            currentHunkLines = []
        }

        func flushFile() {
            flushHunk()
            guard let path = currentPath else { return }
            let candidateURL = boundary.canonicalRootURL.appendingPathComponent(path)
            let isCode = CodeFileClassifier.classify(url: candidateURL) != nil
            files.append(
                GitDiffFile(
                    id: "\(files.count):\(path)",
                    path: path,
                    oldPath: currentOldPath,
                    additions: fileAdditions,
                    deletions: fileDeletions,
                    isBinary: currentIsBinary,
                    isCodeFile: isCode,
                    hunks: currentHunks
                )
            )
            currentPath = nil
            currentOldPath = nil
            currentIsBinary = false
            currentHunks = []
            fileAdditions = 0
            fileDeletions = 0
        }

        for line in lines {
            if line.hasPrefix("diff --git ") {
                flushFile()
                let rest = String(line.dropFirst("diff --git ".count))
                if let bRange = rest.range(of: " b/") {
                    let aPart = String(rest[..<bRange.lowerBound])
                    let bPart = String(rest[bRange.upperBound...])
                    currentOldPath = aPart.hasPrefix("a/") ? String(aPart.dropFirst(2)) : aPart
                    currentPath = bPart
                } else {
                    currentPath = rest
                }
            } else if line.hasPrefix("Binary files ") || line.hasPrefix("GIT binary patch") {
                currentIsBinary = true
            } else if line.hasPrefix("+++ b/") {
                currentPath = String(line.dropFirst("+++ b/".count))
            } else if line.hasPrefix("--- a/") {
                currentOldPath = String(line.dropFirst("--- a/".count))
            } else if line.hasPrefix("@@ ") {
                flushHunk()
                currentHunkHeader = line
                let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)
                if let match = hunkRegex.firstMatch(in: line, options: [], range: nsRange) {
                    if let r1 = Range(match.range(at: 1), in: line) {
                        oldLine = Int(line[r1]) ?? 1
                        currentHunkOldStart = oldLine
                    }
                    if let r2 = Range(match.range(at: 2), in: line) {
                        newLine = Int(line[r2]) ?? 1
                        currentHunkNewStart = newLine
                    }
                }
                lineCounter += 1
                currentHunkLines.append(GitDiffLine(id: lineCounter, kind: .hunkHeader, oldLineNumber: nil, newLineNumber: nil, text: line))
            } else if currentHunkHeader != nil {
                if line.hasPrefix("+") && !line.hasPrefix("+++") {
                    lineCounter += 1
                    fileAdditions += 1
                    currentHunkLines.append(GitDiffLine(id: lineCounter, kind: .addition, oldLineNumber: nil, newLineNumber: newLine, text: String(line.dropFirst())))
                    newLine += 1
                } else if line.hasPrefix("-") && !line.hasPrefix("---") {
                    lineCounter += 1
                    fileDeletions += 1
                    currentHunkLines.append(GitDiffLine(id: lineCounter, kind: .deletion, oldLineNumber: oldLine, newLineNumber: nil, text: String(line.dropFirst())))
                    oldLine += 1
                } else if line.hasPrefix(" ") {
                    lineCounter += 1
                    currentHunkLines.append(GitDiffLine(id: lineCounter, kind: .context, oldLineNumber: oldLine, newLineNumber: newLine, text: String(line.dropFirst())))
                    oldLine += 1
                    newLine += 1
                } else if line.hasPrefix("\\ No newline") {
                    lineCounter += 1
                    currentHunkLines.append(GitDiffLine(id: lineCounter, kind: .meta, oldLineNumber: nil, newLineNumber: nil, text: line))
                }
            }
        }
        flushFile()
        return files
    }

    // MARK: - Pure Swift Read-Only `.git` Fallback Reader

    private static func inspectFallbackDotGit(dotGitURL: URL, boundary: WorkspaceBoundary) -> GitRepositorySnapshot {
        var branchName = "HEAD"
        var isDetached = false
        var headShort = ""

        let headURL = dotGitURL.appendingPathComponent("HEAD")
        if let headContent = try? boundary.readText(at: headURL) {
            let trimmed = headContent.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("ref: refs/heads/") {
                branchName = String(trimmed.dropFirst("ref: refs/heads/".count))
                let refURL = dotGitURL.appendingPathComponent(String(trimmed.dropFirst("ref: ".count)))
                if let sha = try? boundary.readText(at: refURL) {
                    headShort = String(sha.trimmingCharacters(in: .whitespacesAndNewlines).prefix(7))
                }
            } else {
                isDetached = true
                headShort = String(trimmed.prefix(7))
                branchName = "HEAD @ \(headShort)"
            }
        }

        // Read local branch refs under .git/refs/heads
        var branches: [GitBranchInfo] = []
        let headsDir = dotGitURL.appendingPathComponent("refs/heads")
        if let enumerator = FileManager.default.enumerator(at: headsDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            while let fileURL = enumerator.nextObject() as? URL {
                let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                guard vals?.isRegularFile == true else { continue }
                let rel = fileURL.path.replacingOccurrences(of: headsDir.path + "/", with: "")
                let sha = (try? boundary.readText(at: fileURL))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                branches.append(
                    GitBranchInfo(
                        id: "refs/heads/\(rel)",
                        name: rel,
                        isCurrent: rel == branchName,
                        isRemote: false,
                        commitShortHash: String(sha.prefix(7)),
                        commitSubject: "",
                        relativeDate: ""
                    )
                )
            }
        }

        // Read reflog entries from .git/logs/HEAD if present
        var commits: [GitCommitInfo] = []
        let reflogURL = dotGitURL.appendingPathComponent("logs/HEAD")
        if let logText = try? boundary.readText(at: reflogURL) {
            let entries = logText.components(separatedBy: .newlines).reversed()
            var seen = Set<String>()
            for line in entries where !line.isEmpty && commits.count < 25 {
                let parts = line.split(separator: "\t", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let meta = parts[0].split(separator: " ")
                guard meta.count >= 4 else { continue }
                let newHash = String(meta[1])
                if seen.contains(newHash) { continue }
                seen.insert(newHash)
                let author = String(meta[2])
                let message = String(parts[1])
                commits.append(
                    GitCommitInfo(
                        id: newHash,
                        hash: newHash,
                        shortHash: String(newHash.prefix(7)),
                        subject: message,
                        authorName: author,
                        relativeDate: "reflog",
                        isoDate: "",
                        filesChanged: 0,
                        insertions: 0,
                        deletions: 0
                    )
                )
            }
        }

        return GitRepositorySnapshot(
            isGitRepository: true,
            branchName: branchName,
            isDetachedHead: isDetached,
            headShortHash: headShort,
            upstreamName: nil,
            aheadCount: 0,
            behindCount: 0,
            remoteName: nil,
            statusEntries: [],
            branches: branches,
            commits: commits,
            workingTreeDiffs: [],
            stagedDiffs: [],
            latestCommitDiffs: [],
            totalAdditions: 0,
            totalDeletions: 0,
            usedFallbackReader: true,
            lastRefreshedAt: Date()
        )
    }
}
