import SwiftUI

struct GitInspectorView: View {
    @Bindable var model: AppModel
    @Environment(\.colorScheme) private var colorScheme

    private var palette: ClaudePalette { .forScheme(colorScheme) }
    private var git: GitRepositorySnapshot { model.gitSnapshot }

    var body: some View {
        if !git.isGitRepository {
            notGitRepoState
        } else {
            VStack(spacing: 0) {
                // Repository Header Summary
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.primary)
                            Text(git.branchName)
                                .font(ClaudeFonts.mono(12.5, weight: .semibold))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                        }

                        if !git.headShortHash.isEmpty {
                            Text(git.headShortHash)
                                .font(ClaudeFonts.mono(11))
                                .foregroundStyle(palette.muted)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 5))
                        }

                        if git.aheadCount > 0 || git.behindCount > 0 {
                            HStack(spacing: 4) {
                                if git.aheadCount > 0 { Text("↑\(git.aheadCount)") }
                                if git.behindCount > 0 { Text("↓\(git.behindCount)") }
                            }
                            .font(ClaudeFonts.mono(10.5))
                            .foregroundStyle(palette.accentTeal)
                        }

                        Spacer()

                        Button {
                            model.refreshGitSnapshot()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.muted)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                        .help("刷新 Git 状态（只读）")
                    }

                    // Sub-Tab Switcher: Changes | Diff | History | Branches
                    HStack(spacing: 4) {
                        ForEach(GitInspectorSubtab.allCases) { subtab in
                            let selected = model.selectedGitSubtab == subtab
                            Button {
                                model.selectedGitSubtab = subtab
                            } label: {
                                HStack(spacing: 4) {
                                    Text(subtab.rawValue)
                                        .font(ClaudeFonts.sans(11.5, weight: selected ? .medium : .regular))
                                    if subtab == .changes && !git.statusEntries.isEmpty {
                                        Text("\(git.statusEntries.count)")
                                            .font(ClaudeFonts.mono(10))
                                            .padding(.horizontal, 4.5)
                                            .padding(.vertical, 0.5)
                                            .background(selected ? palette.primarySoft : palette.cardBg, in: Capsule())
                                    }
                                }
                                .foregroundStyle(selected ? palette.ink : palette.muted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(selected ? palette.composerBg : .clear)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .stroke(selected ? palette.hairline : .clear, lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(palette.sidebarBg.opacity(0.75))
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.hairlineSoft).frame(height: 1)
                }

                switch model.selectedGitSubtab {
                case .changes:
                    changesSubtab
                case .diff:
                    diffSubtab
                case .commits:
                    commitsSubtab
                case .branches:
                    branchesSubtab
                }

                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accentTeal)
                    Text("Read-Only Git (--no-optional-locks)")
                        .font(ClaudeFonts.mono(10))
                        .foregroundStyle(palette.mutedSoft)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.sidebarBg.opacity(0.6))
                .overlay(alignment: .top) {
                    Rectangle().fill(palette.hairlineSoft).frame(height: 1)
                }
            }
            .background(palette.canvas)
        }
    }

    // MARK: - Subtab 1: Working Tree Changes

    private var changesSubtab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if git.statusEntries.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(palette.success)
                        Text("工作区干净（无未提交更改）")
                            .font(ClaudeFonts.sans(13.5, weight: .medium))
                            .foregroundStyle(palette.ink)
                        Text("可切换到 History 查看真实提交记录，或在 Diff 中检视最近一次提交的代码变更。")
                            .font(ClaudeFonts.sans(12))
                            .foregroundStyle(palette.muted)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 280)

                        if let latest = git.commits.first {
                            Button {
                                model.selectCommitForDiff(latest)
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.text.magnifyingglass")
                                        .font(.system(size: 11))
                                    Text("查看最近提交 \(latest.shortHash) Diff")
                                        .font(ClaudeFonts.sans(12, weight: .medium))
                                }
                                .foregroundStyle(palette.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(palette.primarySoft, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                } else {
                    let staged = git.statusEntries.filter { $0.isStaged }
                    let unstaged = git.statusEntries.filter { $0.isUnstaged || !$0.isStaged }

                    if !staged.isEmpty {
                        statusGroup(title: "Staged Changes (\(staged.count))", entries: staged, fromStaged: true)
                    }
                    if !unstaged.isEmpty {
                        statusGroup(title: "Working Tree (\(unstaged.count))", entries: unstaged, fromStaged: false)
                    }
                }
            }
            .padding(12)
        }
    }

    private func statusGroup(title: String, entries: [GitStatusEntry], fromStaged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(ClaudeFonts.sans(11, weight: .medium))
                .foregroundStyle(palette.mutedSoft)
                .padding(.horizontal, 4)

            ForEach(entries) { entry in
                Button {
                    let targetDiffs = fromStaged ? git.stagedDiffs : git.workingTreeDiffs
                    if let matchedDiff = targetDiffs.first(where: { $0.path == entry.path })
                        ?? git.allWorkingDiffs.first(where: { $0.path == entry.path }) {
                        model.inspectDiff(matchedDiff, sourceLabel: fromStaged ? "Staged Changes" : "Working Tree")
                    } else if let file = model.projectSnapshot?.file(matchingRelativePath: entry.path) {
                        model.openCodeFile(file, highlightRange: nil)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Text(entry.displayKind.rawValue)
                            .font(ClaudeFonts.mono(11, weight: .bold))
                            .foregroundStyle(statusColor(entry.displayKind))
                            .frame(width: 20, height: 20)
                            .background(statusColor(entry.displayKind).opacity(0.14), in: RoundedRectangle(cornerRadius: 5))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(entry.fileName)
                                .font(ClaudeFonts.sans(12.5, weight: .medium))
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                            Text(entry.path)
                                .font(ClaudeFonts.mono(10.5))
                                .foregroundStyle(palette.muted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        if entry.additions > 0 || entry.deletions > 0 {
                            HStack(spacing: 4) {
                                if entry.additions > 0 { Text("+\(entry.additions)").foregroundStyle(palette.success) }
                                if entry.deletions > 0 { Text("-\(entry.deletions)").foregroundStyle(palette.error) }
                            }
                            .font(ClaudeFonts.mono(10.5))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(palette.codeSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(palette.hairlineSoft, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Subtab 2: White-Paper Real Unified Diff Viewer

    private var diffSubtab: some View {
        let availableDiffs: [GitDiffFile] = {
            if !model.selectedCommitDiffs.isEmpty {
                return model.selectedCommitDiffs
            }
            if !git.allWorkingDiffs.isEmpty {
                return git.allWorkingDiffs
            }
            return git.latestCommitDiffs
        }()

        let activeDiff = model.activeDiffFile ?? availableDiffs.first

        return VStack(spacing: 0) {
            if !availableDiffs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(availableDiffs) { diff in
                            let isCurrent = activeDiff?.id == diff.id
                            Button {
                                model.inspectDiff(diff, sourceLabel: model.activeDiffSourceLabel)
                            } label: {
                                HStack(spacing: 5) {
                                    Text(diff.fileName)
                                        .font(ClaudeFonts.mono(11, weight: isCurrent ? .semibold : .regular))
                                        .foregroundStyle(isCurrent ? palette.ink : palette.muted)
                                    Text("+\(diff.additions)")
                                        .font(ClaudeFonts.mono(10))
                                        .foregroundStyle(palette.diffAddText)
                                    Text("-\(diff.deletions)")
                                        .font(ClaudeFonts.mono(10))
                                        .foregroundStyle(palette.diffDelText)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isCurrent ? palette.codeSurface : palette.codeSurfaceSoft)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(isCurrent ? palette.primary.opacity(0.55) : palette.codeBorder, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                }
                .background(palette.codeSurfaceElevated)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(palette.codeBorder).frame(height: 1)
                }
            }

            if model.isLoadingCommitDiff {
                ProgressView("正在读取真实 Git Diff...")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let diff = activeDiff {
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Text(diff.path)
                            .font(ClaudeFonts.mono(11.5, weight: .medium))
                            .foregroundStyle(palette.ink)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text(model.activeDiffSourceLabel)
                            .font(ClaudeFonts.sans(11))
                            .foregroundStyle(palette.muted)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(palette.codeSurfaceSoft)
                    .overlay(alignment: .bottom) {
                        Rectangle().fill(palette.hairlineSoft).frame(height: 1)
                    }

                    if diff.isBinary {
                        Text("二进制文件差异（已略去）")
                            .font(ClaudeFonts.mono(12))
                            .foregroundStyle(palette.muted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(palette.codeSurface)
                    } else {
                        let lang = CodeFileClassifier.classify(url: URL(fileURLWithPath: diff.path)) ?? .swift
                        let lines = diff.hunks.flatMap(\.lines)
                        ScrollView([.vertical, .horizontal]) {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                ForEach(lines) { line in
                                    HStack(alignment: .top, spacing: 0) {
                                        Text(line.oldLineNumber.map(String.init) ?? "")
                                            .font(ClaudeFonts.mono(10.5))
                                            .foregroundStyle(palette.mutedSoft.opacity(0.8))
                                            .frame(width: 36, alignment: .trailing)

                                        Text(line.newLineNumber.map(String.init) ?? "")
                                            .font(ClaudeFonts.mono(10.5))
                                            .foregroundStyle(palette.mutedSoft.opacity(0.8))
                                            .frame(width: 36, alignment: .trailing)
                                            .padding(.trailing, 8)

                                        Text(diffMarker(line.kind))
                                            .font(ClaudeFonts.mono(12, weight: .semibold))
                                            .foregroundStyle(diffMarkerColor(line.kind))
                                            .frame(width: 14)

                                        if line.kind == .hunkHeader || line.kind == .meta {
                                            Text(line.text)
                                                .font(ClaudeFonts.mono(11.5))
                                                .foregroundStyle(palette.diffHunkText)
                                                .fixedSize(horizontal: true, vertical: false)
                                        } else {
                                            Text(SyntaxHighlighter.highlightLine(line.text, language: lang, dark: false))
                                                .font(ClaudeFonts.mono(12))
                                                .textSelection(.enabled)
                                                .fixedSize(horizontal: true, vertical: false)
                                        }
                                        Spacer(minLength: 20)
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 6)
                                    .background(diffRowBg(line.kind))
                                }
                            }
                            .padding(.vertical, 8)
                        }
                        .background(palette.codeSurface)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "doc.plaintext")
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(palette.mutedSoft)
                    Text("当前无 Diff 可展示")
                        .font(ClaudeFonts.sans(13, weight: .medium))
                        .foregroundStyle(palette.ink)
                    Text("在 History 中点击任意提交即可加载真实代码 Diff。")
                        .font(ClaudeFonts.sans(12))
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Subtab 3: Real Commit History

    private var commitsSubtab: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if git.commits.isEmpty {
                    Text("未读取到提交历史。")
                        .font(ClaudeFonts.sans(12.5))
                        .foregroundStyle(palette.muted)
                        .padding(20)
                } else {
                    ForEach(git.commits) { commit in
                        let isSelected = model.selectedCommit?.id == commit.id
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top, spacing: 8) {
                                Text(commit.shortHash)
                                    .font(ClaudeFonts.mono(11, weight: .semibold))
                                    .foregroundStyle(palette.primary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(palette.primarySoft, in: RoundedRectangle(cornerRadius: 5))

                                Text(commit.subject)
                                    .font(ClaudeFonts.sans(12.5, weight: .medium))
                                    .foregroundStyle(palette.ink)
                                    .lineLimit(2)

                                Spacer()
                            }

                            HStack(spacing: 8) {
                                Text(commit.authorName)
                                    .font(ClaudeFonts.sans(11))
                                    .foregroundStyle(palette.muted)
                                Text("·")
                                    .foregroundStyle(palette.mutedSoft)
                                Text(commit.relativeDate)
                                    .font(ClaudeFonts.sans(11))
                                    .foregroundStyle(palette.mutedSoft)

                                Spacer()

                                if commit.insertions > 0 || commit.deletions > 0 {
                                    HStack(spacing: 4) {
                                        Text("+\(commit.insertions)").foregroundStyle(palette.success)
                                        Text("-\(commit.deletions)").foregroundStyle(palette.error)
                                    }
                                    .font(ClaudeFonts.mono(10.5))
                                }

                                Button("Diff") {
                                    model.selectCommitForDiff(commit)
                                }
                                .font(ClaudeFonts.sans(11, weight: .medium))
                                .foregroundStyle(palette.bodyStrong)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(palette.cardBg, in: RoundedRectangle(cornerRadius: 5))
                                .buttonStyle(.plain)

                                Button("Review") {
                                    model.askClaudeToReview(commit: commit)
                                }
                                .font(ClaudeFonts.sans(11, weight: .medium))
                                .foregroundStyle(palette.primary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(palette.primarySoft, in: RoundedRectangle(cornerRadius: 5))
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? palette.sidebarSelected : palette.codeSurface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(isSelected ? palette.primary.opacity(0.45) : palette.hairlineSoft, lineWidth: 1)
                        )
                    }
                }
            }
            .padding(12)
        }
    }

    // MARK: - Subtab 4: Real Branches (Read-Only)

    private var branchesSubtab: some View {
        let local = git.branches.filter { !$0.isRemote }
        let remote = git.branches.filter { $0.isRemote }

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                branchGroup(title: "Local Branches (\(local.count))", items: local)
                if !remote.isEmpty {
                    branchGroup(title: "Remote Tracking (\(remote.count))", items: remote)
                }
            }
            .padding(12)
        }
    }

    private func branchGroup(title: String, items: [GitBranchInfo]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(ClaudeFonts.sans(11, weight: .medium))
                .foregroundStyle(palette.mutedSoft)
                .padding(.horizontal, 4)

            ForEach(items) { branch in
                HStack(spacing: 8) {
                    Circle()
                        .fill(branch.isCurrent ? palette.primary : palette.mutedSoft.opacity(0.4))
                        .frame(width: 7, height: 7)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(branch.name)
                                .font(ClaudeFonts.mono(12, weight: branch.isCurrent ? .semibold : .regular))
                                .foregroundStyle(palette.ink)
                            if branch.isCurrent {
                                Text("HEAD")
                                    .font(ClaudeFonts.mono(9.5, weight: .semibold))
                                    .foregroundStyle(palette.primary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(palette.primarySoft, in: Capsule())
                            }
                        }
                        if !branch.commitSubject.isEmpty {
                            Text("\(branch.commitShortHash) · \(branch.commitSubject)")
                                .font(ClaudeFonts.sans(11))
                                .foregroundStyle(palette.muted)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    if !branch.relativeDate.isEmpty {
                        Text(branch.relativeDate)
                            .font(ClaudeFonts.sans(10.5))
                            .foregroundStyle(palette.mutedSoft)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(palette.codeSurface, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(branch.isCurrent ? palette.primary.opacity(0.35) : palette.hairlineSoft, lineWidth: 1)
                )
            }
        }
    }

    private var notGitRepoState: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.branch")
                .font(.system(size: 24, weight: .light))
                .foregroundStyle(palette.mutedSoft)
            Text("未检测到 Git 仓库")
                .font(ClaudeFonts.serif(18))
                .foregroundStyle(palette.ink)
            Text(model.projectSnapshot == nil
                 ? "打开包含 .git 的项目文件夹后即可只读检视分支、提交与 Diff。"
                 : "当前目录 `\(model.projectSnapshot!.rootName)` 中未检测到本地 `.git` 仓库。")
                .font(ClaudeFonts.sans(12.5))
                .foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }

    private func statusColor(_ kind: GitFileChangeKind) -> Color {
        switch kind {
        case .added, .untracked: return palette.success
        case .deleted: return palette.error
        case .modified, .renamed, .copied: return palette.warning
        case .unmerged: return palette.error
        }
    }

    private func diffMarker(_ kind: GitDiffLineKind) -> String {
        switch kind {
        case .addition: return "+"
        case .deletion: return "-"
        case .hunkHeader: return "@"
        case .context, .meta: return " "
        }
    }

    private func diffMarkerColor(_ kind: GitDiffLineKind) -> Color {
        switch kind {
        case .addition: return palette.diffAddText
        case .deletion: return palette.diffDelText
        case .hunkHeader: return palette.diffHunkText
        case .context, .meta: return palette.mutedSoft
        }
    }

    private func diffRowBg(_ kind: GitDiffLineKind) -> Color {
        switch kind {
        case .addition: return palette.diffAddBg
        case .deletion: return palette.diffDelBg
        case .hunkHeader: return palette.diffHunkBg
        case .context, .meta: return .clear
        }
    }
}
