import Foundation

// MARK: - Color Space Math (RGB, HSL, HSV, CMYK, OKLCH, Contrast)

struct ColorValues {
    var rgba: RGBA
    var hex: String
    var rgb: String
    var hsl: String
    var hsv: String
    var cmyk: String
    var oklch: String
    var swiftUI: String
    var nsColor: String
}

func colorValues(from rgba: RGBA) -> ColorValues {
    let r = max(0, min(1, rgba.r))
    let g = max(0, min(1, rgba.g))
    let b = max(0, min(1, rgba.b))
    let a = max(0, min(1, rgba.a))
    func byte(_ v: Double) -> Int { Int((v * 255).rounded()) }
    let hex = a < 0.999
        ? String(format: "#%02x%02x%02x%02x", byte(r), byte(g), byte(b), byte(a))
        : String(format: "#%02x%02x%02x", byte(r), byte(g), byte(b))

    let maxC = max(r, g, b), minC = min(r, g, b), delta = maxC - minC
    var h = 0.0
    if delta > 0.0001 {
        if maxC == r { h = 60 * (((g - b) / delta).truncatingRemainder(dividingBy: 6)) }
        else if maxC == g { h = 60 * ((b - r) / delta + 2) }
        else { h = 60 * ((r - g) / delta + 4) }
    }
    if h < 0 { h += 360 }
    let l = (maxC + minC) / 2
    let sHSL = delta == 0 ? 0 : delta / (1 - abs(2 * l - 1))
    let sHSV = maxC == 0 ? 0 : delta / maxC

    let k = 1 - maxC
    let c = k >= 1 ? 0 : (1 - r - k) / (1 - k)
    let m = k >= 1 ? 0 : (1 - g - k) / (1 - k)
    let y = k >= 1 ? 0 : (1 - b - k) / (1 - k)

    // Linear sRGB -> Oklab -> OKLCH
    func toLinear(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
    let lr = toLinear(r), lg = toLinear(g), lb = toLinear(b)
    let l_ = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb)
    let m_ = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb)
    let s_ = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb)
    let okL = 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_
    let okA = 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_
    let okB = 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
    let okC = sqrt(okA * okA + okB * okB)
    var okH = atan2(okB, okA) * 180 / .pi
    if okH < 0 { okH += 360 }

    return ColorValues(
        rgba: RGBA(r: r, g: g, b: b, a: a),
        hex: hex,
        rgb: a < 0.999 ? String(format: "rgba(%d, %d, %d, %.2f)", byte(r), byte(g), byte(b), a) : "rgb(\(byte(r)), \(byte(g)), \(byte(b)))",
        hsl: String(format: "hsl(%.0f, %.0f%%, %.0f%%)", h, sHSL * 100, l * 100),
        hsv: String(format: "hsv(%.0f, %.0f%%, %.0f%%)", h, sHSV * 100, maxC * 100),
        cmyk: String(format: "cmyk(%.0f%%, %.0f%%, %.0f%%, %.0f%%)", c * 100, m * 100, y * 100, k * 100),
        oklch: String(format: "oklch(%.3f %.3f %.1f)", okL, okC, okH),
        swiftUI: String(format: "Color(red: %.3f, green: %.3f, blue: %.3f)", r, g, b),
        nsColor: String(format: "NSColor(srgbRed: %.3f, green: %.3f, blue: %.3f, alpha: %.2f)", r, g, b, a)
    )
}

func relativeLuminance(_ rgba: RGBA) -> Double {
    func ch(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * ch(rgba.r) + 0.7152 * ch(rgba.g) + 0.0722 * ch(rgba.b)
}

func wcagContrastRatio(_ fg: RGBA, _ bg: RGBA) -> Double {
    let l1 = relativeLuminance(fg)
    let l2 = relativeLuminance(bg)
    let hi = max(l1, l2), lo = min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)
}

func mixColors(_ a: RGBA, _ b: RGBA, t: Double) -> RGBA {
    let p = max(0, min(1, t))
    return RGBA(
        r: a.r + (b.r - a.r) * p,
        g: a.g + (b.g - a.g) * p,
        b: a.b + (b.b - a.b) * p,
        a: a.a + (b.a - a.a) * p
    )
}

func generateShadeScale(_ base: RGBA) -> [(step: Int, color: RGBA, hex: String)] {
    let white = RGBA(r: 1, g: 1, b: 1, a: 1)
    let black = RGBA(r: 0.04, g: 0.05, b: 0.07, a: 1)
    let stops: [(Int, RGBA)] = [
        (50, mixColors(base, white, t: 0.90)),
        (100, mixColors(base, white, t: 0.78)),
        (200, mixColors(base, white, t: 0.60)),
        (300, mixColors(base, white, t: 0.40)),
        (400, mixColors(base, white, t: 0.20)),
        (500, base),
        (600, mixColors(base, black, t: 0.16)),
        (700, mixColors(base, black, t: 0.34)),
        (800, mixColors(base, black, t: 0.52)),
        (900, mixColors(base, black, t: 0.68)),
        (950, mixColors(base, black, t: 0.80)),
    ]
    return stops.map { ($0.0, $0.1, colorValues(from: $0.1).hex) }
}

func aspectRatioSimplify(width: Int, height: Int) -> (Int, Int) {
    guard width > 0, height > 0 else { return (0, 0) }
    func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
    let d = gcd(width, height)
    return (width / d, height / d)
}
