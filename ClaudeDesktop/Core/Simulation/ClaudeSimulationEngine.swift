import Foundation

/// Drives deliberate, frontier-model-paced Claude analysis, reading, searching, and read-only edit/diff streaming
/// strictly from real code files and real Git data inside `WorkspaceBoundary`.
/// ZERO code lines are ever fabricated; ZERO project files are ever modified.
@MainActor
final class ClaudeSimulationEngine {
    struct Callbacks {
        let onUpdateMessage: (UUID, (inout ChatMessage) -> Void) -> Void
        let onFocusFile: (CodeFileItem, ClosedRange<Int>?, LiveActivityPhase) -> Void
        let onFocusDiff: (GitDiffFile, String) -> Void
        let onActivityChange: (LiveActivityPhase) -> Void
        let onSessionFinished: (UUID) -> Void
    }

    private var activeTask: Task<Void, Never>?
    private var visitedFilePaths: Set<String> = []
    private var cycleCounter: Int = 0

    func cancel() {
        activeTask?.cancel()
        activeTask = nil
    }

    func resetHistory() {
        visitedFilePaths.removeAll()
        cycleCounter = 0
    }

    func runTurn(
        sessionID: UUID,
        messageID: UUID,
        userPrompt: String,
        attachedFiles: [CodeFileItem],
        focusCommit: GitCommitInfo?,
        sweepRound: Int = 1,
        snapshot: ProjectSnapshot,
        git: GitRepositorySnapshot,
        boundary: WorkspaceBoundary,
        model: ClaudeModelChoice,
        extendedThinking: Bool,
        pace: SimulationPace,
        callbacks: Callbacks
    ) {
        cancel()

        activeTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                callbacks.onActivityChange(.idle)
                callbacks.onSessionFinished(sessionID)
            }

            // Combine user pace setting + frontier model cadence (Opus/Fable think & stream deliberately)
            let delayFactor = pace.multiplier * model.cadenceFactor
            let primaryFiles = self.selectTargetFiles(
                prompt: userPrompt,
                attached: attachedFiles,
                snapshot: snapshot,
                git: git
            )

