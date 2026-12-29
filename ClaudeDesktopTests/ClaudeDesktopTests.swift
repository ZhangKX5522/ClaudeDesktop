import XCTest
@testable import Claude

final class ClaudeDesktopTests: XCTestCase {
    private var tempRoot: URL!

    override func setUpWithError() throws {
        tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClaudeDesktopTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempRoot {
            try? FileManager.default.removeItem(at: tempRoot)
        }
    }

    func testWorkspaceBoundaryBlocksTraversalAndExternalSymlinks() throws {
        let projectDir = tempRoot.appendingPathComponent("Project", isDirectory: true)
        let outsideDir = tempRoot.appendingPathComponent("Outside", isDirectory: true)
        try FileManager.default.createDirectory(at: projectDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outsideDir, withIntermediateDirectories: true)

        let insideFile = projectDir.appendingPathComponent("Main.swift")
        let outsideFile = outsideDir.appendingPathComponent("Secret.swift")
        try "struct Main {}\n".write(to: insideFile, atomically: true, encoding: .utf8)
        try "let secret = 42\n".write(to: outsideFile, atomically: true, encoding: .utf8)

        let escapeLink = projectDir.appendingPathComponent("EscapeLink.swift")
        try FileManager.default.createSymbolicLink(at: escapeLink, withDestinationURL: outsideFile)

        let boundary = WorkspaceBoundary(rootURL: projectDir, startSecurityScope: false)

        // Valid inside file reads cleanly
        let content = try boundary.readText(at: insideFile)
        XCTAssertEqual(content, "struct Main {}\n")

        // Direct outside URL blocked
        XCTAssertThrowsError(try boundary.readText(at: outsideFile))

        // Relative .. traversal blocked
        let traversal = projectDir.appendingPathComponent("../Outside/Secret.swift")
        XCTAssertThrowsError(try boundary.readText(at: traversal))

        // Symlink pointing outside project root blocked
        XCTAssertThrowsError(try boundary.readText(at: escapeLink))
    }

