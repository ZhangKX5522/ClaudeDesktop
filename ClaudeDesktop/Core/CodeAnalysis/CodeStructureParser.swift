import Foundation

enum CodeStructureParser {
    struct ParsedMetadata: Sendable {
        let lineCount: Int
        let imports: [String]
        let symbols: [CodeSymbol]
    }

    private struct PatternRule {
        let regex: NSRegularExpression
        let kind: SymbolKind
        let nameGroup: Int
    }

    private static func makeRegex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static let swiftRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open|final|indirect|nonisolated|@MainActor)\s+)*struct\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .struct, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open|final|@MainActor)\s+)*class\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .class, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open|indirect)\s+)*enum\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .enum, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open)\s+)*protocol\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .protocol, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open)\s+)*actor\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .actor, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal|open|static|class|override|mutating|nonmutating|@MainActor)\s+)*func\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .function, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:(?:public|private|fileprivate|internal)\s+)*extension\s+([A-Za-z_][A-Za-z0-9_\.]*)"#), kind: .extension, nameGroup: 1)
    ]

    private static let tsJsRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*(?:export\s+)?(?:default\s+)?(?:abstract\s+)?class\s+([A-Za-z_$][A-Za-z0-9_$]*)"#), kind: .class, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:export\s+)?interface\s+([A-Za-z_$][A-Za-z0-9_$]*)"#), kind: .interface, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:export\s+)?type\s+([A-Za-z_$][A-Za-z0-9_$]*)\s*="#), kind: .typeAlias, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s+([A-Za-z_$][A-Za-z0-9_$]*)"#), kind: .function, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:export\s+)?const\s+([A-Z][A-Za-z0-9_$]*)\s*(?::[^=]+)?=\s*(?:async\s*)?\("#), kind: .component, nameGroup: 1)
    ]

    private static let pythonRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*class\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .class, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:async\s+)?def\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .function, nameGroup: 1)
    ]

    private static let goRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*type\s+([A-Za-z_][A-Za-z0-9_]*)\s+struct\b"#), kind: .struct, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*type\s+([A-Za-z_][A-Za-z0-9_]*)\s+interface\b"#), kind: .interface, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*func\s+(?:\([^)]+\)\s*)?([A-Za-z_][A-Za-z0-9_]*)"#), kind: .function, nameGroup: 1)
    ]

    private static let rustRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*(?:pub(?:\([^)]+\))?\s+)?struct\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .struct, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:pub(?:\([^)]+\))?\s+)?enum\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .enum, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:pub(?:\([^)]+\))?\s+)?trait\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .trait, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:pub(?:\([^)]+\))?\s+)?(?:async\s+)?fn\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .function, nameGroup: 1)
    ]

    private static let cFamilyRules: [PatternRule] = [
        PatternRule(regex: makeRegex(#"^\s*(?:public|private|protected|internal|final|abstract|static|\s)*class\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .class, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:typedef\s+)?struct\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .struct, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*@interface\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .interface, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*@implementation\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .class, nameGroup: 1),
        PatternRule(regex: makeRegex(#"^\s*(?:public|private|protected|internal|override|suspend|fun|static|\s)*fun\s+([A-Za-z_][A-Za-z0-9_]*)"#), kind: .function, nameGroup: 1)
    ]

    private static let importRegex = makeRegex(#"^\s*(?:import\s+|from\s+\S+\s+import\s+|#include\s+|#import\s+|use\s+|require\s*\()(.+)"#)

    static func parse(content: String, language: CodeLanguage) -> ParsedMetadata {
        let lines = content.components(separatedBy: .newlines)
        let lineCount = lines.count
        var imports: [String] = []
        var rawSymbols: [(name: String, kind: SymbolKind, line: Int, signature: String)] = []

        let rules = rulesFor(language: language)

        for (idx, line) in lines.enumerated() {
            let lineNum = idx + 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("//") || trimmed.hasPrefix("/*") || trimmed.hasPrefix("*") {
                continue
            }

            let nsRange = NSRange(line.startIndex..<line.endIndex, in: line)

            if imports.count < 24, let match = importRegex.firstMatch(in: line, options: [], range: nsRange) {
                let rawImport = trimmed.replacingOccurrences(of: ";", with: "")
                if rawImport.count <= 96 && !imports.contains(rawImport) {
                    imports.append(rawImport)
                }
                _ = match
            }

            guard rawSymbols.count < 80 else { continue }
            for rule in rules {
                if let match = rule.regex.firstMatch(in: line, options: [], range: nsRange),
                   let range = Range(match.range(at: rule.nameGroup), in: line) {
                    let name = String(line[range])
                    let sig = String(trimmed.prefix(110))
                    rawSymbols.append((name, rule.kind, lineNum, sig))
                    break
                }
            }
        }

        // Compute realistic end-line ranges using brace / indentation matching on actual file lines
        let symbols: [CodeSymbol] = rawSymbols.enumerated().map { idx, sym in
            let endLine = estimateBlockEnd(
                lines: lines,
                startLineIndex: sym.line - 1,
                language: language,
                nextSymbolLine: idx + 1 < rawSymbols.count ? rawSymbols[idx + 1].line : lineCount
            )
            return CodeSymbol(
                name: sym.name,
                kind: sym.kind,
                lineNumber: sym.line,
                endLineNumber: endLine,
                signature: sym.signature
            )
        }

        return ParsedMetadata(lineCount: lineCount, imports: imports, symbols: symbols)
    }

    private static func rulesFor(language: CodeLanguage) -> [PatternRule] {
        switch language {
        case .swift: return swiftRules
        case .typescript, .javascript, .vue, .svelte: return tsJsRules
        case .python: return pythonRules
        case .go: return goRules
        case .rust: return rustRules
        default: return cFamilyRules
        }
    }

    private static func estimateBlockEnd(
        lines: [String],
        startLineIndex: Int,
        language: CodeLanguage,
        nextSymbolLine: Int
    ) -> Int {
        guard startLineIndex >= 0 && startLineIndex < lines.count else {
            return startLineIndex + 1
        }
        let maxScan = min(lines.count - 1, startLineIndex + 140)

        if language == .python {
            let baseIndent = lines[startLineIndex].prefix(while: { $0 == " " || $0 == "\t" }).count
            var lastNonEmpty = startLineIndex
            for i in (startLineIndex + 1)...maxScan {
                let l = lines[i]
                let trimmed = l.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty { continue }
                let indent = l.prefix(while: { $0 == " " || $0 == "\t" }).count
                if indent <= baseIndent {
                    return lastNonEmpty + 1
                }
                lastNonEmpty = i
            }
            return lastNonEmpty + 1
        }

        // Brace-balanced scan
        var depth = 0
        var sawOpenBrace = false
        for i in startLineIndex...maxScan {
            for ch in lines[i] {
                if ch == "{" {
                    depth += 1
                    sawOpenBrace = true
                } else if ch == "}" {
                    depth -= 1
                    if sawOpenBrace && depth <= 0 {
                        return i + 1
                    }
                }
            }
        }
        return min(lines.count, max(startLineIndex + 1, min(nextSymbolLine - 1, startLineIndex + 36)))
    }

    /// Searches strictly inside the validated `WorkspaceBoundary` for verbatim occurrences of `query`.
    static func search(
        query: String,
        in files: [CodeFileItem],
        boundary: WorkspaceBoundary,
        maxMatches: Int = 18
    ) -> [CodeSearchMatch] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        let lowerNeedle = needle.lowercased()

        var results: [CodeSearchMatch] = []
        for file in files {
            guard results.count < maxMatches else { break }
            guard let text = try? boundary.readText(at: file.url) else { continue }
            let lines = text.components(separatedBy: .newlines)
            for (idx, line) in lines.enumerated() {
                if line.lowercased().contains(lowerNeedle) {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    results.append(
                        CodeSearchMatch(
                            id: "\(file.relativePath):\(idx + 1)",
                            file: file,
                            lineNumber: idx + 1,
                            lineText: String(trimmed.prefix(140))
                        )
                    )
                    if results.count >= maxMatches { break }
                }
            }
        }
        return results
    }
}

/// Scans a user-selected directory strictly through `WorkspaceBoundary`, keeping only real code files.
enum ProjectScanner {
    static func scan(boundary: WorkspaceBoundary, maxFiles: Int = 600) async -> ProjectSnapshot {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let rootURL = boundary.canonicalRootURL
            var collected: [CodeFileItem] = []
            var excludedDocCount = 0

            let resourceKeys: Set<URLResourceKey> = [
                .isDirectoryKey,
                .isRegularFileKey,
                .isSymbolicLinkKey,
                .fileSizeKey
            ]

            guard let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: Array(resourceKeys),
                options: [.skipsPackageDescendants]
            ) else {
                return ProjectSnapshot(
                    rootName: boundary.displayName,
                    rootPath: boundary.canonicalRootPath,
                    files: [],
                    tree: [],
                    totalLines: 0,
                    totalBytes: 0,
                    languageBreakdown: [],
                    excludedDocCount: 0,
                    scannedAt: Date()
                )
            }

            while let nextObject = enumerator.nextObject() {
                guard let url = nextObject as? URL else { continue }
                let name = url.lastPathComponent

                let values = try? url.resourceValues(forKeys: resourceKeys)
                let isDir = values?.isDirectory == true
                let isSymlink = values?.isSymbolicLink == true

                // Never follow symlinks that leave the workspace boundary
                if isSymlink {
                    if (try? boundary.validate(url)) == nil {
                        if isDir { enumerator.skipDescendants() }
                        continue
                    }
                }

                if isDir {
                    if CodeFileClassifier.isIgnoredDirectory(name: name) {
                        enumerator.skipDescendants()
                    }
                    continue
                }

                if CodeFileClassifier.isDocumentationFile(url: url) {
                    excludedDocCount += 1
                    continue
                }

                guard let language = CodeFileClassifier.classify(url: url) else {
                    continue
                }

                guard collected.count < maxFiles else {
                    continue
                }

                guard let safeURL = try? boundary.validate(url) else {
                    continue
                }

                guard let text = try? boundary.readText(at: safeURL, maxBytes: 400 * 1024) else {
                    continue
                }

                let meta = CodeStructureParser.parse(content: text, language: language)
                let relPath = boundary.relativePath(for: safeURL)
                let dirPath = (relPath as NSString).deletingLastPathComponent
                let byteSize = values?.fileSize ?? text.utf8.count

                collected.append(
                    CodeFileItem(
                        id: relPath,
                        url: safeURL,
                        relativePath: relPath,
                        fileName: safeURL.lastPathComponent,
                        directoryPath: dirPath,
                        language: language,
                        lineCount: meta.lineCount,
                        byteSize: byteSize,
                        imports: meta.imports,
                        symbols: meta.symbols
                    )
                )
            }

            // Sort: primary source files with richest symbols/lines first for intelligent browsing,
            // while file tree itself is sorted alphabetically (dirs first, then files).
            collected.sort { lhs, rhs in
                if lhs.isPrimarySource != rhs.isPrimarySource {
                    return lhs.isPrimarySource && !rhs.isPrimarySource
                }
                if lhs.symbols.count != rhs.symbols.count {
                    return lhs.symbols.count > rhs.symbols.count
                }
                return lhs.lineCount > rhs.lineCount
            }

            var langMap: [CodeLanguage: (files: Int, lines: Int)] = [:]
            var totalLines = 0
            var totalBytes = 0
            for f in collected {
                totalLines += f.lineCount
                totalBytes += f.byteSize
                let prev = langMap[f.language] ?? (0, 0)
                langMap[f.language] = (prev.files + 1, prev.lines + f.lineCount)
            }

            let breakdown = langMap
                .map { (language: $0.key, fileCount: $0.value.files, lineCount: $0.value.lines) }
                .sorted { lhs, rhs in
                    if lhs.language.isPrimarySource != rhs.language.isPrimarySource {
                        return lhs.language.isPrimarySource
                    }
                    return lhs.lineCount > rhs.lineCount
                }

            let tree = buildFileTree(from: collected)

            return ProjectSnapshot(
                rootName: boundary.displayName,
                rootPath: boundary.canonicalRootPath,
                files: collected,
                tree: tree,
                totalLines: totalLines,
                totalBytes: totalBytes,
                languageBreakdown: breakdown,
                excludedDocCount: excludedDocCount,
                scannedAt: Date()
            )
        }.value
    }

    private static func buildFileTree(from files: [CodeFileItem]) -> [FileTreeNode] {
        final class BuilderNode {
            let name: String
            let relativePath: String
            let isDirectory: Bool
            var fileItem: CodeFileItem?
            var children: [String: BuilderNode] = [:]

            init(name: String, relativePath: String, isDirectory: Bool, fileItem: CodeFileItem? = nil) {
                self.name = name
                self.relativePath = relativePath
                self.isDirectory = isDirectory
                self.fileItem = fileItem
            }

            func freeze() -> FileTreeNode {
                let sortedChildren = children.values
                    .map { $0.freeze() }
                    .sorted { lhs, rhs in
                        if lhs.isDirectory != rhs.isDirectory {
                            return lhs.isDirectory && !rhs.isDirectory
                        }
                        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                    }
                return FileTreeNode(
                    id: isDirectory ? "dir:\(relativePath)" : "file:\(relativePath)",
                    name: name,
                    relativePath: relativePath,
                    isDirectory: isDirectory,
                    fileItem: fileItem,
                    children: sortedChildren
                )
            }
        }

        let root = BuilderNode(name: "", relativePath: "", isDirectory: true)
        for file in files {
            let parts = file.relativePath.split(separator: "/").map(String.init)
            var current = root
            var runningPath = ""
            for (index, part) in parts.enumerated() {
                runningPath = runningPath.isEmpty ? part : "\(runningPath)/\(part)"
                let isLeaf = (index == parts.count - 1)
                if let existing = current.children[part] {
                    current = existing
                } else {
                    let node = BuilderNode(
                        name: part,
                        relativePath: runningPath,
                        isDirectory: !isLeaf,
                        fileItem: isLeaf ? file : nil
                    )
                    current.children[part] = node
                    current = node
                }
            }
        }
        return root.freeze().children
    }
}
