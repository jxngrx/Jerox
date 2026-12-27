import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ImageStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingURLs: [URL]

    @State private var sources: [URL] = []
    @State private var activeIndex = 0
    @State private var previewCG: CGImage?
    @State private var resultCG: CGImage?
    @State private var outputFormat: ImageOutputFormat = .png
    @State private var quality: Double = 0.82
    @State private var stripMetadata = true
    @State private var targetWidth: String = ""
    @State private var targetHeight: String = ""
    @State private var lockAspect = true
    @State private var rotation: Double = 0
    @State private var flipH = false
    @State private var flipV = false
    @State private var cropPreset: ImageCropPreset = .square
    @State private var roundedCrop = false
    @State private var customCropNorm: CGRect? = nil // normalized 0...1 rect over image
    @State private var dragStart: CGPoint? = nil
    @State private var filterPreset: ImageFilterPreset = .none
    @State private var exposure: Double = 0
    @State private var contrast: Double = 1
    @State private var saturation: Double = 1
    @State private var redactFaces = true
    @State private var redactText = true
    @State private var watermarkText = "© Jerox"
    @State private var watermarkOpacity: Double = 0.45
    @State private var watermarkTiled = false
    @State private var stitchMode: ImageStitchMode = .horizontal
    @State private var base64Text = ""
    @State private var metadataRows: [(key: String, value: String)] = []
    @State private var statusMessage = ""
    @State private var busy = false

    private var activeURL: URL? {
        sources.indices.contains(activeIndex) ? sources[activeIndex] : nil
    }

    private var activeImage: CGImage? { resultCG ?? previewCG }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Images",
                    subtitle: "Convert, resize, crop and clean up. Nothing leaves this Mac.",
                    symbol: ToolCategory.image.symbol,
                    color: ToolCategory.image.color,
                    trailing: AnyView(
                        HStack(spacing: 8) {
                            if let img = activeImage {
                                Button {
                                    let ns = NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
                                    AppDelegate.shared?.pinImage(ns, title: activeURL?.lastPathComponent ?? "Pinned")
                                } label: {
                                    Label("Pin", systemImage: "pin")
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                                Button {
                                    saveSingle()
                                } label: {
                                    Label("Export", systemImage: "square.and.arrow.down")
                                }
                                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
                            }
                        }
                    )
                )

                // Tool mode chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .image)) { tool in
                            Button {
                                selectedTool = tool.id
                                resultCG = nil
                                statusMessage = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(
                                        selectedTool == tool.id ? ToolCategory.image.color : Color.primary.opacity(0.06),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if selectedTool == .imageBase64 {
                    base64Section
                } else if sources.isEmpty {
                    StudioDropZone(
                        title: "Drop images here",
                        subtitle: "PNG, JPEG, HEIC, TIFF, BMP, GIF or WebP, one or many",
                        symbol: "photo.badge.plus.fill",
                        accent: ToolCategory.image.color,
                        allowedTypes: [.image]
                    ) { urls in
                        loadURLs(urls)
                    }
                } else {
                    workspace
                }

                if !statusMessage.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle.fill").foregroundStyle(JeroxInk.accent)
                        Text(statusMessage).font(.system(size: 12.5))
                        Spacer()
                    }
                    .padding(12)
                    .glassCard(radius: 12, padded: false)
                }
            }
            .padding(24)
        }
        .onAppear { consumeIncoming() }
        .onChange(of: incomingURLs) { _, _ in consumeIncoming() }
    }

    private var workspace: some View {
        HStack(alignment: .top, spacing: 16) {
            // Left: Live Preview
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                    if let img = activeImage {
                        GeometryReader { geo in
                            let nsImg = NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
                            let fitRect = aspectFitRect(imageSize: CGSize(width: img.width, height: img.height), in: geo.size.insetBy(dx: 12, dy: 12))
                            ZStack(alignment: .topLeading) {
                                Image(nsImage: nsImg)
                                    .resizable()
                                    .frame(width: fitRect.width, height: fitRect.height)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .position(x: fitRect.midX, y: fitRect.midY)

                                if selectedTool == .imageCrop, resultCG == nil {
                                    // Interactive drag-to-crop overlay
                                    if let norm = customCropNorm {
                                        let box = CGRect(
                                            x: fitRect.minX + norm.minX * fitRect.width,
                                            y: fitRect.minY + norm.minY * fitRect.height,
                                            width: norm.width * fitRect.width,
                                            height: norm.height * fitRect.height
                                        )
                                        Path { p in
                                            p.addRect(fitRect)
                                            p.addRect(box)
                                        }
                                        .fill(Color.black.opacity(0.45), style: FillStyle(eoFill: true))
                                        .allowsHitTesting(false)

                                        Rectangle()
                                            .strokeBorder(JeroxInk.cyan, lineWidth: 2)
                                            .frame(width: max(2, box.width), height: max(2, box.height))
                                            .position(x: box.midX, y: box.midY)
                                            .allowsHitTesting(false)
                                    }
                                    Color.clear
                                        .frame(width: fitRect.width, height: fitRect.height)
                                        .contentShape(Rectangle())
                                        .position(x: fitRect.midX, y: fitRect.midY)
                                        .gesture(
                                            DragGesture(minimumDistance: 2)
                                                .onChanged { v in
                                                    let start = dragStart ?? v.startLocation
                                                    dragStart = start
                                                    let x1 = max(0, min(1, (min(start.x, v.location.x)) / max(1, fitRect.width)))
                                                    let y1 = max(0, min(1, (min(start.y, v.location.y)) / max(1, fitRect.height)))
                                                    let x2 = max(0, min(1, (max(start.x, v.location.x)) / max(1, fitRect.width)))
                                                    let y2 = max(0, min(1, (max(start.y, v.location.y)) / max(1, fitRect.height)))
                                                    customCropNorm = CGRect(x: x1, y: y1, width: max(0.02, x2 - x1), height: max(0.02, y2 - y1))
                                                }
                                                .onEnded { _ in dragStart = nil }
                                        )
                                }
                            }
                        }
                    }
                    if busy {
                        ProgressView().scaleEffect(1.1)
                            .padding(18)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                    }
                }
                .frame(minHeight: 300, maxHeight: 380)
                .glassCard(radius: 16, padded: false)

                if let img = activeImage {
                    HStack(spacing: 8) {
                        StatPill(label: "Output", value: "\(img.width)×\(img.height)", tint: ToolCategory.image.color)
                        if let orig = previewCG {
                            StatPill(label: "Original", value: "\(orig.width)×\(orig.height)", tint: .secondary)
                        }
                        if let data = ImageEngine.encode(img, format: outputFormat, quality: quality, stripMetadata: stripMetadata) {
                            StatPill(label: outputFormat.rawValue, value: formatBytes(Int64(data.count)), tint: .green)
                        }
                        Spacer()
                        Button("Clear") { sources.removeAll(); previewCG = nil; resultCG = nil; statusMessage = "" }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                }

                // Thumbnail strip
                if sources.count > 1 || true {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(sources.enumerated()), id: \.offset) { idx, url in
                                Button {
                                    activeIndex = idx
                                    loadActive()
                                } label: {
                                    Text(url.lastPathComponent)
                                        .font(.system(size: 11, weight: .medium))
                                        .lineLimit(1)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(idx == activeIndex ? ToolCategory.image.color.opacity(0.2) : Color.primary.opacity(0.06), in: Capsule())
                                        .overlay(Capsule().strokeBorder(idx == activeIndex ? ToolCategory.image.color : .clear, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                let p = NSOpenPanel()
                                p.allowsMultipleSelection = true
                                p.allowedContentTypes = [.image]
                                if p.runModal() == .OK { loadURLs(sources + p.urls) }
                            } label: {
                                Label("Add", systemImage: "plus")
                                    .font(.system(size: 11, weight: .medium))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)

            // Right: Controls Inspector
            VStack(alignment: .leading, spacing: 14) {
                inspectorControls
                Divider()
                HStack {
                    if resultCG != nil {
                        Button("Reset") { resultCG = nil; statusMessage = "" }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                    Spacer()
                    if let img = activeImage {
                        Button("Copy Image") {
                            let ns = NSImage(cgImage: img, size: NSSize(width: img.width, height: img.height))
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.writeObjects([ns])
                            statusMessage = "Copied image to clipboard."
                        }
                        .buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
            .frame(width: 268)
            .glassCard()
        }
    }

    @ViewBuilder
    private var inspectorControls: some View {
        switch selectedTool {
        case .imageConvert, .imageCompress:
            Text("Format and quality").font(.headline)
            Picker("Format", selection: $outputFormat) {
                ForEach(ImageOutputFormat.allCases) { f in Text(f.rawValue).tag(f) }
            }
            if outputFormat == .jpeg || outputFormat == .heic {
                VStack(alignment: .leading, spacing: 4) {
                    HStack { Text("Quality"); Spacer(); Text("\(Int(quality * 100))%").monospacedDigit().foregroundStyle(.secondary) }
                    Slider(value: $quality, in: 0.1...1.0)
                }
            }
            Toggle("Strip EXIF & GPS metadata", isOn: $stripMetadata)
            if sources.count > 1 {
                Button("Batch Export All (\(sources.count))") { batchExport() }
                    .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
            }
        case .imageResize:
            Text("Resize and rotate").font(.headline)
            HStack {
                TextField("Width", text: $targetWidth).textFieldStyle(.roundedBorder)
                Text("×").foregroundStyle(.secondary)
                TextField("Height", text: $targetHeight).textFieldStyle(.roundedBorder)
            }
            Toggle("Lock aspect ratio", isOn: $lockAspect)
            HStack(spacing: 6) {
                ForEach([0.25, 0.5, 0.75], id: \.self) { scale in
                    Button("\(Int(scale * 100))%") {
                        guard let base = previewCG else { return }
                        targetWidth = "\(Int(Double(base.width) * scale))"
                        targetHeight = "\(Int(Double(base.height) * scale))"
                        applyResize()
                    }.buttonStyle(.bordered).controlSize(.small)
                }
            }
            HStack(spacing: 6) {
                Button { rotation -= 90; applyRotate() } label: { Image(systemName: "rotate.left") }.buttonStyle(.bordered)
                Button { rotation += 90; applyRotate() } label: { Image(systemName: "rotate.right") }.buttonStyle(.bordered)
                Button { flipH.toggle(); applyRotate() } label: { Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right") }.buttonStyle(.bordered)
                Button { flipV.toggle(); applyRotate() } label: { Image(systemName: "arrow.up.and.down.righttriangle.up.righttriangle.down") }.buttonStyle(.bordered)
            }
            Button("Apply Resize") { applyResize() }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageCrop:
            Text("Crop").font(.headline)
            Text("Drag on the image, or pick a shape below.")
                .font(.caption).foregroundStyle(.secondary)
            if let norm = customCropNorm, let base = previewCG {
                let pxW = Int(norm.width * CGFloat(base.width))
                let pxH = Int(norm.height * CGFloat(base.height))
                HStack {
                    Text("Selection: \(pxW)×\(pxH) px").font(.caption.monospacedDigit()).foregroundStyle(JeroxInk.cyan)
                    Spacer()
                    Button("Clear") { customCropNorm = nil }.buttonStyle(.bordered).controlSize(.mini)
                }
                Button("Crop to Selection") {
                    let rect = CGRect(
                        x: norm.minX * CGFloat(base.width),
                        y: norm.minY * CGFloat(base.height),
                        width: norm.width * CGFloat(base.width),
                        height: norm.height * CGFloat(base.height)
                    )
                    resultCG = ImageEngine.crop(base, to: rect)
                    customCropNorm = nil
                    statusMessage = "Cropped to \(pxW)×\(pxH) px."
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: JeroxInk.cyan))
            }
            Picker("Preset", selection: $cropPreset) {
                ForEach(ImageCropPreset.allCases) { p in Text(p.rawValue).tag(p) }
            }
            Toggle("Rounded / Circle Mask", isOn: $roundedCrop)
            Button("Apply Preset Crop") {
                guard let base = previewCG else { return }
                switch cropPreset {
                case .square: resultCG = ImageEngine.cropAspect(base, ratioW: 1, ratioH: 1, rounded: roundedCrop)
                case .wide169: resultCG = ImageEngine.cropAspect(base, ratioW: 16, ratioH: 9, rounded: roundedCrop)
                case .tall916: resultCG = ImageEngine.cropAspect(base, ratioW: 9, ratioH: 16, rounded: roundedCrop)
                case .standard43: resultCG = ImageEngine.cropAspect(base, ratioW: 4, ratioH: 3, rounded: roundedCrop)
                case .autoTrim: resultCG = ImageEngine.autoTrim(base)
                }
                statusMessage = "Applied \(cropPreset.rawValue) crop."
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageRemoveBG:
            Text("Remove background").font(.headline)
            Text("Keeps the main subject and saves a PNG with a clear background.")
                .font(.caption).foregroundStyle(.secondary)
            Button("Remove Background") {
                guard let base = previewCG else { return }
                busy = true
                outputFormat = .png
                DispatchQueue.global(qos: .userInitiated).async {
                    let res = ImageEngine.removeBackground(base)
                    DispatchQueue.main.async {
                        busy = false
                        switch res {
                        case .success(let cg): resultCG = cg; statusMessage = "Background removed on-device."
                        case .failure(let err): statusMessage = err.message
                        }
                    }
                }
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageRedact:
            Text("Blur faces or text").font(.headline)
            Toggle("Detect & pixelate faces", isOn: $redactFaces)
            Toggle("Detect & pixelate text", isOn: $redactText)
            Button("Redact Sensitive Areas") {
                guard let base = previewCG else { return }
                busy = true
                DispatchQueue.global(qos: .userInitiated).async {
                    let out = ImageEngine.redact(base, faces: redactFaces, text: redactText)
                    DispatchQueue.main.async {
                        busy = false
                        resultCG = out.image
                        statusMessage = out.count == 0 ? "No faces or text detected." : "Redacted \(out.count) region(s)."
                    }
                }
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageMetadata:
            Text("Photo details").font(.headline)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if metadataRows.isEmpty {
                        Text("This image has no extra details saved in it.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(Array(metadataRows.enumerated()), id: \.offset) { _, row in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.key).font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(.secondary)
                            Text(row.value).font(.system(size: 11)).lineLimit(2).textSelection(.enabled)
                        }
                        Divider()
                    }
                }
            }.frame(maxHeight: 220)
            Button("Export Clean (Stripped)") {
                stripMetadata = true
                saveSingle()
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageWatermark:
            Text("Watermark").font(.headline)
            TextField("Watermark text", text: $watermarkText).textFieldStyle(.roundedBorder)
            VStack(alignment: .leading, spacing: 2) {
                Text("Opacity: \(Int(watermarkOpacity * 100))%").font(.caption)
                Slider(value: $watermarkOpacity, in: 0.1...1.0)
            }
            Toggle("Tiled diagonal pattern", isOn: $watermarkTiled)
            Button("Apply Watermark") {
                guard let base = previewCG else { return }
                resultCG = ImageEngine.watermark(base, text: watermarkText, opacity: watermarkOpacity, fontSize: max(20, CGFloat(base.width) * 0.045), tiled: watermarkTiled)
                statusMessage = "Watermark applied."
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageStitch:
            Text("Combine images").font(.headline)
            Picker("Layout", selection: $stitchMode) {
                ForEach(ImageStitchMode.allCases) { m in Text(m.rawValue).tag(m) }
            }
            Text("\(sources.count) \(sources.count == 1 ? "image" : "images")").font(.caption).foregroundStyle(.secondary)
            Button("Stitch Images") {
                let imgs = sources.compactMap(ImageEngine.loadCGImage)
                resultCG = ImageEngine.stitch(imgs, mode: stitchMode)
                statusMessage = "Stitched \(imgs.count) images."
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageIconGen:
            Text("App icon").font(.headline)
            Text("Makes an .icns file, an icon set and website icons.").font(.caption).foregroundStyle(.secondary)
            Button("Export Icon Pack…") {
                guard let base = activeImage, let folder = chooseFolderPanel(prompt: "Export Icon Pack") else { return }
                switch ImageEngine.exportIconPack(from: base, to: folder) {
                case .success(let msg): statusMessage = msg
                case .failure(let err): statusMessage = err.message
                }
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        case .imageFilters:
            Text("Adjust").font(.headline)
            Picker("Preset", selection: $filterPreset) {
                ForEach(ImageFilterPreset.allCases) { p in Text(p.rawValue).tag(p) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Exposure: \(String(format: "%.1f", exposure))").font(.caption)
                Slider(value: $exposure, in: -2...2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Contrast: \(String(format: "%.2f", contrast))").font(.caption)
                Slider(value: $contrast, in: 0.4...1.8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Saturation: \(String(format: "%.2f", saturation))").font(.caption)
                Slider(value: $saturation, in: 0...2)
            }
            Button("Apply Adjustments") {
                guard let base = previewCG else { return }
                resultCG = ImageEngine.applyFilter(base, preset: filterPreset, exposure: exposure, saturation: saturation, contrast: contrast)
                statusMessage = "Applied \(filterPreset.rawValue)."
            }
            .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
        default:
            Text("Select a tool above.").foregroundStyle(.secondary)
        }
    }

    private var base64Section: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Button("Load Image → Base64 Data URI") {
                    let p = NSOpenPanel()
                    p.allowedContentTypes = [.image]
                    if p.runModal() == .OK, let url = p.url, let data = try? Data(contentsOf: url) {
                        let mime = url.pathExtension.lowercased() == "png" ? "image/png" : "image/jpeg"
                        base64Text = "data:\(mime);base64,\(data.base64EncodedString())"
                        statusMessage = "Encoded \(formatBytes(Int64(data.count))) to Base64."
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.image.color))
                Button("Decode Base64 → Preview") {
                    let raw = base64Text.components(separatedBy: ",").last ?? base64Text
                    if let data = Data(base64Encoded: raw, options: .ignoreUnknownCharacters),
                       let ns = NSImage(data: data),
                       let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        resultCG = cg
                        statusMessage = "Decoded \(cg.width)×\(cg.height) image."
                    } else {
                        statusMessage = "Invalid Base64 image data."
                    }
                }
                .buttonStyle(.bordered)
                CopyActionButton(text: base64Text)
            }
            MonoEditor(text: $base64Text, placeholder: "Paste Base64 or data:image/png;base64,...", minHeight: 160)
            if let cg = resultCG {
                Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                    .resizable().scaledToFit().frame(maxHeight: 240).glassCard(radius: 12)
            }
        }
    }

    private func consumeIncoming() {
        let images = incomingURLs.filter {
            ["png", "jpg", "jpeg", "heic", "tiff", "tif", "bmp", "gif", "webp"].contains($0.pathExtension.lowercased())
        }
        if !images.isEmpty {
            loadURLs(images)
            incomingURLs.removeAll()
        }
    }

    private func loadURLs(_ urls: [URL]) {
        sources = urls
        activeIndex = 0
        loadActive()
    }

    private func loadActive() {
        guard let url = activeURL else { return }
        previewCG = ImageEngine.loadCGImage(from: url)
        resultCG = nil
        rotation = 0; flipH = false; flipV = false
        if let cg = previewCG {
            targetWidth = "\(cg.width)"
            targetHeight = "\(cg.height)"
        }
        metadataRows = ImageEngine.readMetadata(from: url)
        statusMessage = ""
    }

    private func applyResize() {
        guard let base = previewCG else { return }
        let w = Int(targetWidth) ?? base.width
        let h = lockAspect
            ? Int((Double(w) * Double(base.height) / Double(max(1, base.width))).rounded())
            : (Int(targetHeight) ?? base.height)
        resultCG = ImageEngine.resize(base, width: w, height: h)
        targetHeight = "\(h)"
        statusMessage = "Resized to \(w)×\(h)."
    }

    private func applyRotate() {
        guard let base = previewCG else { return }
        resultCG = ImageEngine.rotate(base, degrees: rotation, flipH: flipH, flipV: flipV)
    }

    private func saveSingle() {
        guard let img = activeImage,
              let data = ImageEngine.encode(img, format: outputFormat, quality: quality, stripMetadata: stripMetadata) else {
            statusMessage = "Could not encode as \(outputFormat.rawValue)."
            return
        }
        let stem = activeURL?.deletingPathExtension().lastPathComponent ?? "jerox-image"
        if let saved = saveDataPanel(data: data, defaultName: "\(stem).\(outputFormat.ext)", contentTypes: [outputFormat.utType]) {
            statusMessage = "Saved \(saved.lastPathComponent) (\(formatBytes(Int64(data.count))))."
        }
    }

    private func batchExport() {
        guard let folder = chooseFolderPanel(prompt: "Export Batch") else { return }
        var ok = 0
        for url in sources {
            guard let cg = ImageEngine.loadCGImage(from: url),
                  let data = ImageEngine.encode(cg, format: outputFormat, quality: quality, stripMetadata: stripMetadata) else { continue }
            let dest = folder.appendingPathComponent("\(url.deletingPathExtension().lastPathComponent).\(outputFormat.ext)")
            if (try? data.write(to: dest, options: .atomic)) != nil { ok += 1 }
        }
        statusMessage = "Exported \(ok)/\(sources.count) images to \(folder.lastPathComponent)/"
    }
}

private extension CGSize {
    func insetBy(dx: CGFloat, dy: CGFloat) -> CGSize {
        CGSize(width: max(1, width - dx * 2), height: max(1, height - dy * 2))
    }
}

private func aspectFitRect(imageSize: CGSize, in bounds: CGSize) -> CGRect {
    let scale = min(bounds.width / max(1, imageSize.width), bounds.height / max(1, imageSize.height))
    let w = imageSize.width * scale
    let h = imageSize.height * scale
    return CGRect(x: (bounds.width - w) / 2 + 12, y: (bounds.height - h) / 2 + 12, width: w, height: h)
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { ImageStudioView(selectedTool: $state.tool, incomingURLs: $state.files) }
}