    func testCodeFileClassifierExcludesDocsAndIncludesCode() async throws {
        let projectDir = tempRoot.appendingPathComponent("SampleCode", isDirectory: true)
        let srcDir = projectDir.appendingPathComponent("Sources", isDirectory: true)
        try FileManager.default.createDirectory(at: srcDir, withIntermediateDirectories: true)

        try "import Foundation\nstruct Engine {\n    func run() -> Int { return 1 }\n}\n"
            .write(to: srcDir.appendingPathComponent("Engine.swift"), atomically: true, encoding: .utf8)
        try "export function greet(name: string) { return `hi ${name}`; }\n"
            .write(to: srcDir.appendingPathComponent("helper.ts"), atomically: true, encoding: .utf8)

        // Documentation files that MUST be excluded
        try "# Project README\n".write(to: projectDir.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        try "MIT License\n".write(to: projectDir.appendingPathComponent("LICENSE"), atomically: true, encoding: .utf8)
        try "Design notes\n".write(to: projectDir.appendingPathComponent("DESIGN-claude.md"), atomically: true, encoding: .utf8)
        try "plain notes\n".write(to: projectDir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try "changelog\n".write(to: projectDir.appendingPathComponent("CHANGELOG.rst"), atomically: true, encoding: .utf8)

        let boundary = WorkspaceBoundary(rootURL: projectDir, startSecurityScope: false)
        let snapshot = await ProjectScanner.scan(boundary: boundary)

        XCTAssertEqual(snapshot.files.count, 2)
        XCTAssertEqual(snapshot.excludedDocCount, 5)
        XCTAssertTrue(snapshot.files.contains(where: { $0.fileName == "Engine.swift" }))
        XCTAssertTrue(snapshot.files.contains(where: { $0.fileName == "helper.ts" }))
        XCTAssertFalse(snapshot.files.contains(where: { $0.fileName.hasSuffix(".md") || $0.fileName.hasSuffix(".txt") || $0.fileName == "LICENSE" }))

        let engineFile = try XCTUnwrap(snapshot.files.first(where: { $0.fileName == "Engine.swift" }))
        XCTAssertTrue(engineFile.symbols.contains(where: { $0.name == "Engine" && $0.kind == .struct }))
        XCTAssertTrue(engineFile.symbols.contains(where: { $0.name == "run" && $0.kind == .function }))
    }

    func testReadOnlyGitServiceReadsRealRepoAndRespectsBoundary() async throws {
        let repoDir = tempRoot.appendingPathComponent("GitRepo", isDirectory: true)
        let subDir = repoDir.appendingPathComponent("SubfolderOnly", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        func runGit(_ args: [String], in dir: URL) throws {
            let candidates = [
                "/Applications/Xcode.app/Contents/Developer/usr/bin/git",
                "/Library/Developer/CommandLineTools/usr/bin/git",
                "/opt/homebrew/bin/git"
            ]
            let gitPath = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) ?? "/usr/bin/git"
            let p = Process()
            p.executableURL = URL(fileURLWithPath: gitPath)
            p.currentDirectoryURL = dir
            p.arguments = args
            p.environment = [
                "PATH": "/usr/bin:/bin",
                "GIT_CONFIG_NOSYSTEM": "1",
                "GIT_CONFIG_GLOBAL": "/dev/null",
                "GIT_AUTHOR_NAME": "Test Dev",
                "GIT_AUTHOR_EMAIL": "dev@example.com",
                "GIT_COMMITTER_NAME": "Test Dev",
                "GIT_COMMITTER_EMAIL": "dev@example.com"
            ]
            try p.run()
            p.waitUntilExit()
            XCTAssertEqual(p.terminationStatus, 0, "git \(args.joined(separator: " ")) failed")
        }

        try runGit(["init", "-b", "main"], in: repoDir)
        let swiftFile = repoDir.appendingPathComponent("App.swift")
        try "struct App {\n    let version = 1\n}\n".write(to: swiftFile, atomically: true, encoding: .utf8)
        try "let sub = true\n".write(to: subDir.appendingPathComponent("Sub.swift"), atomically: true, encoding: .utf8)
        try runGit(["add", "."], in: repoDir)
        try runGit(["commit", "-m", "Initial real commit"], in: repoDir)

        // Create real unstaged modification
        try "struct App {\n    let version = 2\n    let build = 10\n}\n".write(to: swiftFile, atomically: true, encoding: .utf8)

        // 1. Inspect repo root -> reads real branch, commit, status, and diff
        let rootBoundary = WorkspaceBoundary(rootURL: repoDir, startSecurityScope: false)
        let gitSnapshot = await ReadOnlyGitService.inspect(boundary: rootBoundary)

        XCTAssertTrue(gitSnapshot.isGitRepository)
        XCTAssertEqual(gitSnapshot.branchName, "main")
        XCTAssertEqual(gitSnapshot.commits.first?.subject, "Initial real commit")
        XCTAssertEqual(gitSnapshot.statusEntries.count, 1)
        XCTAssertEqual(gitSnapshot.statusEntries.first?.path, "App.swift")
        XCTAssertEqual(gitSnapshot.workingTreeDiffs.first?.additions, 2)
        XCTAssertEqual(gitSnapshot.workingTreeDiffs.first?.deletions, 1)

        // 2. Inspect isolated child folder (no .git inside child) -> MUST NOT climb up outside boundary!
        let subBoundary = WorkspaceBoundary(rootURL: subDir, startSecurityScope: false)
        let subGit = await ReadOnlyGitService.inspect(boundary: subBoundary)
        XCTAssertFalse(subGit.isGitRepository)
    }

    @MainActor
    func testSleepPreventionManagerTogglesCleanly() {
        let manager = SleepPreventionManager()
        manager.isEnabled = false
        XCTAssertFalse(manager.isPreventingSleep)
        XCTAssertNil(manager.activeAssertionID)
        manager.releaseAssertions()
        XCTAssertFalse(manager.isPreventingSleep)
    }

    func testClaudeSVGShapeProducesValidVectorGeometry() {
        let shape = ClaudeStarburstShape()
        let path = shape.path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        XCTAssertFalse(path.isEmpty)
        let bounds = path.boundingRect
        XCTAssertGreaterThan(bounds.width, 60)
        XCTAssertGreaterThan(bounds.height, 60)

        // Verify morphing thinking animation produces distinct valid organic shapes across stages
        let center = CGPoint(x: 50, y: 50)
        let p0 = ClaudeMorphingThinkingView.morphingPath(at: 0.0, center: center, diameter: 80)
        let p1 = ClaudeMorphingThinkingView.morphingPath(at: 1.05, center: center, diameter: 80)
        let p2 = ClaudeMorphingThinkingView.morphingPath(at: 2.10, center: center, diameter: 80)
        XCTAssertFalse(p0.isEmpty)
        XCTAssertFalse(p1.isEmpty)
        XCTAssertFalse(p2.isEmpty)
        XCTAssertNotEqual(p0.boundingRect, p1.boundingRect)
    }

    @MainActor
    func testCustomProfileAndTimedWorkState() {
        let defaults = UserDefaults.standard
        let oldName = defaults.object(forKey: "com.personal.claudedesktop.customUserName")
        let oldMins = defaults.object(forKey: "com.personal.claudedesktop.timedWorkDurationMinutes")
        let oldEnabled = defaults.object(forKey: "com.personal.claudedesktop.timedWorkEnabled")
        defer {
            if let oldName { defaults.set(oldName, forKey: "com.personal.claudedesktop.customUserName") }
            else { defaults.removeObject(forKey: "com.personal.claudedesktop.customUserName") }
            if let oldMins { defaults.set(oldMins, forKey: "com.personal.claudedesktop.timedWorkDurationMinutes") }
            else { defaults.removeObject(forKey: "com.personal.claudedesktop.timedWorkDurationMinutes") }
            if let oldEnabled { defaults.set(oldEnabled, forKey: "com.personal.claudedesktop.timedWorkEnabled") }
            else { defaults.removeObject(forKey: "com.personal.claudedesktop.timedWorkEnabled") }
        }

        let model = AppModel()
        XCTAssertEqual(model.selectedModel, .opus56)
        model.customUserName = "Alice Chen"
        XCTAssertEqual(model.currentUserDisplayName, "Alice Chen")
        XCTAssertEqual(model.currentUserInitials, "AC")

        model.startTimedWorkSession(durationMinutes: 15)
        XCTAssertTrue(model.isTimedSessionRunning)
        XCTAssertGreaterThan(model.timedSessionRemainingSeconds, 800)
        model.stopTimedWorkSession(cancelCurrentTurn: true)
        XCTAssertFalse(model.isTimedSessionRunning)
    }
}