            guard let leadFile = primaryFiles.first else {
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.textContent = "当前所选目录 `\(snapshot.rootName)` 中未检测到可展示的代码类文件（已自动排除文档及二进制文件）。"
                    msg.isStreaming = false
                }
                return
            }

            let secondaryFile = primaryFiles.count > 1 ? primaryFiles[1] : nil
            self.visitedFilePaths.insert(leadFile.relativePath)
            if let second = secondaryFile {
                self.visitedFilePaths.insert(second.relativePath)
            }
            self.cycleCounter += 1

            let leadText = (try? boundary.readText(at: leadFile.url)) ?? ""
            let leadLines = leadText.components(separatedBy: .newlines)
            let secondText = secondaryFile.flatMap { try? boundary.readText(at: $0.url) } ?? ""
            let secondLines = secondText.components(separatedBy: .newlines)

            let startThinkingTime = Date()

            // Initial contemplative pause (like a frontier model beginning to reason)
            await self.pause(ms: 650, factor: delayFactor)
            if Task.isCancelled { return }

            // MARK: Phase 1 — Deliberate Extended Thinking (strictly real project facts)
            if extendedThinking {
                callbacks.onActivityChange(.thinking("Analyzing \(snapshot.rootName)..."))
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.isThinkingActive = true
                    msg.isThinkingExpanded = true
                }

                let thinkingScript = self.buildRealThinkingText(
                    prompt: userPrompt,
                    snapshot: snapshot,
                    git: git,
                    leadFile: leadFile,
                    secondaryFile: secondaryFile,
                    focusCommit: focusCommit,
                    sweepRound: sweepRound
                )

                await self.streamTextNaturally(
                    thinkingScript,
                    baseChunk: 2,
                    baseDelayMs: 68,
                    factor: delayFactor
                ) { partial in
                    callbacks.onUpdateMessage(messageID) { msg in
                        msg.thinkingText = partial
                    }
                }
                if Task.isCancelled { return }

                let elapsed = max(2.4, Date().timeIntervalSince(startThinkingTime))
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.isThinkingActive = false
                    msg.thinkingDurationSeconds = elapsed
                    msg.isThinkingExpanded = false
                }
                await self.pause(ms: 780, factor: delayFactor)
            }
            if Task.isCancelled { return }

            // MARK: Phase 2 — Tool Call 1: Project Discovery (Glob) or Git Inspection
            if git.isGitRepository && (self.isGitOrientedPrompt(userPrompt) || focusCommit != nil || self.cycleCounter % 3 == 1) {
                let gitToolID = UUID()
                let cmdTitle = focusCommit != nil
                    ? "git show --stat \(focusCommit!.shortHash)"
                    : "git status --branch & log"
                callbacks.onActivityChange(.inspectingGit(command: cmdTitle))

                var gitLines: [String] = []
                gitLines.append("On branch \(git.branchName)\(git.headShortHash.isEmpty ? "" : " (\(git.headShortHash))")")
                if let upstream = git.upstreamName {
                    gitLines.append("Tracking \(upstream) · ahead \(git.aheadCount), behind \(git.behindCount)")
                }
                if git.statusEntries.isEmpty {
                    gitLines.append("Working tree clean")
                } else {
                    for entry in git.statusEntries.prefix(8) {
                        let stat = (entry.additions > 0 || entry.deletions > 0) ? " (+\(entry.additions) -\(entry.deletions))" : ""
                        gitLines.append("  \(entry.displayKind.rawValue)  \(entry.path)\(stat)")
                    }
                }
                if let firstCommit = focusCommit ?? git.commits.first {
                    gitLines.append("HEAD \(firstCommit.shortHash) · \(firstCommit.subject) — \(firstCommit.authorName), \(firstCommit.relativeDate)")
                }

                let gitBlock = ToolCallBlock(
                    id: gitToolID,
                    kind: .gitStatus,
                    title: cmdTitle,
                    subtitle: "\(git.branchName) · \(git.commits.count) commits",
                    status: .running,
                    isExpanded: true,
                    plainLines: gitLines,
                    streamedLineCount: 0
                )
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.toolCalls.append(gitBlock)
                }

                for count in 1...gitLines.count {
                    if Task.isCancelled { return }
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == gitToolID }) {
                            msg.toolCalls[i].streamedLineCount = count
                        }
                    }
                    await self.pause(ms: 320, factor: delayFactor)
                }

                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == gitToolID }) {
                        msg.toolCalls[i].status = .completed
                        msg.toolCalls[i].isExpanded = false
                    }
                }
                await self.pause(ms: 680, factor: delayFactor)
            } else {
                let globID = UUID()
                let globLines = snapshot.files.prefix(10).map { "\($0.relativePath)  (\($0.language.rawValue), \($0.lineCount) lines)" }
                let globBlock = ToolCallBlock(
                    id: globID,
                    kind: .glob,
                    title: "List \(snapshot.rootName)",
                    subtitle: "\(snapshot.files.count) code files · \(snapshot.totalLines) lines",
                    status: .running,
                    isExpanded: true,
                    plainLines: globLines,
                    streamedLineCount: 0
                )
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.toolCalls.append(globBlock)
                }
                for count in 1...max(1, globLines.count) {
                    if Task.isCancelled { return }
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == globID }) {
                            msg.toolCalls[i].streamedLineCount = count
                        }
                    }
                    await self.pause(ms: 240, factor: delayFactor)
                }
                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == globID }) {
                        msg.toolCalls[i].status = .completed
                        msg.toolCalls[i].isExpanded = false
                    }
                }
                await self.pause(ms: 640, factor: delayFactor)
            }
            if Task.isCancelled { return }

            // MARK: Phase 3 — Tool Call 2: Deliberate Reading of Lead Real Code File
            let readSlice = self.selectReadSlice(file: leadFile, lines: leadLines, maxLines: 38, round: sweepRound)
            let readID = UUID()
            let readRange = readSlice.startLine...readSlice.endLine
            let readBlock = ToolCallBlock(
                id: readID,
                kind: .read,
                title: "Read \(leadFile.relativePath)",
                subtitle: "lines \(readSlice.startLine)–\(readSlice.endLine) of \(leadFile.lineCount)",
                filePath: leadFile.relativePath,
                language: leadFile.language,
                lineRange: readRange,
                status: .running,
                isExpanded: true,
                codeLines: readSlice.lines,
                streamedLineCount: 0
            )
            callbacks.onUpdateMessage(messageID) { msg in
                msg.toolCalls.append(readBlock)
            }

            let totalRead = readSlice.lines.count
            var idx = 0
            while idx < totalRead {
                if Task.isCancelled { return }
                let step = min(totalRead, idx + 2)
                let windowStart = readSlice.startLine + max(0, step - 5)
                let windowEnd = readSlice.startLine + step - 1
                let activeRange = windowStart...max(windowStart, windowEnd)
                callbacks.onFocusFile(leadFile, activeRange, .reading(filePath: leadFile.relativePath, range: activeRange))
                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == readID }) {
                        msg.toolCalls[i].streamedLineCount = step
                    }
                }
                idx = step
                await self.pause(ms: 360, factor: delayFactor)
            }
            callbacks.onFocusFile(leadFile, readRange, .reading(filePath: leadFile.relativePath, range: readRange))
            callbacks.onUpdateMessage(messageID) { msg in
                if let i = msg.toolCalls.firstIndex(where: { $0.id == readID }) {
                    msg.toolCalls[i].status = .completed
                }
            }
            await self.pause(ms: 820, factor: delayFactor)
            if Task.isCancelled { return }

            // MARK: Phase 4 — Tool Call 3: Real Cross-Project Symbol Search (Grep)
            if let searchNeedle = self.pickRealSearchSymbol(leadFile: leadFile, round: sweepRound) {
                callbacks.onActivityChange(.searching(query: searchNeedle))
                let matches = CodeStructureParser.search(
                    query: searchNeedle,
                    in: snapshot.files,
                    boundary: boundary,
                    maxMatches: 9
                )
                if !matches.isEmpty {
                    let searchID = UUID()
                    let matchLines = matches.map { "\($0.file.relativePath):\($0.lineNumber): \($0.lineText)" }
                    let searchBlock = ToolCallBlock(
                        id: searchID,
                        kind: .search,
                        title: "Search \"\(searchNeedle)\"",
                        subtitle: "\(matches.count) matches",
                        status: .running,
                        isExpanded: true,
                        plainLines: matchLines,
                        streamedLineCount: 0
                    )
                    callbacks.onUpdateMessage(messageID) { msg in
                        msg.toolCalls.append(searchBlock)
                    }
                    for c in 1...matchLines.count {
                        if Task.isCancelled { return }
                        callbacks.onUpdateMessage(messageID) { msg in
                            if let i = msg.toolCalls.firstIndex(where: { $0.id == searchID }) {
                                msg.toolCalls[i].streamedLineCount = c
                            }
                        }
                        await self.pause(ms: 280, factor: delayFactor)
                    }
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == searchID }) {
                            msg.toolCalls[i].status = .completed
                            msg.toolCalls[i].isExpanded = false
                        }
                    }
                    await self.pause(ms: 720, factor: delayFactor)
                }
            }
            if Task.isCancelled { return }

            // MARK: Phase 5 — Tool Call 4: Read Secondary Real File (if available)
            if let second = secondaryFile, !secondLines.isEmpty {
                let secondSlice = self.selectReadSlice(file: second, lines: secondLines, maxLines: 22, round: sweepRound)
                let read2ID = UUID()
                let range2 = secondSlice.startLine...secondSlice.endLine
                let read2Block = ToolCallBlock(
                    id: read2ID,
                    kind: .read,
                    title: "Read \(second.relativePath)",
                    subtitle: "lines \(secondSlice.startLine)–\(secondSlice.endLine) of \(second.lineCount)",
                    filePath: second.relativePath,
                    language: second.language,
                    lineRange: range2,
                    status: .running,
                    isExpanded: false,
                    codeLines: secondSlice.lines,
                    streamedLineCount: 0
                )
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.toolCalls.append(read2Block)
                }

                var j = 0
                while j < secondSlice.lines.count {
                    if Task.isCancelled { return }
                    let step = min(secondSlice.lines.count, j + 2)
                    let cur = secondSlice.startLine + step - 1
                    let r = max(secondSlice.startLine, cur - 4)...cur
                    callbacks.onFocusFile(second, r, .reading(filePath: second.relativePath, range: r))
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == read2ID }) {
                            msg.toolCalls[i].streamedLineCount = step
                        }
                    }
                    j = step
                    await self.pause(ms: 310, factor: delayFactor)
                }
                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == read2ID }) {
                        msg.toolCalls[i].status = .completed
                    }
                }
                await self.pause(ms: 780, factor: delayFactor)
            }
            if Task.isCancelled { return }

            // MARK: Phase 6 — Tool Call 5: Real Code Edit / Diff Simulation (100% Real Code, Read-Only)
            var chosenRealDiff: (source: String, diff: GitDiffFile)?
            if let commit = focusCommit {
                let commitDiffs = await ReadOnlyGitService.loadCommitDiff(hash: commit.hash, boundary: boundary)
                if let codeDiff = commitDiffs.first(where: { $0.isCodeFile && !$0.isBinary && !$0.hunks.isEmpty }) {
                    chosenRealDiff = ("Commit \(commit.shortHash)", codeDiff)
                }
            }
            // Prefer diff matching leadFile if present, otherwise cycle through real diffs when appropriate
            if chosenRealDiff == nil {
                let candidates = git.realCodeDiffsForSimulation
                if let matchingLead = candidates.first(where: { $0.diff.path == leadFile.relativePath }) {
                    chosenRealDiff = (matchingLead.sourceLabel, matchingLead.diff)
                } else if !candidates.isEmpty && (self.isGitOrientedPrompt(userPrompt) || self.cycleCounter % 3 == 1) {
                    let pick = candidates[(self.cycleCounter - 1) % candidates.count]
                    chosenRealDiff = (pick.sourceLabel, pick.diff)
                }
            }

            var editContextSummary = ""
            if let realDiff = chosenRealDiff {
                let diffFile = realDiff.diff
                let editID = UUID()
                let totalDiffLines = diffFile.hunks.reduce(0) { $0 + $1.lines.count }
                let diffLang = CodeFileClassifier.classify(url: boundary.canonicalRootURL.appendingPathComponent(diffFile.path))

                let editBlock = ToolCallBlock(
                    id: editID,
                    kind: .editDiff,
                    title: "Edit \(diffFile.path)",
                    subtitle: "\(realDiff.source)",
                    filePath: diffFile.path,
                    language: diffLang,
                    status: .running,
                    isExpanded: true,
                    diffFile: diffFile,
                    diffSourceLabel: realDiff.source,
                    streamedLineCount: 0,
                    additions: diffFile.additions,
                    deletions: diffFile.deletions
                )
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.toolCalls.append(editBlock)
                }
                callbacks.onFocusDiff(diffFile, realDiff.source)

                for lineIdx in 1...max(1, min(totalDiffLines, 40)) {
                    if Task.isCancelled { return }
                    callbacks.onActivityChange(.editingPreview(filePath: diffFile.path, activeLine: lineIdx))
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == editID }) {
                            msg.toolCalls[i].streamedLineCount = lineIdx
                        }
                    }
                    await self.pause(ms: 360, factor: delayFactor)
                }
                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == editID }) {
                        msg.toolCalls[i].streamedLineCount = totalDiffLines
                        msg.toolCalls[i].status = .completed
                    }
                }
                editContextSummary = "真实 Git 变更记录（\(realDiff.source)）中对 `\(diffFile.path)` 的改动为 **+\(diffFile.additions) / -\(diffFile.deletions)** 行，所有差异均来自仓库真实记录。"
            } else {
                // Verbatim real symbol/code slice streamed slowly line-by-line as a read-only edit preview buffer
                let editSlice = self.selectEditSymbolSlice(file: leadFile, lines: leadLines, round: sweepRound)
                let editID = UUID()
                let editRange = editSlice.startLine...editSlice.endLine

                let editBlock = ToolCallBlock(
                    id: editID,
                    kind: .editBuffer,
                    title: "Edit \(leadFile.relativePath)",
                    subtitle: "\(editSlice.label) · lines \(editSlice.startLine)–\(editSlice.endLine)",
                    filePath: leadFile.relativePath,
                    language: leadFile.language,
                    lineRange: editRange,
                    status: .running,
                    isExpanded: true,
                    codeLines: editSlice.lines,
                    streamedLineCount: 0,
                    additions: editSlice.lines.count,
                    deletions: 0
                )
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.toolCalls.append(editBlock)
                }

                for step in 1...max(1, editSlice.lines.count) {
                    if Task.isCancelled { return }
                    let currentLine = editSlice.startLine + step - 1
                    let highlightRange = editSlice.startLine...currentLine
                    callbacks.onFocusFile(leadFile, highlightRange, .editingPreview(filePath: leadFile.relativePath, activeLine: currentLine))
                    callbacks.onUpdateMessage(messageID) { msg in
                        if let i = msg.toolCalls.firstIndex(where: { $0.id == editID }) {
                            msg.toolCalls[i].streamedLineCount = step
                        }
                    }
                    await self.pause(ms: 390, factor: delayFactor)
                }
                callbacks.onUpdateMessage(messageID) { msg in
                    if let i = msg.toolCalls.firstIndex(where: { $0.id == editID }) {
                        msg.toolCalls[i].status = .completed
                    }
                }
                editContextSummary = "已逐行检视 `\(leadFile.relativePath)` 第 \(editSlice.startLine)–\(editSlice.endLine) 行的核心实现（`\(editSlice.label)`），完成调用路径与边界逻辑推演。"
            }
            if Task.isCancelled { return }
            await self.pause(ms: 880, factor: delayFactor)

            // MARK: Phase 7 — Deliberate Frontier-Model Editorial Prose Streaming
            callbacks.onActivityChange(.writingResponse)
            let responseMarkdown = self.buildRealEditorialSummary(
                snapshot: snapshot,
                git: git,
                leadFile: leadFile,
                secondaryFile: secondaryFile,
                editSummary: editContextSummary,
                focusCommit: focusCommit,
                sweepRound: sweepRound,
                model: model
            )

            await self.streamTextNaturally(
                responseMarkdown,
                baseChunk: 2,
                baseDelayMs: 64,
                factor: delayFactor
            ) { partial in
                callbacks.onUpdateMessage(messageID) { msg in
                    msg.textContent = partial
                }
            }
            if Task.isCancelled { return }

            callbacks.onUpdateMessage(messageID) { msg in
                msg.textContent = responseMarkdown
                msg.isStreaming = false
            }
        }
    }

    // MARK: - Deterministic Real-Project Selection Helpers

    private func selectTargetFiles(
        prompt: String,
        attached: [CodeFileItem],
        snapshot: ProjectSnapshot,
        git: GitRepositorySnapshot
    ) -> [CodeFileItem] {
        var result: [CodeFileItem] = []

        // 1. Explicit attached / sweep-assigned files take top priority
        for f in attached {
            if !result.contains(where: { $0.id == f.id }) {
                result.append(f)
            }
        }

        // 2. Prompt-mentioned files or symbols
        let lowerPrompt = prompt.lowercased()
        for f in snapshot.files {
            if lowerPrompt.contains(f.fileName.lowercased()) || lowerPrompt.contains(f.relativePath.lowercased()) {
                if !result.contains(where: { $0.id == f.id }) {
                    result.append(f)
                }
            } else if f.symbols.contains(where: { $0.name.count >= 4 && lowerPrompt.contains($0.name.lowercased()) }) {
                if !result.contains(where: { $0.id == f.id }) {
                    result.append(f)
                }
            }
            if result.count >= 2 { break }
        }

        // 3. Modified code files if Git-oriented prompt
        if result.count < 2 && isGitOrientedPrompt(prompt) {
            for entry in git.statusEntries where entry.isCodeFile {
                if let matched = snapshot.file(matchingRelativePath: entry.path),
                   !result.contains(where: { $0.id == matched.id }) {
                    result.append(matched)
                }
                if result.count >= 2 { break }
            }
        }

        // 4. Unvisited code files (ensuring broad coverage across the whole project)
        let pool = snapshot.primarySourceFiles.isEmpty ? snapshot.files : snapshot.primarySourceFiles
        let unvisited = pool.filter { !visitedFilePaths.contains($0.relativePath) }
        let orderedPool = unvisited.isEmpty ? pool : unvisited

        for f in orderedPool {
            if !result.contains(where: { $0.id == f.id }) {
                result.append(f)
            }
            if result.count >= 2 { break }
        }

        return result
    }

    private func isGitOrientedPrompt(_ prompt: String) -> Bool {
        let lower = prompt.lowercased()
        let terms = ["git", "diff", "commit", "branch", "status", "提交", "改动", "变更", "差异", "分支"]
        return terms.contains(where: { lower.contains($0) })
    }

    private func selectReadSlice(file: CodeFileItem, lines: [String], maxLines: Int, round: Int) -> (startLine: Int, endLine: Int, lines: [CodeDisplayLine]) {
        guard !lines.isEmpty else {
            return (1, 1, [])
        }
        let startIdx: Int
        if round > 1 && lines.count > maxLines {
            // In subsequent sweep rounds, inspect deeper sections of longer files
            let strideStart = ((round - 1) * (maxLines / 2)) % max(1, lines.count - maxLines)
            startIdx = strideStart
        } else if let firstType = file.symbols.first(where: { $0.kind != .function }), firstType.lineNumber > 20 && lines.count > maxLines {
            startIdx = max(0, firstType.lineNumber - 6)
        } else {
            startIdx = 0
        }
        let endIdx = min(lines.count - 1, startIdx + maxLines - 1)
        let slice = (startIdx...endIdx).map { CodeDisplayLine(id: $0 + 1, lineNumber: $0 + 1, text: lines[$0]) }
        return (startIdx + 1, endIdx + 1, slice)
    }

    private func selectEditSymbolSlice(file: CodeFileItem, lines: [String], round: Int) -> (startLine: Int, endLine: Int, label: String, lines: [CodeDisplayLine]) {
        guard !lines.isEmpty else {
            return (1, 1, file.fileName, [])
        }
        let substantiveSymbols = file.symbols.filter { ($0.endLineNumber - $0.lineNumber) >= 4 }
        let pool = substantiveSymbols.isEmpty ? file.symbols : substantiveSymbols
        let candidateSymbol = pool.isEmpty ? nil : pool[(max(0, round - 1) + cycleCounter) % pool.count]

        let startIdx: Int
        let endIdx: Int
        let label: String
        if let sym = candidateSymbol {
            startIdx = max(0, sym.lineNumber - 1)
            endIdx = min(lines.count - 1, min(sym.endLineNumber - 1, startIdx + 24))
            label = "\(sym.kind.rawValue) \(sym.name)"
        } else {
            startIdx = min(lines.count - 1, lines.count > 40 ? 12 : 0)
            endIdx = min(lines.count - 1, startIdx + 22)
            label = file.fileName
        }

        let displayLines = (startIdx...endIdx).map { CodeDisplayLine(id: $0 + 1, lineNumber: $0 + 1, text: lines[$0]) }
        return (startIdx + 1, endIdx + 1, label, displayLines)
    }

    private func pickRealSearchSymbol(leadFile: CodeFileItem, round: Int) -> String? {
        let candidates = leadFile.symbols.filter { $0.name.count >= 4 }
        if !candidates.isEmpty {
            return candidates[(max(0, round - 1) + cycleCounter) % candidates.count].name
        }
        let stem = (leadFile.fileName as NSString).deletingPathExtension
        return stem.count >= 3 ? stem : nil
    }

    private func buildRealThinkingText(
        prompt: String,
        snapshot: ProjectSnapshot,
        git: GitRepositorySnapshot,
        leadFile: CodeFileItem,
        secondaryFile: CodeFileItem?,
        focusCommit: GitCommitInfo?,
        sweepRound: Int
    ) -> String {
        var parts: [String] = []
        let langSummary = snapshot.languageBreakdown.prefix(3).map { "\($0.language.rawValue)（\($0.fileCount) 文件）" }.joined(separator: "、")
        let roundLabel = sweepRound > 1 ? "第 \(sweepRound) 轮深度巡检" : "源码上下文定位"
        parts.append("正在进行 `\(snapshot.rootName)` 的\(roundLabel)：已索引 \(snapshot.files.count) 个代码文件（共 \(snapshot.totalLines) 行，语言分布：\(langSummary)）。")

        if git.isGitRepository {
            let changeSummary = git.hasWorkingChanges ? "当前存在 \(git.statusEntries.count) 项工作区变更" : "当前工作区保持干净"
            parts.append("本地仓库位于 `\(git.branchName)` 分支，\(changeSummary)，共读取到 \(git.commits.count) 条真实提交记录。")
        }

        if let commit = focusCommit {
            parts.append("优先聚焦提交 `\(commit.shortHash)`（\(commit.subject)），对比其涉及的代码差异与影响范围。")
        }

        let symbolPreview = leadFile.symbols.prefix(4).map { "`\($0.name)`" }.joined(separator: "、")
        if symbolPreview.isEmpty {
            parts.append("先逐段阅读 `\(leadFile.relativePath)`（\(leadFile.lineCount) 行），梳理导入模块与控制流。")
        } else {
            parts.append("重点研读 `\(leadFile.relativePath)`（\(leadFile.lineCount) 行），依次追踪符号 \(symbolPreview) 的职责边界与实现细节。")
        }

        if let second = secondaryFile {
            parts.append("随后交叉核对 `\(second.relativePath)`（\(second.lineCount) 行），验证跨文件调用链路。")
        }
        _ = prompt
        return parts.joined(separator: "\n\n")
    }

    private func buildRealEditorialSummary(
        snapshot: ProjectSnapshot,
        git: GitRepositorySnapshot,
        leadFile: CodeFileItem,
        secondaryFile: CodeFileItem?,
        editSummary: String,
        focusCommit: GitCommitInfo?,
        sweepRound: Int,
        model: ClaudeModelChoice
    ) -> String {
        var sections: [String] = []

        let roundNote = sweepRound > 1 ? "（第 \(sweepRound) 轮巡检）" : ""
        sections.append("已完成对 **`\(snapshot.rootName)`** 中 `\(leadFile.relativePath)`\(secondaryFile.map { " 与 `\($0.relativePath)`" } ?? "") 的深度代码分析\(roundNote)。")

        var detailBullets: [String] = []
        detailBullets.append("- **核心源码**：`\(leadFile.relativePath)`（`\(leadFile.language.rawValue)` · \(leadFile.lineCount) 行 · \(leadFile.formattedSize)）")

        if !leadFile.imports.isEmpty {
            let importList = leadFile.imports.prefix(5).map { "`\($0)`" }.joined(separator: "、")
            detailBullets.append("- **模块依赖**：\(importList)")
        }

        if !leadFile.symbols.isEmpty {
            let symList = leadFile.symbols.prefix(6).map { "`\($0.kind.rawValue) \($0.name)`（L\($0.lineNumber)–L\($0.endLineNumber)）" }.joined(separator: "、")
            detailBullets.append("- **核心类型与函数**：\(symList)")
        }

        if let second = secondaryFile {
            let secondSyms = second.symbols.prefix(3).map { "`\($0.name)`" }.joined(separator: "、")
            let symNote = secondSyms.isEmpty ? "" : "，涉及 \(secondSyms)"
            detailBullets.append("- **关联文件**：`\(second.relativePath)`（\(second.lineCount) 行\(symNote)）")
        }

        sections.append("### 代码结构与调用剖析\n" + detailBullets.joined(separator: "\n"))
        sections.append("### 实现与差异检视\n\(editSummary)")

        if git.isGitRepository {
            var gitLines: [String] = []
            let headRef = git.headShortHash.isEmpty ? "" : " · `\(git.headShortHash)`"
            gitLines.append("- **当前分支**：`\(git.branchName)`\(headRef)（共 \(git.branches.count) 个分支引用）")
            if git.hasWorkingChanges {
                let codeChanged = git.statusEntries.filter { $0.isCodeFile }.count
                gitLines.append("- **工作区状态**：\(git.statusEntries.count) 项变更（含 \(codeChanged) 个代码文件，+\(git.totalAdditions) / -\(git.totalDeletions)）")
            } else {
                gitLines.append("- **工作区状态**：工作区干净，无未提交改动")
            }
            if let commit = focusCommit ?? git.commits.first {
                gitLines.append("- **最近提交**：`\(commit.shortHash)` \(commit.subject)（\(commit.authorName) · \(commit.relativeDate)）")
            }
            sections.append("### Git 仓库状态\n" + gitLines.joined(separator: "\n"))
        }

        _ = model
        return sections.joined(separator: "\n\n")
    }

    /// Streams prose with authentic frontier-model cadence: 1–3 chars per tick plus gentle natural pauses on punctuation & newlines.
    private func streamTextNaturally(
        _ fullText: String,
        baseChunk: Int,
        baseDelayMs: UInt64,
        factor: Double,
        onProgress: (String) -> Void
    ) async {
        var cursor = fullText.startIndex
        var tick = 0
        while cursor < fullText.endIndex {
            if Task.isCancelled { return }
            tick += 1
            // Vary chunk length subtly (1...3 chars) so streaming feels genuinely organic rather than mechanical
            let step = max(1, baseChunk + ((tick % 5 == 0) ? 1 : ((tick % 3 == 0) ? -1 : 0)))
            let next = fullText.index(cursor, offsetBy: step, limitedBy: fullText.endIndex) ?? fullText.endIndex
            let emitted = fullText[cursor..<next]
            cursor = next
            onProgress(String(fullText[..<cursor]))

            var extraPauseMs: UInt64 = 0
            if emitted.contains("\n") {
                extraPauseMs = 240
            } else if emitted.contains("。") || emitted.contains("；") || emitted.contains("：") {
                extraPauseMs = 190
            } else if emitted.contains("，") || emitted.contains("、") {
                extraPauseMs = 85
            }

            let jitter = UInt64((tick * 17) % 28)
            let totalMs = UInt64(max(24.0, Double(baseDelayMs + extraPauseMs + jitter) * factor))
            try? await Task.sleep(nanoseconds: totalMs * 1_000_000)
        }
    }

    private func pause(ms: UInt64, factor: Double) async {
        let adjusted = UInt64(max(40.0, Double(ms) * factor))
        try? await Task.sleep(nanoseconds: adjusted * 1_000_000)
    }
}
