import SwiftUI

struct CommandPaletteView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    var body: some View {
        ZStack {
            Color.black.opacity(palette.isDark ? 0.48 : 0.22)
                .ignoresSafeArea()
                .onTapGesture {
                    model.isCommandPaletteOpen = false
                }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14))
                        .foregroundStyle(palette.primary)

                    TextField("搜索真实代码文件、符号、Git 提交或快捷指令…", text: $query)
                        .textFieldStyle(.plain)
                        .font(ClaudeFonts.sans(14.5))
                        .foregroundStyle(palette.ink)
                        .focused($searchFocused)

                    Text("ESC")
                        .font(ClaudeFonts.mono(10))
                        .foregroundStyle(palette.mutedSoft)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(palette.cardSoft, in: RoundedRectangle(cornerRadius: 4))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 13)

                Divider().overlay(palette.hairline)

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        // Quick Actions
                        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        if trimmed.isEmpty {
                            paletteSection("Quick Actions")
                            paletteRow(icon: "folder.badge.plus", title: "Open Project Folder…", subtitle: "⌘O · Strict read-only isolation") {
                                model.isCommandPaletteOpen = false
                                model.promptOpenProjectFolder()
                            }
                            paletteRow(icon: "plus.bubble", title: "New Session", subtitle: "⌘N") {
                                model.isCommandPaletteOpen = false
                                model.createNewSession()
                            }
                            paletteRow(icon: "timer", title: "定时连续巡检设置…", subtitle: "⌘, · 配置定时巡检与个人资料") {
                                model.isCommandPaletteOpen = false
                                model.isSettingsOpen = true
                            }
                            if model.gitSnapshot.isGitRepository {
                                paletteRow(icon: "arrow.triangle.branch", title: "Inspect Git Repository", subtitle: model.gitSnapshot.branchName) {
                                    model.selectedInspectorTab = .git
                                    model.isInspectorVisible = true
                                    model.isCommandPaletteOpen = false
                                }
                            }
                        }

                        // Real Project Code Files
                        if let snapshot = model.projectSnapshot {
                            let matchedFiles = trimmed.isEmpty
                                ? Array(snapshot.files.prefix(8))
                                : Array(snapshot.files.filter {
                                    $0.relativePath.lowercased().contains(trimmed)
                                    || $0.language.rawValue.lowercased().contains(trimmed)
                                }.prefix(12))

                            if !matchedFiles.isEmpty {
                                paletteSection("Code Files (\(snapshot.rootName))")
                                ForEach(matchedFiles) { file in
                                    paletteRow(
                                        icon: "doc.text",
                                        dotHex: file.language.badgeHex,
                                        title: file.fileName,
                                        subtitle: "\(file.relativePath) · \(file.lineCount)L"
                                    ) {
                                        model.openCodeFile(file, highlightRange: nil)
                                        model.isCommandPaletteOpen = false
                                    }
                                }
                            }

                            // Real Code Symbols
                            if !trimmed.isEmpty {
                                let symbolMatches: [(CodeFileItem, CodeSymbol)] = snapshot.files.flatMap { f in
                                    f.symbols.filter { $0.name.lowercased().contains(trimmed) }.map { (f, $0) }
                                }.prefix(10).map { $0 }

                                if !symbolMatches.isEmpty {
                                    paletteSection("Symbols")
                                    ForEach(Array(symbolMatches.enumerated()), id: \.offset) { _, pair in
                                        paletteRow(
                                            icon: "curlybraces",
                                            title: "\(pair.1.kind.rawValue) \(pair.1.name)",
                                            subtitle: "\(pair.0.relativePath):\(pair.1.lineNumber)"
                                        ) {
                                            model.openCodeFile(pair.0, highlightRange: pair.1.lineNumber...pair.1.endLineNumber)
                                            model.isCommandPaletteOpen = false
                                        }
                                    }
                                }
                            }
                        }

                        // Real Git Commits
                        if model.gitSnapshot.isGitRepository {
                            let matchedCommits = trimmed.isEmpty
                                ? Array(model.gitSnapshot.commits.prefix(4))
                                : Array(model.gitSnapshot.commits.filter {
                                    $0.subject.lowercased().contains(trimmed)
                                    || $0.shortHash.lowercased().contains(trimmed)
                                    || $0.authorName.lowercased().contains(trimmed)
                                }.prefix(8))

                            if !matchedCommits.isEmpty {
                                paletteSection("Git Commits")
                                ForEach(matchedCommits) { commit in
                                    paletteRow(
                                        icon: "clock.arrow.circlepath",
                                        title: "\(commit.shortHash) · \(commit.subject)",
                                        subtitle: "\(commit.authorName) · \(commit.relativeDate)"
                                    ) {
                                        model.selectCommitForDiff(commit)
                                        model.isCommandPaletteOpen = false
                                    }
                                }
                            }
                        }
                    }
                    .padding(10)
                }
                .frame(maxHeight: 380)
            }
            .frame(width: 560)
            .background(palette.canvas, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(palette.hairline, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.14), radius: 28, y: 12)
            .onAppear {
                searchFocused = true
            }
        }
    }

    private func paletteSection(_ title: String) -> some View {
        Text(title.uppercased())
            .font(ClaudeFonts.sans(10.5, weight: .medium))
            .tracking(0.8)
            .foregroundStyle(palette.mutedSoft)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 2)
    }

    private func paletteRow(
        icon: String,
        dotHex: String? = nil,
        title: String,
        subtitle: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let hex = dotHex {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 8, height: 8)
                        .frame(width: 20)
                } else {
                    Image(systemName: icon)
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.muted)
                        .frame(width: 20)
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(ClaudeFonts.sans(13, weight: .medium))
                        .foregroundStyle(palette.ink)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(ClaudeFonts.mono(10.5))
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(palette.cardSoft.opacity(0.01), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
