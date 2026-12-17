import AppKit
import CoreText
import SwiftUI

enum AppFontStyle: String, CaseIterable, Identifiable {
    case roboto = "roboto"
    case sfPro = "sfpro"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .roboto: return "Roboto"
        case .sfPro: return "SF Pro"
        }
    }

    var displayLabel: String {
        switch self {
        case .roboto: return "Roboto (YouTube Music)"
        case .sfPro: return "SF Pro (macOS Native)"
        }
    }
}

enum AppFont {
    static func registerBundledFonts() {
        guard let fontsDir = Bundle.main.resourceURL?.appendingPathComponent("Fonts") else { return }
        for file in ["Roboto-Regular.ttf", "Roboto-Medium.ttf", "Roboto-Bold.ttf"] {
            let url = fontsDir.appendingPathComponent(file) as CFURL
            CTFontManagerRegisterFontsForURL(url, .process, nil)
        }
    }

    static func roboto(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .bold, .heavy, .black:
            name = "Roboto-Bold"
        case .semibold, .medium:
            name = "Roboto-Medium"
        default:
            name = "Roboto-Regular"
        }
        return .custom(name, size: size)
    }

    static func styled(_ size: CGFloat, weight: Font.Weight = .regular, style: AppFontStyle) -> Font {
        switch style {
        case .roboto:
            return roboto(size, weight: weight)
        case .sfPro:
            return .system(size: size, weight: weight)
        }
    }
}

struct RGBTriplet: Equatable {
    let r: Double
    let g: Double
    let b: Double

    var simdFloat3: SIMD3<Float> {
        SIMD3<Float>(
            Float(max(0, min(1, r / 255.0))),
            Float(max(0, min(1, g / 255.0))),
            Float(max(0, min(1, b / 255.0)))
        )
    }

    var color: Color {
        Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    var rgbString: String {
        "\(Int(r.rounded())), \(Int(g.rounded())), \(Int(b.rounded()))"
    }

    func hueShifted(degrees: Double, satScale: Double = 1.0, valScale: Double = 1.0) -> RGBTriplet {
        let (h, s, v) = Self.rgbToHsv(r: r, g: g, b: b)
        let nh = (h + degrees).truncatingRemainder(dividingBy: 360.0)
        let wrappedH = nh < 0 ? nh + 360.0 : nh
        let ns = max(0.18, min(0.95, s * satScale))
        let nv = max(0.22, min(0.96, v * valScale))
        return Self.hsvToRgb(h: wrappedH, s: ns, v: nv)
    }

    static func rgbToHsv(r: Double, g: Double, b: Double) -> (h: Double, s: Double, v: Double) {
        let rn = max(0, min(1, r / 255.0))
        let gn = max(0, min(1, g / 255.0))
        let bn = max(0, min(1, b / 255.0))
        let maxC = max(rn, gn, bn)
        let minC = min(rn, gn, bn)
        let delta = maxC - minC
        var h = 0.0
        if delta > 0.0001 {
            if maxC == rn {
                h = 60.0 * (((gn - bn) / delta).truncatingRemainder(dividingBy: 6.0))
            } else if maxC == gn {
                h = 60.0 * (((bn - rn) / delta) + 2.0)
            } else {
                h = 60.0 * (((rn - gn) / delta) + 4.0)
            }
            if h < 0 { h += 360.0 }
        }
        let s = maxC > 0.0001 ? delta / maxC : 0.0
        return (h, s, maxC)
    }

    static func hsvToRgb(h: Double, s: Double, v: Double) -> RGBTriplet {
        let c = v * s
        let x = c * (1.0 - abs(((h / 60.0).truncatingRemainder(dividingBy: 2.0)) - 1.0))
        let m = v - c
        let (rp, gp, bp): (Double, Double, Double)
        switch h {
        case 0..<60: (rp, gp, bp) = (c, x, 0)
        case 60..<120: (rp, gp, bp) = (x, c, 0)
        case 120..<180: (rp, gp, bp) = (0, c, x)
        case 180..<240: (rp, gp, bp) = (0, x, c)
        case 240..<300: (rp, gp, bp) = (x, 0, c)
        default: (rp, gp, bp) = (c, 0, x)
        }
        return RGBTriplet(
            r: max(0, min(255, (rp + m) * 255.0)),
            g: max(0, min(255, (gp + m) * 255.0)),
            b: max(0, min(255, (bp + m) * 255.0))
        )
    }
}

struct AlbumPalette: Equatable {
    let accentR: Double
    let accentG: Double
    let accentB: Double
    let bgTopHex: String
    let bgBottomHex: String
    let artworkUrl: String?
    /// Four distinct calibrated swatches for the Metal fluid mesh shader:
    /// [0] primary vibrant, [1] secondary harmonic, [2] tertiary highlight, [3] deep anchor.
    let meshColors: [RGBTriplet]

