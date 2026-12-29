import SwiftUI
import AppKit
import CoreText

/// Registers and serves the bundled Anthropic font family, unifying ALL Chinese typography to `Noto Serif SC`
/// with carefully balanced weights across display, UI, body, and code contexts.
enum ClaudeFonts {
    private static let registrationOnce: Void = {
        let fileNames = [
            "AnthropicMonoVariable.ttf",
            "AnthropicSansWebText.ttf",
            "AnthropicSerifWebText.ttf",
            "NotoSerifSC-VariableFont_wght.ttf"
        ]

        let bundle = Bundle.main
        for name in fileNames {
            let base = (name as NSString).deletingPathExtension
            let ext = (name as NSString).pathExtension
            let url = bundle.url(forResource: base, withExtension: ext, subdirectory: "Fonts")
                ?? bundle.url(forResource: base, withExtension: ext)
            if let fontURL = url {
                CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
            }
        }
    }()

    static func registerBundledFonts() {
        _ = registrationOnce
    }

    /// Maps requested size + weight to the most harmonious `Noto Serif SC` variable instance for CJK glyphs.
    private static func notoSerifSCPostScript(size: CGFloat, weight: NSFont.Weight) -> String {
        switch weight {
        case .light:
            return size <= 12 ? "NotoSerifSC-Regular" : "NotoSerifSC-Light"
        case .medium:
            return "NotoSerifSC-Medium"
        case .semibold:
            return "NotoSerifSC-SemiBold"
        case .bold:
            return "NotoSerifSC-Bold"
        default:
            // Small captions/badges look crisper at Medium; display & body stay airy at Regular
            return size <= 11.5 ? "NotoSerifSC-Medium" : "NotoSerifSC-Regular"
        }
    }

    /// Editorial serif font (`Anthropic Serif Web` + `Noto Serif SC` for CJK).
    static func serif(_ size: CGFloat, weight: NSFont.Weight = .regular) -> Font {
        registerBundledFonts()
        let cjkName = notoSerifSCPostScript(size: size, weight: weight)
        let primaryName = "AnthropicSerifWebVariable-TextRegular"
        if let font = makeCascadedNSFont(
            primaryPostScript: primaryName,
            fallbackPostScript: cjkName,
            size: size,
            synthesizeBold: weight.rawValue >= NSFont.Weight.semibold.rawValue
        ) {
            return Font(font)
        }
        return .system(size: size, weight: swiftUIWeight(weight), design: .serif)
    }

    /// UI & navigation font (`Anthropic Sans Web` for Latin + unified `Noto Serif SC` for CJK).
    static func sans(_ size: CGFloat, weight: NSFont.Weight = .regular) -> Font {
        registerBundledFonts()
        let cjkName = notoSerifSCPostScript(size: size, weight: weight)
        let primaryName = "AnthropicSansWebVariable-TextRegular"
        if let font = makeCascadedNSFont(
            primaryPostScript: primaryName,
            fallbackPostScript: cjkName,
            size: size,
            synthesizeBold: weight.rawValue >= NSFont.Weight.semibold.rawValue
        ) {
            return Font(font)
        }
        return .system(size: size, weight: swiftUIWeight(weight), design: .serif)
    }

    /// Monospace code & terminal font (`Anthropic Mono Variable` for Latin/code + `Noto Serif SC` for CJK).
    static func mono(_ size: CGFloat, weight: NSFont.Weight = .regular) -> Font {
        registerBundledFonts()
        let cjkName = notoSerifSCPostScript(size: size, weight: weight)
        let primaryName = "AnthropicMonoVariableVariable-Regular"
        if let font = makeCascadedNSFont(
            primaryPostScript: primaryName,
            fallbackPostScript: cjkName,
            size: size,
            synthesizeBold: weight.rawValue >= NSFont.Weight.semibold.rawValue
        ) {
            return Font(font)
        }
        return .system(size: size, weight: swiftUIWeight(weight), design: .monospaced)
    }

    static func bodyFont(size: CGFloat, style: ChatFontStyle, weight: NSFont.Weight = .regular) -> Font {
        switch style {
        case .editorialSerif:
            return serif(size, weight: weight)
        case .humanistSans:
            return sans(size, weight: weight)
        }
    }

    private static func makeCascadedNSFont(
        primaryPostScript: String,
        fallbackPostScript: String,
        size: CGFloat,
        synthesizeBold: Bool = false
    ) -> NSFont? {
        guard let baseFont = NSFont(name: primaryPostScript, size: size) else {
            return NSFont(name: fallbackPostScript, size: size)
        }

        var descriptor = baseFont.fontDescriptor
        if let fallbackDesc = NSFont(name: fallbackPostScript, size: size)?.fontDescriptor {
            descriptor = descriptor.addingAttributes([
                .cascadeList: [fallbackDesc]
            ])
        }

        if synthesizeBold {
            descriptor = descriptor.withSymbolicTraits(.bold)
        }

        return NSFont(descriptor: descriptor, size: size) ?? baseFont
    }

    private static func swiftUIWeight(_ weight: NSFont.Weight) -> Font.Weight {
        switch weight {
        case .light: return .light
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        default: return .regular
        }
    }
}
