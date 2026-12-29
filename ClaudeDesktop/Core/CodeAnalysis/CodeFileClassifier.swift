import Foundation

enum CodeLanguage: String, CaseIterable, Hashable, Sendable, Codable {
    case swift = "Swift"
    case objectiveC = "Objective-C"
    case c = "C"
    case cpp = "C++"
    case typescript = "TypeScript"
    case javascript = "JavaScript"
    case python = "Python"
    case go = "Go"
    case rust = "Rust"
    case java = "Java"
    case kotlin = "Kotlin"
    case ruby = "Ruby"
    case php = "PHP"
    case csharp = "C#"
    case dart = "Dart"
    case scala = "Scala"
    case zig = "Zig"
    case lua = "Lua"
    case elixir = "Elixir"
    case haskell = "Haskell"
    case shell = "Shell"
    case sql = "SQL"
    case html = "HTML"
    case css = "CSS"
    case scss = "SCSS"
    case vue = "Vue"
    case svelte = "Svelte"
    case metal = "Metal"
    case glsl = "GLSL"
    case graphql = "GraphQL"
    case protobuf = "Protobuf"
    case json = "JSON"
    case yaml = "YAML"
    case toml = "TOML"
    case xml = "XML"
    case dockerfile = "Dockerfile"
    case makefile = "Makefile"
    case terraform = "HCL"
    case nix = "Nix"
    case gradle = "Gradle"
    case cmake = "CMake"

    var isPrimarySource: Bool {
        switch self {
        case .json, .yaml, .toml, .xml, .makefile, .dockerfile, .cmake, .gradle:
            return false
        default:
            return true
        }
    }

    var badgeHex: String {
        switch self {
        case .swift, .objectiveC: return "#D97757"
        case .typescript: return "#5B8FB9"
        case .javascript: return "#D4A017"
        case .python: return "#5DB8A6"
        case .go: return "#5BA8B8"
        case .rust: return "#C97A5B"
        case .c, .cpp, .metal, .glsl: return "#8B7EC8"
        case .java, .kotlin, .scala: return "#CC785C"
        case .ruby, .php: return "#C65A5A"
        case .csharp, .dart, .elixir, .haskell: return "#749F82"
        case .html, .css, .scss, .vue, .svelte: return "#D98A5F"
        case .shell, .sql, .graphql, .protobuf: return "#8E8B82"
        case .json, .yaml, .toml, .xml, .dockerfile, .makefile, .terraform, .nix, .gradle, .cmake, .zig, .lua:
            return "#9A968C"
        }
    }

    var commentPrefix: String {
        switch self {
        case .python, .ruby, .shell, .yaml, .toml, .dockerfile, .makefile, .cmake, .elixir, .nix, .terraform:
            return "#"
        case .sql, .lua, .haskell:
            return "--"
        case .html, .xml, .vue, .svelte:
            return "<!--"
        default:
            return "//"
        }
    }
}

