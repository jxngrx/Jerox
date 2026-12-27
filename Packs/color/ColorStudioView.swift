import AppKit
import SwiftUI

struct ColorStudioView: View {
    @Binding var selectedTool: ToolID

    @State private var baseColor = Color(red: 0.04, green: 0.52, blue: 1.0)
    @State private var fgColor = Color.white
    @State private var bgColor = Color(red: 0.06, green: 0.09, blue: 0.16)
    @State private var gradA = Color(red: 0.04, green: 0.52, blue: 1.0)
    @State private var gradB = Color(red: 0.56, green: 0.28, blue: 0.98)
    @State private var gradAngle: Double = 135
    @State private var pxValue = "16"
    @State private var baseRem = "16"
    @State private var ratioW = "1920"
    @State private var ratioH = "1080"
    @State private var fontQuery = ""
    @State private var fontSample = "The quick brown fox jumps over the lazy dog 0123456789"
    private let allFonts = NSFontManager.shared.availableFontFamilies.sorted()

    private func rgbaOf(_ color: Color) -> RGBA {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .systemBlue
        return RGBA(r: ns.redComponent, g: ns.greenComponent, b: ns.blueComponent, a: ns.alphaComponent)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Color",
                    subtitle: "Convert colors, check contrast and build palettes.",
                    symbol: ToolCategory.color.symbol,
                    color: ToolCategory.color.color,
                    trailing: AnyView(
                        Button {
                            ScreenQREngine.pickScreenColor { c in
                                if let c { baseColor = Color(nsColor: c) }
                            }
                        } label: { Label("Eyedropper", systemImage: "eyedropper") }
                        .buttonStyle(.bordered).controlSize(.small)
                    )
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .color)) { tool in
                            Button { selectedTool = tool.id } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.color.color : Color.primary.opacity(0.06), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }
                }

                switch selectedTool {
                case .colorConvert:
                    let vals = colorValues(from: rgbaOf(baseColor))
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 16) {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(baseColor).frame(width: 96, height: 96)
                            VStack(alignment: .leading, spacing: 8) {
                                ColorPicker("Pick Color", selection: $baseColor)
                                Text(vals.hex.uppercased()).font(.system(size: 24, weight: .bold, design: .monospaced)).textSelection(.enabled)
                            }
                        }
                        ForEach([
                            ("HEX", vals.hex), ("RGB", vals.rgb), ("HSL", vals.hsl),
                            ("HSV", vals.hsv), ("CMYK", vals.cmyk), ("OKLCH", vals.oklch),
                            ("SwiftUI", vals.swiftUI), ("NSColor", vals.nsColor),
                        ], id: \.0) { label, code in
                            HStack {
                                Text(label).font(.caption.bold()).foregroundStyle(.secondary).frame(width: 72, alignment: .leading)
                                Text(code).font(.system(size: 12.5, design: .monospaced)).textSelection(.enabled)
                                Spacer()
                                CopyActionButton(title: "Copy", text: code)
                            }
                            Divider()
                        }
                    }.glassCard()

                case .colorContrast:
                    let ratio = wcagContrastRatio(rgbaOf(fgColor), rgbaOf(bgColor))
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 24) {
                            ColorPicker("Foreground", selection: $fgColor)
                            ColorPicker("Background", selection: $bgColor)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Sample headline").font(.title2.bold())
                            Text("Sample body text in these two colors.").font(.body)
                        }
                        .foregroundStyle(fgColor)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(24)
                        .background(bgColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        HStack(spacing: 10) {
                            StatPill(label: "Ratio", value: String(format: "%.2f : 1", ratio), tint: ToolCategory.color.color)
                            StatPill(label: "AA Normal", value: ratio >= 4.5 ? "PASS" : "FAIL", tint: ratio >= 4.5 ? .green : .red)
                            StatPill(label: "AAA Normal", value: ratio >= 7.0 ? "PASS" : "FAIL", tint: ratio >= 7.0 ? .green : .red)
                            StatPill(label: "AA Large", value: ratio >= 3.0 ? "PASS" : "FAIL", tint: ratio >= 3.0 ? .green : .red)
                        }
                    }.glassCard()

                case .colorPalette:
                    let scale = generateShadeScale(rgbaOf(baseColor))
                    let cssVars = scale.map { "  --brand-\($0.step): \($0.hex);" }.joined(separator: "\n")
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            ColorPicker("Base Color (500)", selection: $baseColor)
                            Spacer()
                            CopyActionButton(title: "Copy CSS Vars", text: ":root {\n\(cssVars)\n}")
                        }
                        HStack(spacing: 4) {
                            ForEach(scale, id: \.step) { s in
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(red: s.color.r, green: s.color.g, blue: s.color.b))
                                        .frame(height: 84)
                                    Text("\(s.step)").font(.caption2.bold())
                                    Text(s.hex).font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }.glassCard()

                case .colorGradient:
                    let aHex = colorValues(from: rgbaOf(gradA)).hex
                    let bHex = colorValues(from: rgbaOf(gradB)).hex
                    let css = "background: linear-gradient(\(Int(gradAngle))deg, \(aHex), \(bHex));"
                    let swift = "LinearGradient(colors: [\(colorValues(from: rgbaOf(gradA)).swiftUI), \(colorValues(from: rgbaOf(gradB)).swiftUI)], startPoint: .topLeading, endPoint: .bottomTrailing)"
                    VStack(alignment: .leading, spacing: 14) {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(LinearGradient(colors: [gradA, gradB], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(height: 160)
                        HStack(spacing: 20) {
                            ColorPicker("Start", selection: $gradA)
                            ColorPicker("End", selection: $gradB)
                            VStack(alignment: .leading) {
                                Text("Angle: \(Int(gradAngle))°").font(.caption)
                                Slider(value: $gradAngle, in: 0...360).frame(width: 140)
                            }
                        }
                        HStack { Text(css).font(.system(size: 12, design: .monospaced)).textSelection(.enabled); Spacer(); CopyActionButton(title: "CSS", text: css) }
                        HStack { Text(swift).font(.system(size: 11.5, design: .monospaced)).lineLimit(2).textSelection(.enabled); Spacer(); CopyActionButton(title: "SwiftUI", text: swift) }
                    }.glassCard()

                case .colorUnits:
                    let px = Double(pxValue) ?? 16
                    let root = max(1, Double(baseRem) ?? 16)
                    let rw = Int(ratioW) ?? 1920, rh = Int(ratioH) ?? 1080
                    let simp = aspectRatioSimplify(width: rw, height: rh)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            TextField("px", text: $pxValue).textFieldStyle(.roundedBorder).frame(width: 100)
                            TextField("Root (px)", text: $baseRem).textFieldStyle(.roundedBorder).frame(width: 100)
                            StatPill(label: "rem", value: String(format: "%.3frem", px / root), tint: ToolCategory.color.color)
                            StatPill(label: "pt", value: String(format: "%.2fpt", px * 0.75), tint: .blue)
                        }
                        Divider()
                        HStack(spacing: 12) {
                            TextField("Width", text: $ratioW).textFieldStyle(.roundedBorder).frame(width: 100)
                            Text("×")
                            TextField("Height", text: $ratioH).textFieldStyle(.roundedBorder).frame(width: 100)
                            StatPill(label: "Ratio", value: "\(simp.0):\(simp.1)", tint: .purple)
                        }
                    }.glassCard()

                case .fontBrowser:
                    let filtered = fontQuery.isEmpty ? allFonts : allFonts.filter { $0.localizedCaseInsensitiveContains(fontQuery) }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            TextField("Filter \(allFonts.count) system fonts…", text: $fontQuery).textFieldStyle(.roundedBorder)
                            TextField("Preview text", text: $fontSample).textFieldStyle(.roundedBorder)
                        }
                        ForEach(filtered.prefix(40), id: \.self) { family in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(family).font(.caption.bold()).foregroundStyle(.secondary)
                                    Text(fontSample).font(.custom(family, size: 18)).lineLimit(1)
                                }
                                Spacer()
                                CopyActionButton(title: "Copy", text: family)
                            }
                            Divider()
                        }
                    }.glassCard()

                default: EmptyView()
                }
            }
            .padding(24)
        }
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { ColorStudioView(selectedTool: $state.tool) }
}
