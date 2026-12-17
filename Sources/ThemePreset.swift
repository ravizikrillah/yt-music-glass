import AppKit
import SwiftUI

enum ThemePreset: String, CaseIterable, Identifiable {
    case obsidianGlass = "obsidian-glass"
    case oledBlack = "oled-black"
    case liquidAurora = "liquid-aurora"
    case midnightSlate = "midnight-slate"
    case original = "original"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .obsidianGlass: return "Obsidian Glass"
        case .oledBlack: return "OLED True Black"
        case .liquidAurora: return "Liquid Aurora"
        case .midnightSlate: return "Midnight Slate"
        case .original: return "Original YTM"
        }
    }

    var shortName: String {
        switch self {
        case .obsidianGlass: return "Obsidian"
        case .oledBlack: return "OLED Black"
        case .liquidAurora: return "Aurora"
        case .midnightSlate: return "Midnight"
        case .original: return "Original"
        }
    }

    var subtitle: String {
        switch self {
        case .obsidianGlass: return "Balanced obsidian translucency & floating glass bar"
        case .oledBlack: return "Pure #000000 canvas with razor-crisp hairline borders"
        case .liquidAurora: return "Richer frosted glass & chromatic album-art glow"
        case .midnightSlate: return "Soft deep twilight charcoal for calm night listening"
        case .original: return "Standard YouTube Music web chrome without glass overrides"
        }
    }

    var isGlassStyled: Bool {
        self != .original
    }

    var webDataValue: String {
        rawValue
    }

    var windowNSBackgroundColor: NSColor {
        switch self {
        case .obsidianGlass:
            return NSColor(red: 0.012, green: 0.012, blue: 0.014, alpha: 1.0)
        case .oledBlack:
            return NSColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
        case .liquidAurora:
            return NSColor(red: 0.020, green: 0.020, blue: 0.036, alpha: 1.0)
        case .midnightSlate:
            return NSColor(red: 0.038, green: 0.044, blue: 0.068, alpha: 1.0)
        case .original:
            return NSColor(red: 0.012, green: 0.012, blue: 0.012, alpha: 1.0)
        }
    }

    var titlebarBackground: Color {
        switch self {
        case .obsidianGlass: return Color(red: 0.012, green: 0.012, blue: 0.014)
        case .oledBlack: return Color.black
        case .liquidAurora: return Color(red: 0.024, green: 0.024, blue: 0.044)
        case .midnightSlate: return Color(red: 0.040, green: 0.048, blue: 0.074)
        case .original: return Color(red: 0.012, green: 0.012, blue: 0.012)
        }
    }

    var sidebarCanvasColor: Color {
        switch self {
        case .obsidianGlass: return Color(red: 0.024, green: 0.024, blue: 0.030)
        case .oledBlack: return Color.black
        case .liquidAurora: return Color(red: 0.030, green: 0.030, blue: 0.052)
        case .midnightSlate: return Color(red: 0.046, green: 0.054, blue: 0.084)
        case .original: return Color(red: 0.024, green: 0.024, blue: 0.028)
        }
    }

    var glassPillSurface: Color {
        switch self {
        case .obsidianGlass: return Color(red: 0.095, green: 0.095, blue: 0.140).opacity(0.82)
        case .oledBlack: return Color(red: 0.045, green: 0.045, blue: 0.055).opacity(0.92)
        case .liquidAurora: return Color(red: 0.115, green: 0.115, blue: 0.180).opacity(0.68)
        case .midnightSlate: return Color(red: 0.086, green: 0.100, blue: 0.148).opacity(0.84)
        case .original: return Color(red: 0.092, green: 0.092, blue: 0.125).opacity(0.82)
        }
    }

    var glassBorderOpacity: Double {
        switch self {
        case .obsidianGlass: return 0.11
        case .oledBlack: return 0.15
        case .liquidAurora: return 0.18
        case .midnightSlate: return 0.13
        case .original: return 0.10
        }
    }

    var stageBaseRGB: SIMD3<Float> {
        switch self {
        case .obsidianGlass: return SIMD3<Float>(0.020, 0.020, 0.028)
        case .oledBlack: return SIMD3<Float>(0.000, 0.000, 0.000)
        case .liquidAurora: return SIMD3<Float>(0.028, 0.028, 0.048)
        case .midnightSlate: return SIMD3<Float>(0.040, 0.048, 0.076)
        case .original: return SIMD3<Float>(0.018, 0.018, 0.024)
        }
    }

    var stageMeshMultiplier: Float {
        switch self {
        case .obsidianGlass: return 1.00
        case .oledBlack: return 0.56
        case .liquidAurora: return 1.24
        case .midnightSlate: return 0.88
        case .original: return 0.85
        }
    }

    var sidebarMeshMultiplier: Float {
        switch self {
        case .obsidianGlass: return 0.34
        case .oledBlack: return 0.14
        case .liquidAurora: return 0.56
        case .midnightSlate: return 0.32
        case .original: return 0.0
        }
    }

    var miniPlayerMeshMultiplier: Float {
        switch self {
        case .obsidianGlass: return 0.44
        case .oledBlack: return 0.22
        case .liquidAurora: return 0.68
        case .midnightSlate: return 0.40
        case .original: return 0.26
        }
    }

    var hudTintBase: Color {
        switch self {
        case .obsidianGlass: return Color(red: 0.055, green: 0.055, blue: 0.088)
        case .oledBlack: return Color(red: 0.015, green: 0.015, blue: 0.018)
        case .liquidAurora: return Color(red: 0.072, green: 0.068, blue: 0.128)
        case .midnightSlate: return Color(red: 0.058, green: 0.070, blue: 0.112)
        case .original: return Color(red: 0.055, green: 0.055, blue: 0.082)
        }
    }

    var previewSwatches: [Color] {
        switch self {
        case .obsidianGlass:
            return [Color(red: 0.05, green: 0.05, blue: 0.08), Color(red: 0.16, green: 0.16, blue: 0.24), Color(red: 0.96, green: 0.25, blue: 0.42)]
        case .oledBlack:
            return [Color.black, Color(red: 0.07, green: 0.07, blue: 0.08), Color(red: 0.85, green: 0.85, blue: 0.90)]
        case .liquidAurora:
            return [Color(red: 0.08, green: 0.07, blue: 0.18), Color(red: 0.28, green: 0.16, blue: 0.48), Color(red: 0.22, green: 0.72, blue: 0.96)]
        case .midnightSlate:
            return [Color(red: 0.04, green: 0.05, blue: 0.09), Color(red: 0.11, green: 0.14, blue: 0.22), Color(red: 0.46, green: 0.62, blue: 0.96)]
        case .original:
            return [Color(red: 0.012, green: 0.012, blue: 0.012), Color(red: 0.14, green: 0.14, blue: 0.14), Color(red: 1.0, green: 0.0, blue: 0.2)]
        }
    }

    func nextPreset() -> ThemePreset {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self) else { return .obsidianGlass }
        return all[(idx + 1) % all.count]
    }
}

