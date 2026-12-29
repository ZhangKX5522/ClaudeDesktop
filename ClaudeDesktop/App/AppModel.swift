import Foundation
import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Observation

@Observable
@MainActor
final class AppModel {
    private enum StorageKeys {
        static let customUserName = "com.personal.claudedesktop.customUserName"
        static let customAvatarData = "com.personal.claudedesktop.customAvatarData"
        static let avatarColorPreset = "com.personal.claudedesktop.avatarColorPreset"
        static let timedWorkEnabled = "com.personal.claudedesktop.timedWorkEnabled"
        static let timedWorkDurationMinutes = "com.personal.claudedesktop.timedWorkDurationMinutes"
    }

    // MARK: - User Profile (Customizable Name & Avatar)
    var customUserName: String {
        didSet {
            UserDefaults.standard.set(customUserName, forKey: StorageKeys.customUserName)
        }
    }

    var avatarColorPreset: AvatarColorPreset {
        didSet {
            UserDefaults.standard.set(avatarColorPreset.rawValue, forKey: StorageKeys.avatarColorPreset)
        }
    }

    private(set) var customAvatarImage: NSImage?

    // MARK: - Typography, Model & Pace Preferences
    var chatFontStyle: ChatFontStyle = .editorialSerif
    var selectedModel: ClaudeModelChoice = .opus56
    var extendedThinkingEnabled: Bool = true
    var simulationPace: SimulationPace = .natural
    var continuousSimulationEnabled: Bool = true

    // MARK: - Scheduled Timed Continuous Work Loop
    var timedWorkEnabled: Bool {
        didSet {
            UserDefaults.standard.set(timedWorkEnabled, forKey: StorageKeys.timedWorkEnabled)
            if !timedWorkEnabled {
                stopTimedWorkSession(cancelCurrentTurn: false)
            }
        }
    }

    var timedWorkDurationMinutes: Int {
        didSet {
            let clamped = min(max(timedWorkDurationMinutes, 1), 480)
            if clamped != timedWorkDurationMinutes {
                timedWorkDurationMinutes = clamped
            }
            UserDefaults.standard.set(clamped, forKey: StorageKeys.timedWorkDurationMinutes)
        }
    }

    private(set) var isTimedSessionRunning: Bool = false
    private(set) var timedSessionEndDate: Date?
    private(set) var timedSessionRemainingSeconds: Int = 0
    private(set) var timedSessionFinishedNotice: Bool = false

    // Full-codebase sweep tracking (covers every real code file before looping)
    private(set) var sweepFiles: [CodeFileItem] = []
    private(set) var sweepCursor: Int = 0
    private(set) var sweepRound: Int = 1
    private(set) var totalSweptTurns: Int = 0

    // MARK: - Navigation & Layout Chrome
    var workspaceMode: WorkspaceMode = .code
    var isSidebarVisible: Bool = true
    var isInspectorVisible: Bool = false
    var inspectorWidth: CGFloat = 480
    var selectedInspectorTab: InspectorTab = .code
    var selectedGitSubtab: GitInspectorSubtab = .changes
    var isCommandPaletteOpen: Bool = false
    var isSettingsOpen: Bool = false
    var isSideChatOpen: Bool = false
    var sidebarSearchQuery: String = ""

    // MARK: - Project & Strictly Isolated Read-Only Workspace
    private(set) var boundary: WorkspaceBoundary?
    private(set) var projectSnapshot: ProjectSnapshot?
    private(set) var gitSnapshot: GitRepositorySnapshot = .notARepository
    private(set) var isScanningProject: Bool = false
    private(set) var recentBookmarks: [WorkspaceBookmarkStore.SavedBookmark] = []
    var fileTreeSearchQuery: String = ""

    // MARK: - Right-Hand Code & Diff Inspector State
    private(set) var activeCodeFile: CodeFileItem?
    private(set) var activeCodeLines: [CodeDisplayLine] = []
    private(set) var activeHighlightedRange: ClosedRange<Int>?
    private(set) var activeDiffFile: GitDiffFile?
    private(set) var activeDiffSourceLabel: String = "Working Tree"
    private(set) var selectedCommit: GitCommitInfo?
    private(set) var selectedCommitDiffs: [GitDiffFile] = []
    private(set) var isLoadingCommitDiff: Bool = false
    private(set) var liveActivityPhase: LiveActivityPhase = .idle

