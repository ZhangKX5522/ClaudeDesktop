import SwiftUI
import AppKit

struct ProjectFilesExplorerView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var expandedDirs: Set<String> = []

    private var palette: ClaudePalette { .forScheme(colorScheme) }

    private var gitStatusByPath: [String: GitStatusEntry] {
        Dictionary(uniqueKeysWithValues: model.gitSnapshot.statusEntries.map { ($0.path, $0) })
    }

    var body: some View {
        if let snapshot = model.projectSnapshot {
            VStack(spacing: 0) {
                // Search & Read-Only Scope Header
                VStack(spacing: 8) {
                    HStack(spacing: 7) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.muted)
                        TextField("Filter code files...", text: $model.fileTreeSearchQuery)
                            .textFieldStyle(.plain)
                            .font(ClaudeFonts.sans(12.5))
                        if !model.fileTreeSearchQuery.isEmpty {
                            Button {
                                model.fileTreeSearchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(palette.mutedSoft)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(palette.composerBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(palette.hairline, lineWidth: 1)
                    )

                    HStack {
                        Text("\(snapshot.files.count) code files · \(snapshot.totalLines) lines")
                            .font(ClaudeFonts.mono(10.5))
                            .foregroundStyle(palette.muted)
                        Spacer()
                        Text("已排除 \(snapshot.excludedDocCount) 个文档")
                            .font(ClaudeFonts.sans(10.5))
                            .foregroundStyle(palette.mutedSoft)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.sidebarBg.opacity(0.6))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.hairlineSoft).frame(height: 1)
                }

                // Tree or Filtered Flat List
                let query = model.fileTreeSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        if query.isEmpty {
                            ForEach(snapshot.tree) { node in
                                treeNodeView(node, depth: 0)
                            }
                        } else {
                            let filtered = snapshot.files.filter {
                                $0.relativePath.lowercased().contains(query)
                                || $0.language.rawValue.lowercased().contains(query)
                            }
                            if filtered.isEmpty {
                                Text("没有匹配 \"\(model.fileTreeSearchQuery)\" 的代码文件")
                                    .font(ClaudeFonts.sans(12.5))
                                    .foregroundStyle(palette.muted)
                                    .padding(20)
                            } else {
                                ForEach(filtered) { file in
                                    fileRow(file, depth: 0, showRelativePath: true)
                                }
                            }
                        }
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 6)
                }
                .background(palette.canvas)
            }
            .onAppear {
                expandTopLevelDirectories(snapshot.tree)
            }
            .onChange(of: snapshot.rootPath) { _, _ in
                expandedDirs.removeAll()
                expandTopLevelDirectories(snapshot.tree)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "folder.badge.questionmark")
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(palette.mutedSoft)
                Text("尚未选择项目文件夹")
                    .font(ClaudeFonts.serif(18))
                    .foregroundStyle(palette.ink)
                Text("严格文件访问隔离：仅在你主动选择项目文件夹后读取其中的代码文件。")
                    .font(ClaudeFonts.sans(12.5))
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
                Button("打开项目文件夹…") {
                    model.promptOpenProjectFolder()
                }
                .buttonStyle(.borderedProminent)
                .tint(palette.primary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvas)
        }
    }

    private func expandTopLevelDirectories(_ nodes: [FileTreeNode]) {
        for node in nodes where node.isDirectory {
            expandedDirs.insert(node.id)
            for child in node.children where child.isDirectory {
                expandedDirs.insert(child.id)
            }
        }
    }

    private func treeNodeView(_ node: FileTreeNode, depth: Int) -> AnyView {
        if node.isDirectory {
            let isExpanded = expandedDirs.contains(node.id)
            return AnyView(
                VStack(alignment: .leading, spacing: 1) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.14)) {
                            if isExpanded {
                                expandedDirs.remove(node.id)
                            } else {
                                expandedDirs.insert(node.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.mutedSoft)
                                .frame(width: 12)
                            Image(systemName: isExpanded ? "folder.fill" : "folder")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.muted)
                            Text(node.name)
                                .font(ClaudeFonts.sans(12.5, weight: .medium))
                                .foregroundStyle(palette.bodyStrong)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.leading, CGFloat(depth) * 14 + 8)
                        .padding(.trailing, 8)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isExpanded {
                        ForEach(node.children) { child in
                            treeNodeView(child, depth: depth + 1)
                        }
                    }
                }
            )
        } else if let file = node.fileItem {
            return AnyView(fileRow(file, depth: depth, showRelativePath: false))
        }
        return AnyView(EmptyView())
    }

    private func fileRow(_ file: CodeFileItem, depth: Int, showRelativePath: Bool) -> some View {
        let isSelected = model.activeCodeFile?.id == file.id
        let gitStatus = gitStatusByPath[file.relativePath]

        return Button {
            model.openCodeFile(file, highlightRange: nil)
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(Color(hex: file.language.badgeHex))
                    .frame(width: 6.5, height: 6.5)

                VStack(alignment: .leading, spacing: 1) {
                    Text(file.fileName)
                        .font(ClaudeFonts.sans(12.5, weight: isSelected ? .medium : .regular))
                        .foregroundStyle(isSelected ? palette.ink : palette.body)
                        .lineLimit(1)
                    if showRelativePath && !file.directoryPath.isEmpty {
                        Text(file.directoryPath)
                            .font(ClaudeFonts.mono(10))
                            .foregroundStyle(palette.mutedSoft)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                if let status = gitStatus {
                    Text(status.displayKind.rawValue)
                        .font(ClaudeFonts.mono(10.5, weight: .semibold))
                        .foregroundStyle(gitStatusColor(status.displayKind))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(gitStatusColor(status.displayKind).opacity(0.14), in: RoundedRectangle(cornerRadius: 4))
                }

                Text("\(file.lineCount)L")
                    .font(ClaudeFonts.mono(10))
                    .foregroundStyle(palette.mutedSoft)
            }
            .padding(.leading, CGFloat(depth) * 14 + 20)
            .padding(.trailing, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? palette.sidebarSelected : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Open in Code Inspector") {
                model.openCodeFile(file, highlightRange: nil)
            }
            Button("Ask Claude to analyze \(file.fileName)") {
                model.askClaudeToAnalyze(file: file)
            }
            Divider()
            Button("Copy Relative Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(file.relativePath, forType: .string)
            }
        }
    }

    private func gitStatusColor(_ kind: GitFileChangeKind) -> Color {
        switch kind {
        case .added, .untracked: return palette.success
        case .deleted: return palette.error
        case .modified, .renamed, .copied: return palette.warning
        case .unmerged: return palette.error
        }
    }
}