/// Strictly classifies code files and excludes all documentation, prose, binary, and generated artifacts.
enum CodeFileClassifier {
    /// Documentation and prose extensions — ALWAYS excluded.
    private static let documentationExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn", "mdx",
        "txt", "text", "rst", "adoc", "asciidoc", "org",
        "tex", "latex", "rtf", "rtfd", "doc", "docx",
        "pdf", "pages", "odt", "epub", "wiki", "man",
        "chm", "csv", "tsv", "log", "nfo", "me", "1", "2", "3", "4", "5", "6", "7", "8", "9"
    ]

    /// Documentation basenames (case-insensitive, stem or full name) — ALWAYS excluded.
    private static let documentationBasenames: Set<String> = [
        "readme", "license", "licence", "copying", "changelog", "changes",
        "history", "contributing", "authors", "notice", "code_of_conduct",
        "security", "todo", "notes", "patents", "credits", "acknowledgements",
        "acknowledgments", "install", "news", "roadmap", "faq", "guide", "design"
    ]

    /// Lockfiles and noisy generated manifests — excluded from code browsing & simulation.
    private static let excludedExactFileNames: Set<String> = [
        "package-lock.json", "yarn.lock", "pnpm-lock.yaml", "cargo.lock",
        "package.resolved", "podfile.lock", "gemfile.lock", "composer.lock",
        "poetry.lock", "uv.lock", "flake.lock", "bun.lockb", "bun.lock",
        "contents.json", ".ds_store"
    ]

    /// Directories to skip completely during recursive traversal.
    private static let ignoredDirectories: Set<String> = [
        ".git", ".svn", ".hg", "node_modules", ".build", "build", "deriveddata",
        ".swiftpm", "pods", "carthage", "dist", "out", "target", "vendor",
        ".venv", "venv", "env", "__pycache__", ".pytest_cache", ".mypy_cache",
        ".next", ".nuxt", ".turbo", ".cache", ".parcel-cache", ".idea",
        ".vscode", ".gradle", "coverage", ".nyc_output", "bower_components"
    ]

    private static let ignoredDirectorySuffixes: [String] = [
        ".xcodeproj", ".xcworkspace", ".xcassets", ".framework", ".xcframework",
        ".app", ".bundle", ".kext", ".plugin", ".lproj", ".iconset", ".playground"
    ]

    private static let extensionToLanguage: [String: CodeLanguage] = [
        "swift": .swift,
        "m": .objectiveC,
        "mm": .objectiveC,
        "h": .c,
        "c": .c,
        "cc": .cpp,
        "cpp": .cpp,
        "cxx": .cpp,
        "hpp": .cpp,
        "hh": .cpp,
        "hxx": .cpp,
        "ts": .typescript,
        "tsx": .typescript,
        "mts": .typescript,
        "cts": .typescript,
        "js": .javascript,
        "jsx": .javascript,
        "mjs": .javascript,
        "cjs": .javascript,
        "py": .python,
        "pyi": .python,
        "go": .go,
        "rs": .rust,
        "java": .java,
        "kt": .kotlin,
        "kts": .kotlin,
        "rb": .ruby,
        "php": .php,
        "cs": .csharp,
        "dart": .dart,
        "scala": .scala,
        "sc": .scala,
        "zig": .zig,
        "lua": .lua,
        "ex": .elixir,
        "exs": .elixir,
        "hs": .haskell,
        "sh": .shell,
        "bash": .shell,
        "zsh": .shell,
        "fish": .shell,
        "sql": .sql,
        "html": .html,
        "htm": .html,
        "css": .css,
        "scss": .scss,
        "sass": .scss,
        "less": .css,
        "vue": .vue,
        "svelte": .svelte,
        "metal": .metal,
        "glsl": .glsl,
        "vert": .glsl,
        "frag": .glsl,
        "wgsl": .glsl,
        "graphql": .graphql,
        "gql": .graphql,
        "proto": .protobuf,
        "json": .json,
        "jsonc": .json,
        "yaml": .yaml,
        "yml": .yaml,
        "toml": .toml,
        "xml": .xml,
        "plist": .xml,
        "entitlements": .xml,
        "tf": .terraform,
        "hcl": .terraform,
        "nix": .nix,
        "gradle": .gradle,
        "cmake": .cmake,
        "mk": .makefile
    ]

    private static let exactFileNameToLanguage: [String: CodeLanguage] = [
        "dockerfile": .dockerfile,
        "makefile": .makefile,
        "gnumakefile": .makefile,
        "rakefile": .ruby,
        "gemfile": .ruby,
        "podfile": .ruby,
        "fastfile": .ruby,
        "appfile": .ruby,
        "vagrantfile": .ruby,
        "justfile": .makefile
    ]

    static func isIgnoredDirectory(name: String) -> Bool {
        let lower = name.lowercased()
        if ignoredDirectories.contains(lower) {
            return true
        }
        for suffix in ignoredDirectorySuffixes {
            if lower.hasSuffix(suffix) {
                return true
            }
        }
        return false
    }

    static func isDocumentationFile(url: URL) -> Bool {
        let fileName = url.lastPathComponent
        let lowerName = fileName.lowercased()
        let ext = url.pathExtension.lowercased()
        let stem = url.deletingPathExtension().lastPathComponent.lowercased()

        if documentationExtensions.contains(ext) {
            return true
        }
        if documentationBasenames.contains(lowerName) || documentationBasenames.contains(stem) {
            return true
        }
        // Catch patterns like DESIGN-claude.md, README_ZH.md, LICENSE-MIT, CHANGELOG-2026
        for prefix in ["readme", "license", "licence", "changelog", "contributing", "design-"] {
            if lowerName.hasPrefix(prefix) && (ext.isEmpty || documentationExtensions.contains(ext)) {
                return true
            }
        }
        return false
    }

    static func classify(url: URL) -> CodeLanguage? {
        if isDocumentationFile(url: url) {
            return nil
        }

        let lowerName = url.lastPathComponent.lowercased()
        if excludedExactFileNames.contains(lowerName) {
            return nil
        }
        if lowerName.hasSuffix(".min.js") || lowerName.hasSuffix(".min.css") || lowerName.hasSuffix(".map") || lowerName.hasSuffix(".d.ts.map") {
            return nil
        }
        if lowerName.hasPrefix(".") && lowerName != ".eslintrc.json" && lowerName != ".prettierrc.json" {
            // Skip hidden dotfiles unless explicitly recognized code config
            return nil
        }

        if let exact = exactFileNameToLanguage[lowerName] {
            return exact
        }

        let ext = url.pathExtension.lowercased()
        if ext == "h" {
            // Disambiguate Objective-C/C headers cleanly
            return .c
        }
        return extensionToLanguage[ext]
    }
}
