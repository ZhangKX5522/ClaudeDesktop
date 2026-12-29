import SwiftUI
import AppKit

final class ClaudeAppDelegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        ClaudeFonts.registerBundledFonts()
        Task { @MainActor in
            self.model?.sleepManager.refreshForegroundStatus()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Task { @MainActor in
            self.model?.sleepManager.releaseAssertions()
            self.model?.boundary?.close()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct ClaudeDesktopApp: App {
    @NSApplicationDelegateAdaptor(ClaudeAppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    init() {
        ClaudeFonts.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup("Claude") {
            ContentView(model: model)
                .onAppear {
                    appDelegate.model = model
                    model.sleepManager.refreshForegroundStatus()
                    // Optional launch argument strictly for developer verification (never accesses any unselected path on normal launch)
                    let args = ProcessInfo.processInfo.arguments
                    if let idx = args.firstIndex(of: "--open-folder"), idx + 1 < args.count {
                        let path = args[idx + 1]
                        var isDir: ObjCBool = false
                        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                            model.openProjectFolder(url: URL(fileURLWithPath: path))
                        }
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1360, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Session") {
                    model.createNewSession()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Open Project Folder…") {
                    model.promptOpenProjectFolder()
                }
                .keyboardShortcut("o", modifiers: .command)
            }

            CommandGroup(replacing: .appSettings) {
                Button("Settings…") {
                    model.isSettingsOpen = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            CommandMenu("View") {
                Button("Quick Search & Command Palette") {
                    model.isCommandPaletteOpen.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button(model.isSidebarVisible ? "Hide Sidebar" : "Show Sidebar") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isSidebarVisible.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)

                Button(model.isInspectorVisible ? "Hide Code & Git Inspector" : "Show Code & Git Inspector") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isInspectorVisible.toggle()
                    }
                }
                .keyboardShortcut(".", modifiers: .command)

                Button("Toggle Side Chat") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isSideChatOpen.toggle()
                    }
                }
                .keyboardShortcut(";", modifiers: .command)

                Divider()

                Button("Chat Mode") {
                    model.workspaceMode = .chat
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Cowork Mode") {
                    model.workspaceMode = .cowork
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Code Mode") {
                    model.workspaceMode = .code
                }
                .keyboardShortcut("3", modifiers: .command)
            }

            CommandMenu("Git") {
                Button("Inspect Git Changes") {
                    model.selectedInspectorTab = .git
                    model.selectedGitSubtab = .changes
                    model.isInspectorVisible = true
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])

                Button("Refresh Git Status (Read-Only)") {
                    model.refreshGitSnapshot()
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
            }
        }
    }
}
