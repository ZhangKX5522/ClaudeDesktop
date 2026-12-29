import Foundation

enum WorkspaceMode: String, CaseIterable, Identifiable, Sendable {
    case chat = "Chat"
    case cowork = "Cowork"
    case code = "Code"

    var id: String { rawValue }
}

enum InspectorTab: String, CaseIterable, Identifiable, Sendable {
    case code = "Code"
    case files = "Files"
    case git = "Git"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .files: return "folder"
        case .git: return "arrow.triangle.branch"
        }
    }
}

enum GitInspectorSubtab: String, CaseIterable, Identifiable, Sendable {
    case changes = "Changes"
    case diff = "Diff"
    case commits = "History"
    case branches = "Branches"

    var id: String { rawValue }
}

/// Latest 2026 Anthropic Claude model lineup.
enum ClaudeModelChoice: String, CaseIterable, Identifiable, Sendable {
    case opus56 = "Claude Opus 5.6"
    case sonnet56 = "Claude Sonnet 5.6"
    case haiku55 = "Claude Haiku 5.5"
    case fable52 = "Claude Fable 5.2"

    var id: String { rawValue }

    var shortName: String {
        switch self {
        case .opus56: return "Opus 5.6"
        case .sonnet56: return "Sonnet 5.6"
        case .haiku55: return "Haiku 5.5"
        case .fable52: return "Fable 5.2"
        }
    }

    var tagline: String {
        switch self {
        case .opus56: return "旗舰代码与深度架构分析"
        case .sonnet56: return "均衡智能与日常工程开发"
        case .haiku55: return "轻量快速响应与即时检索"
        case .fable52: return "长程深度推理与复杂系统推演"
        }
    }

    /// Deliberate cadence factor per model tier (stronger reasoning models stream more thoughtfully).
    var cadenceFactor: Double {
        switch self {
        case .fable52: return 1.28
        case .opus56: return 1.15
        case .sonnet56: return 0.95
        case .haiku55: return 0.72
        }
    }
}

enum ChatFontStyle: String, CaseIterable, Identifiable, Sendable {
    case editorialSerif = "Anthropic Serif"
    case humanistSans = "Anthropic Sans"

    var id: String { rawValue }
}

enum SimulationPace: String, CaseIterable, Identifiable, Sendable {
    case deliberate = "沉思慢速"
    case natural = "强模型标准"
    case brisk = "较快"

    var id: String { rawValue }

    var multiplier: Double {
        switch self {
        case .deliberate: return 1.38
        case .natural: return 1.0
        case .brisk: return 0.65
        }
    }
}

enum AvatarColorPreset: String, CaseIterable, Identifiable, Sendable {
    case warmInk = "#141413"
    case claudeCoral = "#D97757"
    case sageTeal = "#3A8F7E"
    case warmUmber = "#8C6239"
    case editorialPlum = "#6B4E71"
    case slateBlue = "#3C5E7A"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .warmInk: return "墨黑"
        case .claudeCoral: return "珊瑚"
        case .sageTeal: return "松绿"
        case .warmUmber: return "暖棕"
        case .editorialPlum: return "梅紫"
        case .slateBlue: return "靛蓝"
        }
    }
}

struct CodeDisplayLine: Identifiable, Hashable, Sendable {
    let id: Int // 1-based line number
    let lineNumber: Int
    let text: String
}

enum ToolCallKind: String, Sendable {
    case glob = "Glob"
    case search = "Search"
    case read = "Read"
    case editDiff = "Edit"
    case editBuffer = "Inspect Edit"
    case gitStatus = "Git Status"
    case gitLog = "Git Log"

    var badgeLabel: String {
        switch self {
        case .glob: return "List"
        case .search: return "Search"
        case .read: return "Read"
        case .editDiff: return "Edit"
        case .editBuffer: return "Edit"
        case .gitStatus: return "Git"
        case .gitLog: return "Git"
        }
    }

    var sfSymbol: String {
        switch self {
        case .glob: return "folder.badge.gearshape"
        case .search: return "magnifyingglass"
        case .read: return "doc.text"
        case .editDiff, .editBuffer: return "pencil.line"
        case .gitStatus, .gitLog: return "arrow.triangle.branch"
        }
    }
}

enum ToolCallStatus: Sendable {
    case running
    case completed
}