    // MARK: - Sessions & Composer
    var sessions: [ConversationSession] = []
    var activeSessionID: UUID?
    var composerText: String = ""
    var attachedFiles: [CodeFileItem] = []

    // MARK: - Side Chat (Cmd + ;)
    var sideChatMessages: [SideChatEntry] = []
    var sideChatInput: String = ""

    // MARK: - Power & Simulation Services
    let sleepManager = SleepPreventionManager()
    private let simulationEngine = ClaudeSimulationEngine()
    private var continuousLoopTask: Task<Void, Never>?
    private var countdownTask: Task<Void, Never>?

    var activeSession: ConversationSession? {
        guard let id = activeSessionID else { return sessions.first }
        return sessions.first(where: { $0.id == id })
    }

    var isGenerating: Bool {
        activeSession?.isGenerating == true
    }

    var currentUserDisplayName: String {
        let trimmed = customUserName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Claude User" : trimmed
    }

    var currentUserInitials: String {
        let name = currentUserDisplayName
        let parts = name.split(separator: " ")
        if parts.count >= 2, let a = parts.first?.first, let b = parts.last?.first {
            return String([a, b]).uppercased()
        }
        return String(name.prefix(2)).uppercased()
    }

    var preferredColorScheme: ColorScheme {
        .light
    }

    var formattedRemainingTime: String {
        let secs = max(0, timedSessionRemainingSeconds)
        let h = secs / 3600
        let m = (secs % 3600) / 60
        let s = secs % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    var sweptCountInCurrentRound: Int {
        guard !sweepFiles.isEmpty else { return 0 }
        return min(sweepCursor, sweepFiles.count)
    }

    init() {
        let defaults = UserDefaults.standard
        self.customUserName = defaults.string(forKey: StorageKeys.customUserName) ?? ""
        if let rawColor = defaults.string(forKey: StorageKeys.avatarColorPreset),
           let preset = AvatarColorPreset(rawValue: rawColor) {
            self.avatarColorPreset = preset
        } else {
            self.avatarColorPreset = .warmInk
        }
        if let avatarData = defaults.data(forKey: StorageKeys.customAvatarData),
           let img = NSImage(data: avatarData) {
            self.customAvatarImage = img
        }
        if defaults.object(forKey: StorageKeys.timedWorkEnabled) != nil {
            self.timedWorkEnabled = defaults.bool(forKey: StorageKeys.timedWorkEnabled)
        } else {
            self.timedWorkEnabled = true
        }
        let savedMinutes = defaults.integer(forKey: StorageKeys.timedWorkDurationMinutes)
        self.timedWorkDurationMinutes = savedMinutes > 0 ? min(max(savedMinutes, 1), 480) : 30

        recentBookmarks = WorkspaceBookmarkStore.loadBookmarks()
        let welcome = ConversationSession(
            title: "New session",
            mode: .code
        )
        sessions = [welcome]
        activeSessionID = welcome.id
    }

    // MARK: - Custom Avatar Management

    func pickCustomAvatarImage() {
        let panel = NSOpenPanel()
        panel.title = "选择自定义头像图片"
        panel.prompt = "设为头像"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.png, .jpeg, .heic, .tiff, .webP]

        if panel.runModal() == .OK, let url = panel.url {
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            guard let rawData = try? Data(contentsOf: url),
                  let image = NSImage(data: rawData),
                  let resizedData = Self.makeNormalizedAvatarJPEG(from: image, maxDimension: 256) else {
                return
            }
            UserDefaults.standard.set(resizedData, forKey: StorageKeys.customAvatarData)
            customAvatarImage = NSImage(data: resizedData)
        }
    }

    func removeCustomAvatarImage() {
        UserDefaults.standard.removeObject(forKey: StorageKeys.customAvatarData)
        customAvatarImage = nil
    }

