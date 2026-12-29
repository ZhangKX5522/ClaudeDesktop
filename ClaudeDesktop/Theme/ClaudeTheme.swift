import SwiftUI

/// Pure warm-light Claude Desktop editorial color system anchored on `#FAF9F5` cream canvas,
/// crisp white `#FFFFFF` code/composer cards, `#D97757` official coral accent, and `#E6DFD8` hairlines.
struct ClaudePalette: Sendable {
    let isDark: Bool

    // Surfaces
    let canvas: Color
    let sidebarBg: Color
    let sidebarHover: Color
    let sidebarSelected: Color
    let composerBg: Color
    let composerBorder: Color
    let userBubbleBg: Color
    let cardBg: Color
    let cardSoft: Color
    let surfaceCreamStrong: Color
    let hairline: Color
    let hairlineSoft: Color

    // Brand & Accent
    let primary: Color
    let primaryActive: Color
    let primarySoft: Color
    let accentTeal: Color
    let accentAmber: Color

    // Text
    let ink: Color
    let bodyStrong: Color
    let body: Color
    let muted: Color
    let mutedSoft: Color
    let onPrimary: Color

    // Warm Light Code Window Surfaces (crisp white paper + warm alabaster chrome)
    let codeSurface: Color
    let codeSurfaceSoft: Color
    let codeSurfaceElevated: Color
    let codeGutterBg: Color
    let codeBorder: Color
    let onCode: Color
    let onCodeSoft: Color

    // Semantic & Light Git Diff
    let success: Color
    let warning: Color
    let error: Color
    let diffAddBg: Color
    let diffAddText: Color
    let diffDelBg: Color
    let diffDelText: Color
    let diffHunkBg: Color
    let diffHunkText: Color
    let activeLineHighlight: Color

    static let light = ClaudePalette(
        isDark: false,
        canvas: Color(hex: "#FAF9F5"),
        sidebarBg: Color(hex: "#F5F2EB"),
        sidebarHover: Color(hex: "#ECE7DD"),
        sidebarSelected: Color(hex: "#E8E2D6"),
        composerBg: Color(hex: "#FFFFFF"),
        composerBorder: Color(hex: "#E3DDD4"),
        userBubbleBg: Color(hex: "#F0EDE4"),
        cardBg: Color(hex: "#EFE9DE"),
        cardSoft: Color(hex: "#F5F0E8"),
        surfaceCreamStrong: Color(hex: "#E8E0D2"),
        hairline: Color(hex: "#E6DFD8"),
        hairlineSoft: Color(hex: "#ECE7E0"),
        primary: Color(hex: "#D97757"),
        primaryActive: Color(hex: "#B85C3F"),
        primarySoft: Color(hex: "#D97757").opacity(0.11),
        accentTeal: Color(hex: "#3A8F7E"),
        accentAmber: Color(hex: "#C6862C"),
        ink: Color(hex: "#141413"),
        bodyStrong: Color(hex: "#252523"),
        body: Color(hex: "#3D3D3A"),
        muted: Color(hex: "#6C6A64"),
        mutedSoft: Color(hex: "#8E8B82"),
        onPrimary: Color.white,
        codeSurface: Color(hex: "#FFFFFF"),
        codeSurfaceSoft: Color(hex: "#FCFAF6"),
        codeSurfaceElevated: Color(hex: "#F5F2EB"),
        codeGutterBg: Color(hex: "#FAF8F3"),
        codeBorder: Color(hex: "#E6DFD8"),
        onCode: Color(hex: "#252523"),
        onCodeSoft: Color(hex: "#7A776F"),
        success: Color(hex: "#2E8547"),
        warning: Color(hex: "#B57E10"),
        error: Color(hex: "#B83B3B"),
        diffAddBg: Color(hex: "#EAF7EE"),
        diffAddText: Color(hex: "#1F7538"),
        diffDelBg: Color(hex: "#FDEEEE"),
        diffDelText: Color(hex: "#B83B3B"),
        diffHunkBg: Color(hex: "#F2F7F6"),
        diffHunkText: Color(hex: "#2B7A71"),
        activeLineHighlight: Color(hex: "#D97757").opacity(0.11)
    )

    static func forScheme(_ scheme: ColorScheme) -> ClaudePalette {
        // Unified luminous warm-light design per user preference & Claude editorial palette
        _ = scheme
        return .light
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255.0
            g = Double((int >> 8) & 0xFF) / 255.0
            b = Double(int & 0xFF) / 255.0
        default:
            r = 0.5; g = 0.5; b = 0.5
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
    }
}