    var accentRGBString: String {
        "\(Int(accentR.rounded())), \(Int(accentG.rounded())), \(Int(accentB.rounded()))"
    }

    var accentColor: Color {
        Color(red: accentR / 255.0, green: accentG / 255.0, blue: accentB / 255.0)
    }

    var secondaryAccentColor: Color {
        (meshColors.count > 1 ? meshColors[1] : RGBTriplet(r: accentR, g: accentG, b: accentB)).color
    }

    var tertiaryAccentColor: Color {
        (meshColors.count > 2 ? meshColors[2] : RGBTriplet(r: accentR, g: accentG, b: accentB)).color
    }

    var bgTopColor: Color {
        Self.color(fromHex: bgTopHex)
    }

    var bgBottomColor: Color {
        Self.color(fromHex: bgBottomHex)
    }

    static let defaultGlass = AlbumPalette.fromSwatches(
        primary: RGBTriplet(r: 244, g: 63, b: 108),
        secondary: RGBTriplet(r: 146, g: 72, b: 242),
        tertiary: RGBTriplet(r: 255, g: 130, b: 92),
        deep: RGBTriplet(r: 34, g: 16, b: 36),
        artworkUrl: nil
    )

    private static let fallbacks: [AlbumPalette] = [
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 244, g: 63, b: 108),
            secondary: RGBTriplet(r: 142, g: 74, b: 238),
            tertiary: RGBTriplet(r: 252, g: 138, b: 96),
            deep: RGBTriplet(r: 38, g: 16, b: 32),
            artworkUrl: nil
        ),
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 112, g: 124, b: 255),
            secondary: RGBTriplet(r: 46, g: 184, b: 245),
            tertiary: RGBTriplet(r: 186, g: 98, b: 255),
            deep: RGBTriplet(r: 20, g: 24, b: 56),
            artworkUrl: nil
        ),
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 46, g: 184, b: 245),
            secondary: RGBTriplet(r: 45, g: 204, b: 166),
            tertiary: RGBTriplet(r: 108, g: 128, b: 255),
            deep: RGBTriplet(r: 14, g: 34, b: 52),
            artworkUrl: nil
        ),
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 245, g: 158, b: 66),
            secondary: RGBTriplet(r: 232, g: 78, b: 102),
            tertiary: RGBTriplet(r: 248, g: 204, b: 92),
            deep: RGBTriplet(r: 42, g: 24, b: 16),
            artworkUrl: nil
        ),
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 45, g: 204, b: 156),
            secondary: RGBTriplet(r: 46, g: 156, b: 238),
            tertiary: RGBTriplet(r: 138, g: 222, b: 118),
            deep: RGBTriplet(r: 14, g: 38, b: 32),
            artworkUrl: nil
        ),
        AlbumPalette.fromSwatches(
            primary: RGBTriplet(r: 186, g: 112, b: 252),
            secondary: RGBTriplet(r: 244, g: 74, b: 148),
            tertiary: RGBTriplet(r: 96, g: 158, b: 255),
            deep: RGBTriplet(r: 32, g: 18, b: 50),
            artworkUrl: nil
        ),
    ]

    static func fallback(seed: String, artworkUrl: String?) -> AlbumPalette {
        var hash = 0
        for scalar in seed.unicodeScalars {
            hash = (hash &* 31) &+ Int(scalar.value)
        }
        let chosen = fallbacks[abs(hash) % fallbacks.count]
        return AlbumPalette(
            accentR: chosen.accentR,
            accentG: chosen.accentG,
            accentB: chosen.accentB,
            bgTopHex: chosen.bgTopHex,
            bgBottomHex: chosen.bgBottomHex,
            artworkUrl: artworkUrl,
            meshColors: chosen.meshColors
        )
    }

    static func calibrated(r: Double, g: Double, b: Double, artworkUrl: String?) -> AlbumPalette {
        let primary = calibrateVibrant(RGBTriplet(r: r, g: g, b: b))
        let secondary = primary.hueShifted(degrees: 44, satScale: 0.96, valScale: 0.90)
        let tertiary = primary.hueShifted(degrees: -38, satScale: 0.90, valScale: 0.86)
        let deep = RGBTriplet(
            r: primary.r * 0.24 + 10.0,
            g: primary.g * 0.24 + 10.0,
            b: primary.b * 0.28 + 16.0
        )
        return fromSwatches(
            primary: primary,
            secondary: secondary,
            tertiary: tertiary,
            deep: deep,
            artworkUrl: artworkUrl
        )
    }

    static func fromSwatches(
        primary rawPrimary: RGBTriplet,
        secondary rawSecondary: RGBTriplet,
        tertiary rawTertiary: RGBTriplet,
        deep rawDeep: RGBTriplet,
        artworkUrl: String?
    ) -> AlbumPalette {
        let primary = calibrateVibrant(rawPrimary)
        let secondary = calibrateMeshColor(rawSecondary)
        let tertiary = calibrateMeshColor(rawTertiary)
        let deep = RGBTriplet(
            r: max(8.0, min(92.0, rawDeep.r)),
            g: max(8.0, min(92.0, rawDeep.g)),
            b: max(12.0, min(110.0, rawDeep.b))
        )

        let topR = primary.r * 0.21 + 11.0
        let topG = primary.g * 0.21 + 10.0
        let topB = primary.b * 0.23 + 15.0

        let botR = deep.r * 0.28 + 7.0
        let botG = deep.g * 0.28 + 7.0
        let botB = deep.b * 0.34 + 11.0

        return AlbumPalette(
            accentR: primary.r,
            accentG: primary.g,
            accentB: primary.b,
            bgTopHex: hex(topR, topG, topB),
            bgBottomHex: hex(botR, botG, botB),
            artworkUrl: artworkUrl,
            meshColors: [primary, secondary, tertiary, deep]
        )
    }

    func applyingAccentOverride(_ mode: AccentColorMode) -> AlbumPalette {
        guard let (fr, fg, fb) = mode.fixedRGB else { return self }
        let topR = fr * 0.20 + 11.0
        let topG = fg * 0.20 + 10.0
        let topB = fb * 0.22 + 15.0
        return AlbumPalette(
            accentR: fr,
            accentG: fg,
            accentB: fb,
            bgTopHex: Self.hex(topR, topG, topB),
            bgBottomHex: bgBottomHex,
            artworkUrl: artworkUrl,
            meshColors: meshColors
        )
    }

    private static func calibrateVibrant(_ c: RGBTriplet) -> RGBTriplet {
        let maxC = max(c.r, c.g, c.b, 1.0)
        let boost = maxC < 158.0 ? (180.0 / maxC) : 1.0
        return RGBTriplet(
            r: min(255.0, max(40.0, c.r * boost)),
            g: min(255.0, max(40.0, c.g * boost)),
            b: min(255.0, max(40.0, c.b * boost))
        )
    }

    private static func calibrateMeshColor(_ c: RGBTriplet) -> RGBTriplet {
        let maxC = max(c.r, c.g, c.b, 1.0)
        let boost = maxC < 125.0 ? (150.0 / maxC) : (maxC > 235.0 ? (225.0 / maxC) : 1.0)
        return RGBTriplet(
            r: min(245.0, max(28.0, c.r * boost)),
            g: min(245.0, max(28.0, c.g * boost)),
            b: min(245.0, max(28.0, c.b * boost))
        )
    }

    private static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        let ri = max(0, min(255, Int(r.rounded())))
        let gi = max(0, min(255, Int(g.rounded())))
        let bi = max(0, min(255, Int(b.rounded())))
        return String(format: "#%02x%02x%02x", ri, gi, bi)
    }

    private static func color(fromHex hex: String) -> Color {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else {
            return Color(red: 0.06, green: 0.06, blue: 0.09)
        }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

final class ArtworkPaletteExtractor {
    private var cache: [String: (palette: AlbumPalette, image: NSImage?)] = [:]
    private let session: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 7
        self.session = URLSession(configuration: cfg)
    }

    /// Upgrade low-resolution YouTube Music cover URLs (e.g. `=w226-h226-l90-rj`)
    /// to crisp 800x800 Retina artwork for Split Stage and Ambient Cover Focus.
    static func highResArtworkURL(from raw: String) -> String {
        if raw.contains("googleusercontent.com") || raw.contains("ggpht.com") {
            if let regex = try? NSRegularExpression(pattern: "=w\\d+-h\\d+[^&\\s]*", options: [.caseInsensitive]) {
                let range = NSRange(raw.startIndex..., in: raw)
                if regex.firstMatch(in: raw, options: [], range: range) != nil {
                    return regex.stringByReplacingMatches(in: raw, options: [], range: range, withTemplate: "=w800-h800-l90-rj")
                }
            }
        }
        if raw.contains("i.ytimg.com/vi/") && raw.hasSuffix("/hqdefault.jpg") {
            return raw.replacingOccurrences(of: "/hqdefault.jpg", with: "/sddefault.jpg")
        }
        return raw
    }

    func extract(artworkUrl: String?, seed: String) async -> (palette: AlbumPalette, image: NSImage?) {
        guard let urlStr = artworkUrl, !urlStr.isEmpty else {
            return (AlbumPalette.fallback(seed: seed, artworkUrl: nil), nil)
        }

        if let cached = cache[urlStr] {
            return cached
        }

        let preferredStr = Self.highResArtworkURL(from: urlStr)
        let candidateURLs = preferredStr == urlStr ? [urlStr] : [preferredStr, urlStr]

        var fetchedImage: NSImage? = nil
        for candidate in candidateURLs {
            guard let url = URL(string: candidate) else { continue }
            do {
                var req = URLRequest(url: url)
                req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.3 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await session.data(for: req)
                if let http = response as? HTTPURLResponse,
                   (200..<300).contains(http.statusCode),
                   let image = NSImage(data: data),
                   image.size.width > 0
                {
                    fetchedImage = image
                    break
                }
            } catch {
                continue
            }
        }

        guard let image = fetchedImage else {
            return (AlbumPalette.fallback(seed: seed, artworkUrl: urlStr), nil)
        }

        let palette = Self.samplePalette(from: image, artworkUrl: urlStr)
            ?? AlbumPalette.fallback(seed: seed, artworkUrl: urlStr)

        if cache.count > 48 {
            cache.removeAll()
        }
        cache[urlStr] = (palette, image)
        return (palette, image)
    }

    private struct HueBucket {
        var rSum: Double = 0
        var gSum: Double = 0
        var bSum: Double = 0
        var weightSum: Double = 0
        var count: Int = 0

        var average: RGBTriplet {
            guard weightSum > 0 else { return RGBTriplet(r: 120, g: 120, b: 140) }
            return RGBTriplet(r: rSum / weightSum, g: gSum / weightSum, b: bSum / weightSum)
        }

        var score: Double {
            guard count > 0, weightSum > 0 else { return 0 }
            let avg = average
            let (_, s, v) = RGBTriplet.rgbToHsv(r: avg.r, g: avg.g, b: avg.b)
            let midToneBonus = max(0.25, 1.0 - abs(v - 0.56))
            return (0.18 + s * 2.4) * midToneBonus * sqrt(Double(count))
        }
    }

    static func samplePalette(from image: NSImage, artworkUrl: String) -> AlbumPalette? {
        let sampleSize = 24
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: sampleSize,
            pixelsHigh: sampleSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: sampleSize * 4,
            bitsPerPixel: 32
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            ctx.imageInterpolation = .medium
            image.draw(
                in: NSRect(x: 0, y: 0, width: sampleSize, height: sampleSize),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        var buckets = Array(repeating: HueBucket(), count: 12)
        var fallbackBucket = HueBucket()
        var deepR = 0.0, deepG = 0.0, deepB = 0.0, deepWeight = 0.0

        for y in 0..<sampleSize {
            for x in 0..<sampleSize {
                guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                let r = Double(color.redComponent) * 255.0
                let g = Double(color.greenComponent) * 255.0
                let b = Double(color.blueComponent) * 255.0

                let (h, sat, val) = RGBTriplet.rgbToHsv(r: r, g: g, b: b)
                let lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0

                // Track dark-rich anchor colors
                if lum < 0.42 {
                    let dw = (0.45 - lum) * (0.4 + sat)
                    deepR += r * dw
                    deepG += g * dw
                    deepB += b * dw
                    deepWeight += dw
                }

                // Skip clipped pure black/white borders for vibrant swatch clustering
                let w = 0.15 + sat * 2.6 * max(0.15, 1.0 - abs(lum - 0.50))
                fallbackBucket.rSum += r * w
                fallbackBucket.gSum += g * w
                fallbackBucket.bSum += b * w
                fallbackBucket.weightSum += w
                fallbackBucket.count += 1

                if sat >= 0.14 && val >= 0.14 && val <= 0.98 {
                    let idx = min(11, max(0, Int(h / 30.0)))
                    buckets[idx].rSum += r * w
                    buckets[idx].gSum += g * w
                    buckets[idx].bSum += b * w
                    buckets[idx].weightSum += w
                    buckets[idx].count += 1
                }
            }
        }

        guard fallbackBucket.weightSum > 0 else { return nil }

        let rankedIndices = (0..<12)
            .filter { buckets[$0].count >= 2 }
            .sorted { buckets[$0].score > buckets[$1].score }

        let primaryRaw: RGBTriplet
        let primaryBucketIdx: Int
        if let first = rankedIndices.first {
            primaryBucketIdx = first
            primaryRaw = buckets[first].average
        } else {
            primaryBucketIdx = -1
            primaryRaw = fallbackBucket.average
        }

        func circularBucketDistance(_ a: Int, _ b: Int) -> Int {
            let diff = abs(a - b)
            return min(diff, 12 - diff)
        }

        // Secondary: distinct hue (>= 2 buckets / ~60 deg away) for lush multi-tone liquid mesh
        let secondaryRaw: RGBTriplet
        let secondaryBucketIdx: Int
        if primaryBucketIdx >= 0,
           let second = rankedIndices.first(where: { circularBucketDistance($0, primaryBucketIdx) >= 2 })
        {
            secondaryBucketIdx = second
            secondaryRaw = buckets[second].average
        } else {
            secondaryBucketIdx = -1
            secondaryRaw = primaryRaw.hueShifted(degrees: 46, satScale: 0.94, valScale: 0.88)
        }

        // Tertiary: third distinct hue or harmonic counter-complement
        let tertiaryRaw: RGBTriplet
        if primaryBucketIdx >= 0,
           let third = rankedIndices.first(where: {
               circularBucketDistance($0, primaryBucketIdx) >= 2 &&
               (secondaryBucketIdx < 0 || circularBucketDistance($0, secondaryBucketIdx) >= 2)
           })
        {
            tertiaryRaw = buckets[third].average
        } else {
            tertiaryRaw = primaryRaw.hueShifted(degrees: -42, satScale: 0.90, valScale: 0.84)
        }

        let deepRaw: RGBTriplet
        if deepWeight > 0.01 {
            deepRaw = RGBTriplet(
                r: (deepR / deepWeight) * 0.72 + primaryRaw.r * 0.14,
                g: (deepG / deepWeight) * 0.72 + primaryRaw.g * 0.14,
                b: (deepB / deepWeight) * 0.72 + primaryRaw.b * 0.18
            )
        } else {
            deepRaw = RGBTriplet(
                r: primaryRaw.r * 0.24 + 10.0,
                g: primaryRaw.g * 0.24 + 10.0,
                b: primaryRaw.b * 0.28 + 16.0
            )
        }

        return AlbumPalette.fromSwatches(
            primary: primaryRaw,
            secondary: secondaryRaw,
            tertiary: tertiaryRaw,
            deep: deepRaw,
            artworkUrl: artworkUrl
        )
    }
}
