# Claude Desktop (macOS Native Read-Only Visual Simulator)

A native macOS SwiftUI + AppKit application replicating the Claude Desktop interface and experience for personal use. All code analysis and Git inspection operate strictly in **read-only** mode on real local project files — no API calls, no fabricated code, and zero disk modifications.

## Key Features

- **1:1 Claude Desktop Aesthetic**: Warm cream editorial canvas (`#FAF9F5`), crisp white code/diff surfaces (`#FFFFFF`), official coral accent (`#D97757`), bundled Anthropic Serif / Sans / Mono + unified `Noto Serif SC` CJK typography, and organic morphing petal/starburst thinking animation.
- **Real Code Reading & Simulation**: Indexes real source files from the user-selected folder while excluding documentation files (`.md`, `.txt`, `.pdf`, `README`, `LICENSE`, etc.), streaming real code lines, real symbol searches, and real Git diffs at a deliberate frontier-model cadence.
- **Strict Read-Only Sandbox Isolation**: Protected by macOS App Sandbox (`com.apple.security.files.user-selected.read-only`) plus programmatic `WorkspaceBoundary` canonical path and symlink containment checks.
- **Read-Only Git Inspector**: Detects local `.git` repositories strictly inside the chosen directory (`--no-optional-locks`, `GIT_CEILING_DIRECTORIES`, `GIT_CONFIG_GLOBAL=/dev/null`) to display real branches, status, commit history, and unified diffs.
- **Foreground Sleep Prevention**: Acquires an IOKit `PreventUserIdleDisplaySleep` assertion while foregrounded and automatically releases it upon resigning active or quitting.
- **Custom Profile & Timed Continuous Sweep**: Customize display name and avatar photo/color, and configure timed continuous work sessions that sweep through every code file in rotation until the timer ends.

## Build & Run

Requirements: macOS 14.0+, Xcode 16+.

```bash
# Open directly in Xcode
open ClaudeDesktop.xcodeproj

# Or build via command line
xcodebuild -project ClaudeDesktop.xcodeproj -scheme ClaudeDesktop -configuration Release build

# Run unit tests
xcodebuild -project ClaudeDesktop.xcodeproj -scheme ClaudeDesktop -destination 'platform=macOS,arch=arm64' test
```