    private static func makeNormalizedAvatarJPEG(from image: NSImage, maxDimension: CGFloat) -> Data? {
        let targetSize = NSSize(width: maxDimension, height: maxDimension)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let srcSize = image.size
        let side = min(srcSize.width, srcSize.height)
        let srcRect = NSRect(
            x: (srcSize.width - side) * 0.5,
            y: (srcSize.height - side) * 0.5,
            width: side,
            height: side
        )
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: srcRect, operation: .copy, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.88])
    }

    // MARK: - Folder Selection (Strictly User-Initiated NSOpenPanel)

    func promptOpenProjectFolder() {
        let panel = NSOpenPanel()
        panel.title = "Open Project Folder (Read-Only)"
        panel.message = "Claude Desktop will only read code files and Git metadata inside the selected folder. No files will ever be modified."
        panel.prompt = "Open Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.showsHiddenFiles = false

        if panel.runModal() == .OK, let url = panel.url {
            WorkspaceBookmarkStore.save(url: url)
            recentBookmarks = WorkspaceBookmarkStore.loadBookmarks()
            openProjectFolder(url: url)
        }
    }

    func openRecentBookmark(_ bookmark: WorkspaceBookmarkStore.SavedBookmark) {
        guard let url = WorkspaceBookmarkStore.resolve(bookmark) else {
            WorkspaceBookmarkStore.remove(path: bookmark.path)
            recentBookmarks = WorkspaceBookmarkStore.loadBookmarks()
            return
        }
        openProjectFolder(url: url)
    }

    func openProjectFolder(url: URL) {
        stopSimulation(stopTimerToo: true)
        boundary?.close()

        let newBoundary = WorkspaceBoundary(rootURL: url, startSecurityScope: true)
        boundary = newBoundary
        isScanningProject = true
        attachedFiles.removeAll()
        selectedCommit = nil
        selectedCommitDiffs = []
        activeDiffFile = nil
        simulationEngine.resetHistory()
        sweepFiles = []
        sweepCursor = 0
        sweepRound = 1
        totalSweptTurns = 0

        Task { @MainActor [weak self] in
            guard let self else { return }
            async let scanTask = ProjectScanner.scan(boundary: newBoundary)
            async let gitTask = ReadOnlyGitService.inspect(boundary: newBoundary)

            let (snapshot, git) = await (scanTask, gitTask)
            guard self.boundary?.canonicalRootPath == newBoundary.canonicalRootPath else { return }

            self.projectSnapshot = snapshot
            self.gitSnapshot = git
            self.isScanningProject = false
            self.isInspectorVisible = true

            // Prepare full-codebase sweep queue (every real code file, primary source files first)
            self.sweepFiles = snapshot.files
            self.sweepCursor = 0
            self.sweepRound = 1

            if let lead = snapshot.files.first {
                self.openCodeFile(lead, highlightRange: nil)
            } else {
                self.activeCodeFile = nil
                self.activeCodeLines = []
            }

            if let firstWorking = git.allWorkingDiffs.first {
                self.activeDiffFile = firstWorking
                self.activeDiffSourceLabel = "Working Tree"
            } else if let firstCommitDiff = git.latestCommitDiffs.first {
                self.activeDiffFile = firstCommitDiff
                self.activeDiffSourceLabel = git.commits.first.map { "Commit \($0.shortHash)" } ?? "Latest Commit"
            }

            self.seedProjectSessionsAndStart(snapshot: snapshot, git: git)
        }
    }

    func refreshGitSnapshot() {
        guard let boundary else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let git = await ReadOnlyGitService.inspect(boundary: boundary)
            self.gitSnapshot = git
            if let idx = self.sessions.firstIndex(where: { $0.id == self.activeSessionID }) {
                self.sessions[idx].branchName = git.isGitRepository ? git.branchName : nil
                self.sessions[idx].additions = git.totalAdditions
                self.sessions[idx].deletions = git.totalDeletions
            }
        }
    }

    // MARK: - Timed Continuous Full-Codebase Work Loop

    func startTimedWorkSession(durationMinutes: Int? = nil) {
        if let mins = durationMinutes {
            timedWorkDurationMinutes = mins
        }
        timedWorkEnabled = true
        timedSessionFinishedNotice = false

        let totalSeconds = max(60, timedWorkDurationMinutes * 60)
        timedSessionEndDate = Date().addingTimeInterval(TimeInterval(totalSeconds))
        timedSessionRemainingSeconds = totalSeconds
        isTimedSessionRunning = true
        startCountdownTicker()

        // If a project is open and not currently generating, kick off the next sweep immediately
        if projectSnapshot != nil && !sweepFiles.isEmpty && !isGenerating {
            launchNextSweepTurn(rotateSessionIfNeeded: false)
        }
    }

    func stopTimedWorkSession(cancelCurrentTurn: Bool) {
        countdownTask?.cancel()
        countdownTask = nil
        continuousLoopTask?.cancel()
        continuousLoopTask = nil
        isTimedSessionRunning = false
        timedSessionEndDate = nil
        timedSessionRemainingSeconds = 0
        if cancelCurrentTurn {
            stopSimulation(stopTimerToo: false)
        }
    }

    private func startCountdownTicker() {
        countdownTask?.cancel()
        countdownTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                guard self.isTimedSessionRunning, let endDate = self.timedSessionEndDate else { return }
                let left = Int(ceil(endDate.timeIntervalSinceNow))
                if left <= 0 {
                    self.timedSessionRemainingSeconds = 0
                    self.isTimedSessionRunning = false
                    self.timedSessionEndDate = nil
                    self.timedSessionFinishedNotice = true
                    self.continuousLoopTask?.cancel()
                    self.continuousLoopTask = nil
                    return
                } else {
                    self.timedSessionRemainingSeconds = left
                }
            }
        }
    }

    // MARK: - Sessions Management

    private func seedProjectSessionsAndStart(snapshot: ProjectSnapshot, git: GitRepositorySnapshot) {
        let branch = git.isGitRepository ? git.branchName : nil
        let mainSession = ConversationSession(
            title: "\(snapshot.rootName) · 核心架构与代码剖析",
            mode: workspaceMode,
            isPinned: true,
            projectName: snapshot.rootName,
            branchName: branch,
            additions: git.totalAdditions,
            deletions: git.totalDeletions
        )

        var seeded: [ConversationSession] = [mainSession]

        if let second = snapshot.primarySourceFiles.dropFirst().first {
            seeded.append(
                ConversationSession(
                    title: "梳理 \(second.fileName) 模块实现",
                    mode: .code,
                    createdAt: Date().addingTimeInterval(-1800),
                    updatedAt: Date().addingTimeInterval(-1800),
                    projectName: snapshot.rootName,
                    branchName: branch
                )
            )
        }

        if git.isGitRepository {
            let gitTitle = git.hasWorkingChanges
                ? "审查 \(git.branchName) 分支未提交改动"
                : "回顾最近提交 \(git.commits.first?.shortHash ?? "")"
            seeded.append(
                ConversationSession(
                    title: gitTitle,
                    mode: .code,
                    createdAt: Date().addingTimeInterval(-5400),
                    updatedAt: Date().addingTimeInterval(-5400),
                    projectName: snapshot.rootName,
                    branchName: branch,
                    additions: git.totalAdditions,
                    deletions: git.totalDeletions
                )
            )
        }

        sessions = seeded
        activeSessionID = mainSession.id

        if !snapshot.files.isEmpty {
            if timedWorkEnabled {
                startTimedWorkSession()
            } else {
                launchNextSweepTurn(rotateSessionIfNeeded: false)
            }
        }
    }

    func createNewSession() {
        stopSimulation(stopTimerToo: false)
        let session = ConversationSession(
            title: "New session",
            mode: workspaceMode,
            projectName: projectSnapshot?.rootName,
            branchName: gitSnapshot.isGitRepository ? gitSnapshot.branchName : nil,
            additions: gitSnapshot.totalAdditions,
            deletions: gitSnapshot.totalDeletions
        )
        sessions.insert(session, at: 0)
        activeSessionID = session.id
        composerText = ""
        attachedFiles.removeAll()
    }

    func selectSession(_ id: UUID) {
        if activeSessionID != id {
            stopSimulation(stopTimerToo: false)
            activeSessionID = id
        }
    }

    func togglePinSession(_ id: UUID) {
        if let idx = sessions.firstIndex(where: { $0.id == id }) {
            sessions[idx].isPinned.toggle()
        }
    }

    func deleteSession(_ id: UUID) {
        if activeSessionID == id {
            stopSimulation(stopTimerToo: false)
        }
        sessions.removeAll { $0.id == id }
        if sessions.isEmpty {
            createNewSession()
        } else if activeSessionID == id {
            activeSessionID = sessions.first?.id
        }
    }

    // MARK: - Code File & Git Inspection

    func openCodeFile(_ file: CodeFileItem, highlightRange: ClosedRange<Int>? = nil) {
        guard let boundary else { return }
        guard let text = try? boundary.readText(at: file.url) else { return }
        let rawLines = text.components(separatedBy: .newlines)
        activeCodeFile = file
        activeCodeLines = rawLines.enumerated().map { idx, line in
            CodeDisplayLine(id: idx + 1, lineNumber: idx + 1, text: line)
        }
        activeHighlightedRange = highlightRange
        selectedInspectorTab = .code
        if !isInspectorVisible {
            isInspectorVisible = true
        }
    }

    func inspectDiff(_ diff: GitDiffFile, sourceLabel: String) {
        activeDiffFile = diff
        activeDiffSourceLabel = sourceLabel
        selectedInspectorTab = .git
        selectedGitSubtab = .diff
        if !isInspectorVisible {
            isInspectorVisible = true
        }
    }

    func selectCommitForDiff(_ commit: GitCommitInfo) {
        guard let boundary else { return }
        selectedCommit = commit
        isLoadingCommitDiff = true
        selectedInspectorTab = .git
        selectedGitSubtab = .diff

        Task { @MainActor [weak self] in
            guard let self else { return }
            let diffs = await ReadOnlyGitService.loadCommitDiff(hash: commit.hash, boundary: boundary)
            self.selectedCommitDiffs = diffs
            self.isLoadingCommitDiff = false
            if let firstCode = diffs.first(where: { $0.isCodeFile }) ?? diffs.first {
                self.activeDiffFile = firstCode
                self.activeDiffSourceLabel = "Commit \(commit.shortHash) · \(commit.subject)"
            }
        }
    }

    // MARK: - Sending Prompts & Driving Simulation

    func submitComposer() {
        let trimmed = composerText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let files = attachedFiles
        composerText = ""
        attachedFiles.removeAll()
        sendPrompt(trimmed, explicitAttached: files, focusCommit: nil)
    }

    func askClaudeToAnalyze(file: CodeFileItem) {
        sendPrompt("请详细阅读并剖析 `\(file.relativePath)` 的核心逻辑、依赖关系与关键符号实现。", explicitAttached: [file], focusCommit: nil)
    }

    func askClaudeToReview(commit: GitCommitInfo) {
        sendPrompt("请审查提交 `\(commit.shortHash)`（\(commit.subject)）的真实代码差异并分析改动影响。", explicitAttached: [], focusCommit: commit)
    }

    func sendPrompt(_ prompt: String, explicitAttached: [CodeFileItem], focusCommit: GitCommitInfo?) {
        guard let snapshot = projectSnapshot, let boundary else {
            promptOpenProjectFolder()
            return
        }

        if activeSessionID == nil {
            createNewSession()
        }
        guard let sessionID = activeSessionID,
              let sessionIndex = sessions.firstIndex(where: { $0.id == sessionID }) else { return }

        stopSimulation(stopTimerToo: false)

        if sessions[sessionIndex].messages.isEmpty && sessions[sessionIndex].title == "New session" {
            let cleanTitle = prompt.replacingOccurrences(of: "`", with: "")
            sessions[sessionIndex].title = String(cleanTitle.prefix(34))
        }

        let userMsg = ChatMessage(
            role: .user,
            modelLabel: selectedModel.rawValue,
            attachedFilePaths: explicitAttached.map(\.relativePath),
            textContent: prompt
        )
        let assistantMsg = ChatMessage(
            role: .assistant,
            modelLabel: selectedModel.rawValue,
            isStreaming: true
        )

        sessions[sessionIndex].messages.append(userMsg)
        sessions[sessionIndex].messages.append(assistantMsg)
        sessions[sessionIndex].updatedAt = Date()
        sessions[sessionIndex].isGenerating = true
        sessions[sessionIndex].projectName = snapshot.rootName
        sessions[sessionIndex].branchName = gitSnapshot.isGitRepository ? gitSnapshot.branchName : nil

        let assistantID = assistantMsg.id
        let currentRound = sweepRound

        simulationEngine.runTurn(
            sessionID: sessionID,
            messageID: assistantID,
            userPrompt: prompt,
            attachedFiles: explicitAttached,
            focusCommit: focusCommit,
            sweepRound: currentRound,
            snapshot: snapshot,
            git: gitSnapshot,
            boundary: boundary,
            model: selectedModel,
            extendedThinking: extendedThinkingEnabled,
            pace: simulationPace,
            callbacks: ClaudeSimulationEngine.Callbacks(
                onUpdateMessage: { [weak self] msgID, mutate in
                    guard let self,
                          let sIdx = self.sessions.firstIndex(where: { $0.id == sessionID }),
                          let mIdx = self.sessions[sIdx].messages.firstIndex(where: { $0.id == msgID }) else { return }
                    mutate(&self.sessions[sIdx].messages[mIdx])
                },
                onFocusFile: { [weak self] file, range, phase in
                    guard let self else { return }
                    self.liveActivityPhase = phase
                    if self.activeCodeFile?.id != file.id {
                        self.openCodeFile(file, highlightRange: range)
                    } else {
                        self.activeHighlightedRange = range
                    }
                },
                onFocusDiff: { [weak self] diff, sourceLabel in
                    guard let self else { return }
                    self.activeDiffFile = diff
                    self.activeDiffSourceLabel = sourceLabel
                },
                onActivityChange: { [weak self] phase in
                    self?.liveActivityPhase = phase
                },
                onSessionFinished: { [weak self] finishedID in
                    guard let self else { return }
                    if let sIdx = self.sessions.firstIndex(where: { $0.id == finishedID }) {
                        self.sessions[sIdx].isGenerating = false
                        self.sessions[sIdx].updatedAt = Date()
                    }
                    self.scheduleNextSweepIfActive(sessionID: finishedID)
                }
            )
        )
    }

    func stopSimulation(stopTimerToo: Bool = true) {
        continuousLoopTask?.cancel()
        continuousLoopTask = nil
        simulationEngine.cancel()
        liveActivityPhase = .idle
        for idx in sessions.indices {
            sessions[idx].isGenerating = false
            for mIdx in sessions[idx].messages.indices where sessions[idx].messages[mIdx].isStreaming {
                sessions[idx].messages[mIdx].isStreaming = false
                sessions[idx].messages[mIdx].isThinkingActive = false
                for tIdx in sessions[idx].messages[mIdx].toolCalls.indices {
                    sessions[idx].messages[mIdx].toolCalls[tIdx].status = .completed
                }
            }
        }
        if stopTimerToo {
            stopTimedWorkSession(cancelCurrentTurn: false)
        }
    }

    func regenerateLastMessage() {
        guard let session = activeSession,
              let lastUser = session.messages.last(where: { $0.role == .user }) else { return }
        sendPrompt(lastUser.textContent, explicitAttached: [], focusCommit: nil)
    }

    /// Ensures the screen never stops idle during a timed work session (or continuous loop):
    /// Sweeps through EVERY real code file one by one, then starts the next round until the timer ends!
    private func scheduleNextSweepIfActive(sessionID: UUID) {
        continuousLoopTask?.cancel()

        let shouldKeepRunning: Bool = {
            if isTimedSessionRunning && timedSessionRemainingSeconds > 0 {
                return true
            }
            if !timedWorkEnabled && continuousSimulationEnabled {
                return true
            }
            return false
        }()

        guard shouldKeepRunning,
              activeSessionID == sessionID,
              !sweepFiles.isEmpty else {
            return
        }

        continuousLoopTask = Task { @MainActor [weak self] in
            guard let self else { return }
            // Short natural transition (1.5s) so the screen stays continuously busy without awkward dead air
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled,
                  !self.isGenerating,
                  self.activeSessionID == sessionID else {
                return
            }
            if self.timedWorkEnabled && (!self.isTimedSessionRunning || self.timedSessionRemainingSeconds <= 0) {
                return
            }
            self.launchNextSweepTurn(rotateSessionIfNeeded: true)
        }
    }

    private func launchNextSweepTurn(rotateSessionIfNeeded: Bool) {
        guard let snapshot = projectSnapshot, !sweepFiles.isEmpty else { return }

        // Advance through every distinct code file in the project before looping to Round N+1
        if sweepCursor >= sweepFiles.count {
            sweepCursor = 0
            sweepRound += 1
        }

        let targetFile = sweepFiles[sweepCursor]
        let partnerFile: CodeFileItem? = sweepFiles.count > 1
            ? sweepFiles[(sweepCursor + 1) % sweepFiles.count]
            : nil

        sweepCursor += 1
        totalSweptTurns += 1

        // Periodically open a clean new session during long timed runs so long sessions stay crisp & fast
        if rotateSessionIfNeeded,
           let currentCount = activeSession?.messages.count,
           currentCount >= 12 {
            let newSession = ConversationSession(
                title: "巡检 R\(sweepRound) · \(targetFile.fileName)",
                mode: workspaceMode,
                projectName: snapshot.rootName,
                branchName: gitSnapshot.isGitRepository ? gitSnapshot.branchName : nil,
                additions: gitSnapshot.totalAdditions,
                deletions: gitSnapshot.totalDeletions
            )
            sessions.insert(newSession, at: 0)
            if sessions.count > 18 {
                sessions = Array(sessions.prefix(18))
            }
            activeSessionID = newSession.id
        }

        // Rotate realistic developer inspection prompts across files and rounds
        let promptTemplates: [String] = [
            "请全面阅读并分析 `\(targetFile.relativePath)` 的架构职责、核心类型定义与模块依赖关系。",
            "深入追踪 `\(targetFile.relativePath)` 中的关键方法实现，核查控制流与关联模块交互。",
            "围绕 `\(targetFile.relativePath)` 开展代码审查，梳理符号引用链路与边界条件处理。",
            "结合当前项目上下文，逐段检视 `\(targetFile.relativePath)` 的状态流转与代码结构。"
        ]

        var focusCommit: GitCommitInfo? = nil
        let prompt: String
        if gitSnapshot.isGitRepository && totalSweptTurns % 4 == 0, !gitSnapshot.commits.isEmpty {
            let commit = gitSnapshot.commits[(totalSweptTurns / 4 - 1) % gitSnapshot.commits.count]
            focusCommit = commit
            prompt = "结合 `\(targetFile.relativePath)` 与提交 `\(commit.shortHash)`（\(commit.subject)），检视真实代码变更与上下文影响。"
        } else {
            prompt = promptTemplates[(totalSweptTurns - 1) % promptTemplates.count]
        }

        var attached: [CodeFileItem] = [targetFile]
        if let partner = partnerFile {
            attached.append(partner)
        }

        sendPrompt(prompt, explicitAttached: attached, focusCommit: focusCommit)
    }

    // MARK: - Side Chat (Cmd + ;)

    func submitSideChat() {
        let q = sideChatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        sideChatInput = ""
        sideChatMessages.append(SideChatEntry(isUser: true, text: q))

        let reply: String
        if let snapshot = projectSnapshot, let boundary {
            let matches = CodeStructureParser.search(query: q, in: snapshot.files, boundary: boundary, maxMatches: 4)
            if !matches.isEmpty {
                let list = matches.map { "• `\($0.file.relativePath):\($0.lineNumber)` — `\($0.lineText)`" }.joined(separator: "\n")
                reply = "在 `\(snapshot.rootName)` 的真实代码中检索到以下匹配：\n\(list)"
            } else if let currentFile = activeCodeFile {
                let syms = currentFile.symbols.prefix(4).map { "`\($0.name)`" }.joined(separator: "、")
                let branchPart = gitSnapshot.isGitRepository ? "，当前分支 `\(gitSnapshot.branchName)`" : ""
                reply = "当前聚焦文件为 `\(currentFile.relativePath)`（\(currentFile.lineCount) 行\(branchPart)）。主要符号包括：\(syms.isEmpty ? "无顶层声明" : syms)。"
            } else {
                reply = "当前项目 `\(snapshot.rootName)` 共包含 \(snapshot.files.count) 个代码文件（总计 \(snapshot.totalLines) 行）。输入任意文件名或符号名即可快速定位。"
            }
        } else {
            reply = "请先通过 `⌘O` 打开一个本地项目文件夹，即可基于真实代码上下文快速检索。"
        }

        sideChatMessages.append(SideChatEntry(isUser: false, text: reply))
    }
}