struct ToolCallBlock: Identifiable, Sendable {
    let id: UUID
    let kind: ToolCallKind
    var title: String
    var subtitle: String
    var filePath: String?
    var language: CodeLanguage?
    var lineRange: ClosedRange<Int>?
    var status: ToolCallStatus
    var isExpanded: Bool
    var plainLines: [String]
    var codeLines: [CodeDisplayLine]
    var diffFile: GitDiffFile?
    var diffSourceLabel: String?
    var streamedLineCount: Int
    var additions: Int
    var deletions: Int

    init(
        id: UUID = UUID(),
        kind: ToolCallKind,
        title: String,
        subtitle: String = "",
        filePath: String? = nil,
        language: CodeLanguage? = nil,
        lineRange: ClosedRange<Int>? = nil,
        status: ToolCallStatus = .running,
        isExpanded: Bool = true,
        plainLines: [String] = [],
        codeLines: [CodeDisplayLine] = [],
        diffFile: GitDiffFile? = nil,
        diffSourceLabel: String? = nil,
        streamedLineCount: Int = 0,
        additions: Int = 0,
        deletions: Int = 0
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.filePath = filePath
        self.language = language
        self.lineRange = lineRange
        self.status = status
        self.isExpanded = isExpanded
        self.plainLines = plainLines
        self.codeLines = codeLines
        self.diffFile = diffFile
        self.diffSourceLabel = diffSourceLabel
        self.streamedLineCount = streamedLineCount
        self.additions = additions
        self.deletions = deletions
    }
}

enum MessageRole: Sendable {
    case user
    case assistant
}

enum MessageFeedback: Sendable {
    case thumbsUp
    case thumbsDown
}

struct ChatMessage: Identifiable, Sendable {
    let id: UUID
    let role: MessageRole
    let timestamp: Date
    var modelLabel: String
    var attachedFilePaths: [String]
    var thinkingText: String
    var thinkingDurationSeconds: Double?
    var isThinkingActive: Bool
    var isThinkingExpanded: Bool
    var toolCalls: [ToolCallBlock]
    var textContent: String
    var isStreaming: Bool
    var feedback: MessageFeedback?

    init(
        id: UUID = UUID(),
        role: MessageRole,
        timestamp: Date = Date(),
        modelLabel: String = ClaudeModelChoice.opus56.rawValue,
        attachedFilePaths: [String] = [],
        thinkingText: String = "",
        thinkingDurationSeconds: Double? = nil,
        isThinkingActive: Bool = false,
        isThinkingExpanded: Bool = false,
        toolCalls: [ToolCallBlock] = [],
        textContent: String = "",
        isStreaming: Bool = false,
        feedback: MessageFeedback? = nil
    ) {
        self.id = id
        self.role = role
        self.timestamp = timestamp
        self.modelLabel = modelLabel
        self.attachedFilePaths = attachedFilePaths
        self.thinkingText = thinkingText
        self.thinkingDurationSeconds = thinkingDurationSeconds
        self.isThinkingActive = isThinkingActive
        self.isThinkingExpanded = isThinkingExpanded
        self.toolCalls = toolCalls
        self.textContent = textContent
        self.isStreaming = isStreaming
        self.feedback = feedback
    }
}

struct ConversationSession: Identifiable, Sendable {
    let id: UUID
    var title: String
    var mode: WorkspaceMode
    let createdAt: Date
    var updatedAt: Date
    var isPinned: Bool
    var projectName: String?
    var branchName: String?
    var additions: Int
    var deletions: Int
    var messages: [ChatMessage]
    var isGenerating: Bool

    init(
        id: UUID = UUID(),
        title: String,
        mode: WorkspaceMode = .code,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        projectName: String? = nil,
        branchName: String? = nil,
        additions: Int = 0,
        deletions: Int = 0,
        messages: [ChatMessage] = [],
        isGenerating: Bool = false
    ) {
        self.id = id
        self.title = title
        self.mode = mode
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.projectName = projectName
        self.branchName = branchName
        self.additions = additions
        self.deletions = deletions
        self.messages = messages
        self.isGenerating = isGenerating
    }
}

struct SideChatEntry: Identifiable, Sendable {
    let id: UUID
    let isUser: Bool
    let text: String
    let timestamp: Date

    init(id: UUID = UUID(), isUser: Bool, text: String, timestamp: Date = Date()) {
        self.id = id
        self.isUser = isUser
        self.text = text
        self.timestamp = timestamp
    }
}

enum LiveActivityPhase: Equatable, Sendable {
    case idle
    case thinking(String)
    case reading(filePath: String, range: ClosedRange<Int>)
    case searching(query: String)
    case editingPreview(filePath: String, activeLine: Int)
    case inspectingGit(command: String)
    case writingResponse
}