enum FluidMeshIntensity: String, CaseIterable, Identifiable {
    case vivid = "vivid"
    case subtle = "subtle"
    case off = "off"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .vivid: return "Vivid"
        case .subtle: return "Subtle"
        case .off: return "Off"
        }
    }

    var multiplier: Float {
        switch self {
        case .vivid: return 1.0
        case .subtle: return 0.52
        case .off: return 0.0
        }
    }
}

enum AccentColorMode: String, CaseIterable, Identifiable {
    case dynamic = "dynamic"
    case rose = "rose"
    case electricBlue = "blue"
    case cyan = "cyan"
    case amber = "amber"
    case emerald = "emerald"
    case violet = "violet"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dynamic: return "Dynamic"
        case .rose: return "Rose"
        case .electricBlue: return "Blue"
        case .cyan: return "Cyan"
        case .amber: return "Amber"
        case .emerald: return "Emerald"
        case .violet: return "Violet"
        }
    }

    var fixedRGB: (Double, Double, Double)? {
        switch self {
        case .dynamic: return nil
        case .rose: return (244, 63, 108)
        case .electricBlue: return (86, 140, 255)
        case .cyan: return (42, 198, 245)
        case .amber: return (245, 162, 58)
        case .emerald: return (46, 206, 154)
        case .violet: return (184, 114, 255)
        }
    }

    var swatchColor: Color {
        guard let (r, g, b) = fixedRGB else {
            return Color(red: 0.96, green: 0.25, blue: 0.42)
        }
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }
}

enum FullScreenStageLayout: String, CaseIterable, Identifiable {
    case split = "split"
    case centered = "centered"
    case ambient = "ambient"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .split: return "Split"
        case .centered: return "Lyrics"
        case .ambient: return "Ambient"
        }
    }

    var displayName: String {
        switch self {
        case .split: return "Split Artwork + Lyrics"
        case .centered: return "Centered Lyrics"
        case .ambient: return "Ambient Cover Focus"
        }
    }

    var icon: String {
        switch self {
        case .split: return "rectangle.split.2x1"
        case .centered: return "text.aligncenter"
        case .ambient: return "square.stack.3d.up"
        }
    }

    var shortcutHint: String {
        switch self {
        case .split: return "⌘1"
        case .centered: return "⌘2"
        case .ambient: return "⌘3"
        }
    }
}

enum AmbientArtStyle: String, CaseIterable, Identifiable {
    case cover = "cover"
    case vinyl = "vinyl"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cover: return "Cover"
        case .vinyl: return "Vinyl"
        }
    }

    var icon: String {
        switch self {
        case .cover: return "photo"
        case .vinyl: return "opticaldisc"
        }
    }
}
