import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ScreenQRStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingURLs: [URL]

    @State private var qrPayload = "https://jxngrx.com"
    @State private var barcodeKind: BarcodeKind = .qr
    @State private var qrFG: Color = .black
    @State private var qrBG: Color = .white
    @State private var qrImage: CGImage?
    @State private var wifiSSID = ""
    @State private var wifiPassword = ""
    @State private var pickedColorHex = ""
    @State private var pickedColorValues: ColorValues?
    @State private var scannedCodes: [String] = []
    @State private var ocrText = ""
    @State private var delaySeconds = 0
    @State private var statusMessage = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Screen & QR",
                    subtitle: "Read text on screen, take screenshots and make QR codes.",
                    symbol: ToolCategory.screenQR.symbol,
                    color: ToolCategory.screenQR.color
                )

                // Quick actions row
                HStack(spacing: 10) {
                    quickButton("Read screen text", symbol: "text.viewfinder", color: .blue) {
                        AppDelegate.shared?.readScreen()
                    }
                    quickButton("Pick a color", symbol: "eyedropper.halffull", color: .orange) {
                        ScreenQREngine.pickScreenColor { color in
                            guard let color else { return }
                            let srgb = color.usingColorSpace(.sRGB) ?? color
                            let v = colorValues(from: RGBA(r: srgb.redComponent, g: srgb.greenComponent, b: srgb.blueComponent, a: srgb.alphaComponent))
                            pickedColorValues = v
                            pickedColorHex = v.hex
                            AppDelegate.shared?.publish(v.hex)
                            statusMessage = "Copied \(v.hex) to clipboard."
                        }
                    }
                    quickButton("Pin copied image", symbol: "pin.fill", color: .pink) {
                        if let img = NSImage(pasteboard: .general) {
                            AppDelegate.shared?.pinImage(img, title: "Pinned Image")
                            statusMessage = "Pinned image floating on screen."
                        } else {
                            statusMessage = "Copy an image first to pin it."
                        }
                    }
                }

                // Subtool chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .screenQR)) { tool in
                            Button {
                                selectedTool = tool.id
                                statusMessage = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.screenQR.color : Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                switch selectedTool {
                case .qrGenerator:
                    qrGeneratorCard
                case .qrScanner:
                    qrScannerCard
                case .fileOCR:
                    fileOCRCard
                case .screenshotCapture:
                    screenshotCard
                case .screenColorPicker:
                    colorPickerCard
                case .pinFloatingImage:
                    StudioDropZone(
                        title: "Drop an image to keep it on top",
                        subtitle: "It stays above other windows until you close it.",
                        symbol: "pin.circle.fill",
                        accent: .pink,
                        allowedTypes: [.image]
                    ) { urls in
                        for u in urls {
                            if let img = NSImage(contentsOf: u) {
                                AppDelegate.shared?.pinImage(img, title: u.lastPathComponent)
                            }
                        }
                        statusMessage = "Pinned \(urls.count) window(s)."
                    }
                default:
                    qrGeneratorCard
                }

                if !statusMessage.isEmpty {
                    HStack {
                        Image(systemName: "info.circle.fill").foregroundStyle(JeroxInk.accent)
                        Text(statusMessage).font(.system(size: 12.5))
                        Spacer()
                    }.padding(12).glassCard(radius: 12, padded: false)
                }
            }
            .padding(24)
        }
        .onAppear {
            regenerateQR()
            if let text = incomingURLs.first?.path, !text.isEmpty {
                // ignore file URLs for QR unless explicitly dragged
                _ = text
            }
        }
    }

    private func quickButton(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                CategoryBadge(symbol: symbol, color: color, size: 28)
                Text(title).font(.system(size: 12.5, weight: .semibold))
                Spacer(minLength: 0)
            }
            .padding(10)
            .glassCard(radius: 14, padded: false)
        }
        .buttonStyle(.plain)
    }

    private var qrGeneratorCard: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Code Type", selection: $barcodeKind) {
                    ForEach(BarcodeKind.allCases) { k in Text(k.rawValue).tag(k) }
                }
                MonoEditor(text: $qrPayload, placeholder: "URL, text, or payload…", minHeight: 90)
                DisclosureGroup("Quick Wi-Fi QR Builder") {
                    VStack(spacing: 8) {
                        TextField("Network Name (SSID)", text: $wifiSSID).textFieldStyle(.roundedBorder)
                        TextField("Password", text: $wifiPassword).textFieldStyle(.roundedBorder)
                        Button("Build Wi-Fi Payload") {
                            qrPayload = "WIFI:T:WPA;S:\(wifiSSID);P:\(wifiPassword);;"
                            barcodeKind = .qr
                            regenerateQR()
                        }.buttonStyle(.bordered).controlSize(.small)
                    }.padding(.top, 6)
                }
                HStack(spacing: 16) {
                    ColorPicker("Foreground", selection: $qrFG)
                    ColorPicker("Background", selection: $qrBG)
                }
            }
            .frame(maxWidth: .infinity)
            .glassCard()

            VStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(qrBG)
                    if let qrImage {
                        Image(nsImage: NSImage(cgImage: qrImage, size: NSSize(width: qrImage.width, height: qrImage.height)))
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(12)
                    } else {
                        Text("Enter text to generate").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 220, height: 220)
                HStack {
                    Button("Copy") {
                        guard let qrImage else { return }
                        let ns = NSImage(cgImage: qrImage, size: NSSize(width: qrImage.width, height: qrImage.height))
                        NSPasteboard.general.clearContents(); NSPasteboard.general.writeObjects([ns])
                        statusMessage = "Copied barcode image."
                    }.buttonStyle(.bordered).controlSize(.small)
                    Button("Save PNG…") {
                        guard let qrImage, let data = ImageEngine.encode(qrImage, format: .png) else { return }
                        _ = saveDataPanel(data: data, defaultName: "jerox-code.png", contentTypes: [.png])
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.screenQR.color))
                }
            }
            .glassCard()
        }
        .onChange(of: qrPayload) { _, _ in regenerateQR() }
        .onChange(of: barcodeKind) { _, _ in regenerateQR() }
        .onChange(of: qrFG) { _, _ in regenerateQR() }
        .onChange(of: qrBG) { _, _ in regenerateQR() }
    }

    private var qrScannerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudioDropZone(
                title: "Drop an image with a QR code or barcode",
                subtitle: "QR, EAN, Code 128, Aztec and PDF417",
                symbol: "barcode.viewfinder",
                accent: ToolCategory.screenQR.color,
                allowedTypes: [.image]
            ) { urls in
                guard let first = urls.first, let cg = ImageEngine.loadCGImage(from: first) else { return }
                scannedCodes = ScreenQREngine.scanBarcodes(in: cg)
                statusMessage = scannedCodes.isEmpty ? "No barcode detected." : "Found \(scannedCodes.count) code(s)."
            }
            ForEach(Array(scannedCodes.enumerated()), id: \.offset) { _, code in
                HStack {
                    Text(code).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                    Spacer()
                    CopyActionButton(text: code)
                }.glassCard(radius: 12)
            }
        }
    }

    private var fileOCRCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            StudioDropZone(
                title: "Drop an image to read its text",
                subtitle: "Runs on this Mac.",
                symbol: "doc.text.image",
                accent: ToolCategory.screenQR.color,
                allowedTypes: [.image]
            ) { urls in
                guard let first = urls.first, let cg = ImageEngine.loadCGImage(from: first) else { return }
                ocrText = readText(cg)
                statusMessage = ocrText.isEmpty ? "No text detected." : "Extracted \(ocrText.count) characters."
            }
            HStack { Spacer(); CopyActionButton(text: ocrText) }
            MonoEditor(text: $ocrText, placeholder: "Recognized text will appear here…", editable: false, minHeight: 180)
        }
    }

    private var screenshotCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Stepper("Countdown Delay: \(delaySeconds)s", value: $delaySeconds, in: 0...10)
            HStack(spacing: 10) {
                ForEach([("Region", "region"), ("Window", "window"), ("Full Screen", "full")], id: \.1) { title, mode in
                    Button(title) {
                        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("Jerox-\(Int(Date().timeIntervalSince1970)).png")
                        DispatchQueue.global(qos: .userInitiated).async {
                            let res = ScreenQREngine.captureScreenshot(mode: mode, delaySeconds: delaySeconds, outputURL: tmp)
                            DispatchQueue.main.async {
                                switch res {
                                case .success(let url):
                                    if let img = NSImage(contentsOf: url) {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.writeObjects([img])
                                        statusMessage = "Captured to clipboard & \(url.lastPathComponent)."
                                    }
                                case .failure(let err):
                                    statusMessage = err.message
                                }
                            }
                        }
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.screenQR.color))
                }
            }
        }
        .glassCard()
    }

    private var colorPickerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Use the color picker above to pick a color from the screen.").foregroundStyle(.secondary)
            if let v = pickedColorValues {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 12).fill(Color(red: v.rgba.r, green: v.rgba.g, blue: v.rgba.b)).frame(width: 72, height: 72)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach([("HEX", v.hex), ("RGB", v.rgb), ("HSL", v.hsl), ("OKLCH", v.oklch), ("SwiftUI", v.swiftUI)], id: \.0) { k, val in
                            HStack {
                                Text(k).font(.caption.bold()).foregroundStyle(.secondary).frame(width: 56, alignment: .leading)
                                Text(val).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                                Spacer()
                                CopyActionButton(title: "Copy", text: val)
                            }
                        }
                    }
                }
            }
        }
        .glassCard()
    }

    private func regenerateQR() {
        qrImage = ScreenQREngine.generateBarcode(
            payload: qrPayload,
            kind: barcodeKind,
            foreground: NSColor(qrFG),
            background: NSColor(qrBG),
            scale: 12
        )
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { ScreenQRStudioView(selectedTool: $state.tool, incomingURLs: $state.files) }
}
