import Foundation

enum SymbolKind: String, Sendable, Hashable, Codable {
    case `struct` = "struct"
    case `class` = "class"
    case `enum` = "enum"
    case `protocol` = "protocol"
    case `actor` = "actor"
    case `extension` = "extension"
    case function = "func"
    case interface = "interface"
    case typeAlias = "type"
    case trait = "trait"
    case component = "component"

    var badge: String {
        switch self {
        case .struct: return "S"
        case .class: return "C"
        case .enum: return "E"
        case .protocol, .interface, .trait: return "P"
        case .actor: return "A"
        case .extension: return "+"
        case .function: return "ƒ"
        case .typeAlias: return "T"
        case .component: return "◈"
        }
    }
}

struct CodeSymbol: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let kind: SymbolKind
    let lineNumber: Int
    let endLineNumber: Int
    let signature: String

    init(name: String, kind: SymbolKind, lineNumber: Int, endLineNumber: Int, signature: String) {
        self.id = "\(kind.rawValue):\(name):\(lineNumber)"
        self.name = name
        self.kind = kind
        self.lineNumber = lineNumber
        self.endLineNumber = max(lineNumber, endLineNumber)
        self.signature = signature
    }
}

struct CodeFileItem: Identifiable, Hashable, Sendable {
    let id: String // relativePath
    let url: URL
    let relativePath: String
    let fileName: String
    let directoryPath: String
    let language: CodeLanguage
    let lineCount: Int
    let byteSize: Int
    let imports: [String]
    let symbols: [CodeSymbol]

    var isPrimarySource: Bool { language.isPrimarySource }

    var formattedSize: String {
        if byteSize < 1024 {
            return "\(byteSize) B"
        }
        let kb = Double(byteSize) / 1024.0
        return String(format: "%.1f KB", kb)
    }
}

struct FileTreeNode: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let relativePath: String
    let isDirectory: Bool
    var fileItem: CodeFileItem?
    var children: [FileTreeNode]
}

struct CodeSearchMatch: Identifiable, Hashable, Sendable {
    let id: String
    let file: CodeFileItem
    let lineNumber: Int
    let lineText: String
}

struct ProjectSnapshot: Sendable {
    let rootName: String
    let rootPath: String
    let files: [CodeFileItem]
    let tree: [FileTreeNode]
    let totalLines: Int
    let totalBytes: Int
    let languageBreakdown: [(language: CodeLanguage, fileCount: Int, lineCount: Int)]
    let excludedDocCount: Int
    let scannedAt: Date

    var primaryLanguage: CodeLanguage? {
        languageBreakdown.first(where: { $0.language.isPrimarySource })?.language ?? languageBreakdown.first?.language
    }

    var primarySourceFiles: [CodeFileItem] {
        files.filter { $0.isPrimarySource }
    }

    func file(matchingRelativePath path: String) -> CodeFileItem? {
        files.first { $0.relativePath == path }
    }
}
