import AppKit
import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct PDFStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingURLs: [URL]

    @State private var files: [URL] = []
    @State private var pageSize: PDFPageSize = .a4
    @State private var margin: Double = 24
    @State private var rangeText = ""
    @State private var dpi: Double = 144
    @State private var imgFormat: ImageOutputFormat = .png
    @State private var compressQuality: Double = 0.6
    @State private var extractedText = ""
    @State private var watermarkText = "CONFIDENTIAL"
    @State private var addPageNumbers = true
    @State private var password = ""
    @State private var markdownInput = "# Project Brief\n\nWrite Markdown or plain text here to render a clean PDF."
    @State private var docTitle = ""
    @State private var signPage = 1
    @State private var signatureStrokes: [[CGPoint]] = []
    @State private var organizedPages: [(origIndex: Int, rotation: Int, kept: Bool, thumb: NSImage?)] = []
    @State private var statusMessage = ""
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "PDFs",
                    subtitle: "Merge, split, sign, lock and convert PDFs.",
                    symbol: ToolCategory.pdf.symbol,
                    color: ToolCategory.pdf.color
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .pdf)) { tool in
                            Button {
                                selectedTool = tool.id
                                statusMessage = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.pdf.color : Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                toolBody

                if busy {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("Working…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if !statusMessage.isEmpty {
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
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

    @ViewBuilder
    private var toolBody: some View {
        switch selectedTool {
        case .imagesToPDF:
            StudioDropZone(
                title: "Drop images to combine into a PDF",
                subtitle: "The order below is the page order.",
                symbol: "photo.on.rectangle.angled",
                accent: ToolCategory.pdf.color,
                allowedTypes: [.image]
            ) { urls in files.append(contentsOf: urls) }
            fileListCard
            HStack(spacing: 16) {
                Picker("Page Size", selection: $pageSize) {
                    ForEach(PDFPageSize.allCases) { p in Text(p.rawValue).tag(p) }
                }.frame(width: 220)
                VStack(alignment: .leading) {
                    Text("Margin: \(Int(margin)) pt").font(.caption)
                    Slider(value: $margin, in: 0...72).frame(width: 140)
                }
                Spacer()
                Button("Create PDF…") {
                    guard let data = PDFEngine.imagesToPDF(urls: files, pageSize: pageSize, margin: margin) else {
                        statusMessage = "Could not create PDF."; return
                    }
                    if let saved = saveDataPanel(data: data, defaultName: "combined.pdf", contentTypes: [.pdf]) {
                        statusMessage = "Saved \(saved.lastPathComponent) (\(formatBytes(Int64(data.count))))."
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfMerge:
            StudioDropZone(
                title: "Drop two or more PDFs to merge",
                subtitle: "Use the arrows to change the order.",
                symbol: "doc.badge.plus",
                accent: ToolCategory.pdf.color,
                allowedTypes: [.pdf]
            ) { urls in files.append(contentsOf: urls) }
            fileListCard
            HStack {
                Spacer()
                Button("Merge PDFs…") {
                    guard let data = PDFEngine.mergePDFs(urls: files) else { return }
                    if let saved = saveDataPanel(data: data, defaultName: "merged.pdf", contentTypes: [.pdf]) {
                        statusMessage = "Merged \(files.count) PDFs → \(saved.lastPathComponent)."
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.count < 2)
            }

        case .pdfSplit:
            singlePDFDrop
            HStack(spacing: 12) {
                TextField("Pages (e.g. 1-3, 5, 8-)", text: $rangeText).textFieldStyle(.roundedBorder)
                Button("Extract PDF…") {
                    guard let url = files.first, let data = PDFEngine.splitPDF(url: url, rangeExpression: rangeText) else {
                        statusMessage = "Invalid page range or PDF."; return
                    }
                    if let saved = saveDataPanel(data: data, defaultName: "extracted.pdf", contentTypes: [.pdf]) {
                        statusMessage = "Saved \(saved.lastPathComponent)."
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfToImages:
            singlePDFDrop
            HStack(spacing: 14) {
                Picker("Format", selection: $imgFormat) {
                    Text("PNG").tag(ImageOutputFormat.png)
                    Text("JPEG").tag(ImageOutputFormat.jpeg)
                }.frame(width: 150)
                VStack(alignment: .leading) {
                    Text("DPI: \(Int(dpi))").font(.caption)
                    Slider(value: $dpi, in: 72...300).frame(width: 140)
                }
                TextField("Pages (optional)", text: $rangeText).textFieldStyle(.roundedBorder)
                Button("Export Pages…") {
                    guard let url = files.first, let folder = chooseFolderPanel(prompt: "Export PDF Pages") else { return }
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let out = PDFEngine.renderPagesToImages(url: url, dpi: dpi, format: imgFormat, rangeExpression: rangeText)
                        var saved = 0
                        for item in out {
                            if (try? item.data.write(to: folder.appendingPathComponent(item.name))) != nil { saved += 1 }
                        }
                        DispatchQueue.main.async {
                            busy = false
                            statusMessage = "Exported \(saved) page image(s) to \(folder.lastPathComponent)/"
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfOrganize:
            singlePDFDrop
            if !organizedPages.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 12)], spacing: 12) {
                    ForEach(Array(organizedPages.enumerated()), id: \.offset) { idx, page in
                        VStack(spacing: 6) {
                            if let thumb = page.thumb {
                                Image(nsImage: thumb)
                                    .resizable().scaledToFit()
                                    .frame(height: 110)
                                    .rotationEffect(.degrees(Double(page.rotation)))
                                    .opacity(page.kept ? 1.0 : 0.25)
                            }
                            Text("Page \(page.origIndex + 1)").font(.caption.monospacedDigit())
                            HStack(spacing: 4) {
                                Button { organizedPages[idx].rotation = (organizedPages[idx].rotation + 90) % 360 } label: {
                                    Image(systemName: "rotate.right")
                                }.buttonStyle(.bordered).controlSize(.mini)
                                Button { organizedPages[idx].kept.toggle() } label: {
                                    Image(systemName: page.kept ? "trash" : "arrow.uturn.backward")
                                }.buttonStyle(.bordered).controlSize(.mini)
                            }
                        }
                        .padding(8)
                        .glassCard(radius: 12, padded: false)
                    }
                }
                HStack {
                    Spacer()
                    Button("Save Organized PDF…") {
                        guard let url = files.first, let doc = PDFDocument(url: url) else { return }
                        let out = PDFDocument()
                        for entry in organizedPages where entry.kept {
                            if let p = doc.page(at: entry.origIndex)?.copy() as? PDFPage {
                                p.rotation = (p.rotation + entry.rotation) % 360
                                out.insert(p, at: out.pageCount)
                            }
                        }
                        if let data = out.dataRepresentation(),
                           let saved = saveDataPanel(data: data, defaultName: "organized.pdf", contentTypes: [.pdf]) {
                            statusMessage = "Saved \(saved.lastPathComponent) (\(out.pageCount) pages)."
                        }
                    }
                    .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                }
            }

        case .pdfCompress:
            singlePDFDrop
            HStack(spacing: 14) {
                VStack(alignment: .leading) {
                    Text("JPEG Quality: \(Int(compressQuality * 100))%").font(.caption)
                    Slider(value: $compressQuality, in: 0.2...0.95).frame(width: 180)
                }
                VStack(alignment: .leading) {
                    Text("DPI: \(Int(dpi))").font(.caption)
                    Slider(value: $dpi, in: 72...200).frame(width: 160)
                }
                Spacer()
                Button("Compress & Save…") {
                    guard let url = files.first else { return }
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let origSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                        let data = PDFEngine.compressPDF(url: url, dpi: dpi, quality: compressQuality)
                        DispatchQueue.main.async {
                            busy = false
                            guard let data else { statusMessage = "Compression failed."; return }
                            if let saved = saveDataPanel(data: data, defaultName: "compressed.pdf", contentTypes: [.pdf]) {
                                statusMessage = "\(saved.lastPathComponent): \(formatBytes(Int64(origSize))) → \(formatBytes(Int64(data.count)))"
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfToText:
            singlePDFDrop
            HStack {
                Button("Extract Text (with Vision OCR fallback)") {
                    guard let url = files.first else { return }
                    busy = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        let txt = PDFEngine.extractText(url: url, ocrFallback: true)
                        DispatchQueue.main.async {
                            busy = false
                            extractedText = txt
                            statusMessage = txt.isEmpty ? "No text found." : "Extracted \(txt.count) characters."
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
                CopyActionButton(text: extractedText)
            }
            MonoEditor(text: $extractedText, placeholder: "Extracted text will appear here…", editable: false, minHeight: 220)

        case .pdfWatermark:
            singlePDFDrop
            HStack(spacing: 12) {
                TextField("Watermark text", text: $watermarkText).textFieldStyle(.roundedBorder)
                Toggle("Page numbers", isOn: $addPageNumbers)
                Button("Apply & Save…") {
                    guard let url = files.first,
                          let data = PDFEngine.addWatermarkAndNumbers(url: url, watermark: watermarkText, addNumbers: addPageNumbers),
                          let saved = saveDataPanel(data: data, defaultName: "stamped.pdf", contentTypes: [.pdf]) else { return }
                    statusMessage = "Saved \(saved.lastPathComponent)."
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfLock:
            singlePDFDrop
            HStack(spacing: 12) {
                SecureField("Password (leave empty to remove password)", text: $password).textFieldStyle(.roundedBorder)
                Button("Save PDF…") {
                    guard let url = files.first, let data = PDFEngine.lockPDF(url: url, password: password),
                          let saved = saveDataPanel(data: data, defaultName: "protected.pdf", contentTypes: [.pdf]) else { return }
                    statusMessage = password.isEmpty ? "Saved unlocked \(saved.lastPathComponent)." : "Locked \(saved.lastPathComponent)."
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty)
            }
            .glassCard()

        case .pdfSign:
            singlePDFDrop
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Draw your signature").font(.headline)
                    Spacer()
                    Stepper("Page \(signPage)", value: $signPage, in: 1...999)
                    Button("Clear") { signatureStrokes.removeAll() }.buttonStyle(.bordered).controlSize(.small)
                }
                SignatureCanvas(strokes: $signatureStrokes)
                    .frame(height: 150)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.15)))
                Button("Stamp Signature & Save…") {
                    guard let url = files.first, let sigImg = renderSignature(strokes: signatureStrokes, size: NSSize(width: 480, height: 150)),
                          let data = PDFEngine.stampSignature(url: url, signature: sigImg, pageIndex: max(0, signPage - 1)),
                          let saved = saveDataPanel(data: data, defaultName: "signed.pdf", contentTypes: [.pdf]) else {
                        statusMessage = "Load a PDF and draw a signature first."
                        return
                    }
                    statusMessage = "Signed \(saved.lastPathComponent)."
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
                .disabled(files.isEmpty || signatureStrokes.isEmpty)
            }
            .glassCard()

        case .markdownToPDF:
            VStack(alignment: .leading, spacing: 12) {
                TextField("Document Title (optional)", text: $docTitle).textFieldStyle(.roundedBorder)
                MonoEditor(text: $markdownInput, placeholder: "Write Markdown or text…", minHeight: 220)
                Button("Export as PDF…") {
                    guard let data = PDFEngine.textToPDF(markdownInput, title: docTitle),
                          let saved = saveDataPanel(data: data, defaultName: "document.pdf", contentTypes: [.pdf]) else { return }
                    statusMessage = "Saved \(saved.lastPathComponent) (\(formatBytes(Int64(data.count))))."
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.pdf.color))
            }

        default:
            Text("Choose a PDF tool above.").foregroundStyle(.secondary)
        }
    }

    private var singlePDFDrop: some View {
        StudioDropZone(
            title: files.first?.lastPathComponent ?? "Drop a PDF file here",
            subtitle: files.first == nil ? "Runs completely offline on your Mac." : "Drop another PDF to replace.",
            symbol: "doc.richtext.fill",
            accent: ToolCategory.pdf.color,
            allowedTypes: [.pdf]
        ) { urls in
            if let first = urls.first {
                files = [first]
                loadOrganizer(first)
            }
        }
    }

    @ViewBuilder
    private var fileListCard: some View {
        if !files.isEmpty {
            VStack(spacing: 6) {
                ForEach(Array(files.enumerated()), id: \.offset) { idx, url in
                    HStack {
                        Text("\(idx + 1).").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Text(url.lastPathComponent).lineLimit(1)
                        Spacer()
                        Button { if idx > 0 { files.swapAt(idx, idx - 1) } } label: { Image(systemName: "arrow.up") }.buttonStyle(.plain).disabled(idx == 0)
                        Button { if idx + 1 < files.count { files.swapAt(idx, idx + 1) } } label: { Image(systemName: "arrow.down") }.buttonStyle(.plain).disabled(idx + 1 >= files.count)
                        Button { files.remove(at: idx) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                    }
                }
            }
            .glassCard(radius: 12)
        }
    }

    private func consumeIncoming() {
        let pdfs = incomingURLs.filter { $0.pathExtension.lowercased() == "pdf" }
        let imgs = incomingURLs.filter { ["png", "jpg", "jpeg", "heic", "tiff", "tif"].contains($0.pathExtension.lowercased()) }
        if !pdfs.isEmpty {
            files = pdfs
            if let first = pdfs.first { loadOrganizer(first) }
            incomingURLs.removeAll()
        } else if !imgs.isEmpty {
            selectedTool = .imagesToPDF
            files = imgs
            incomingURLs.removeAll()
        }
    }

    private func loadOrganizer(_ url: URL) {
        guard let doc = PDFDocument(url: url) else { organizedPages = []; return }
        organizedPages = (0..<min(doc.pageCount, 80)).map { i in
            let p = doc.page(at: i)
            return (i, 0, true, p?.thumbnail(of: NSSize(width: 140, height: 180), for: .mediaBox))
        }
    }
}

private struct SignatureCanvas: View {
    @Binding var strokes: [[CGPoint]]
    @State private var current: [CGPoint] = []

    var body: some View {
        Canvas { ctx, _ in
            for stroke in strokes + [current] {
                guard let first = stroke.first else { continue }
                var path = Path()
                path.move(to: first)
                for pt in stroke.dropFirst() { path.addLine(to: pt) }
                ctx.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in current.append(v.location) }
                .onEnded { _ in
                    if !current.isEmpty { strokes.append(current); current = [] }
                }
        )
    }
}

private func renderSignature(strokes: [[CGPoint]], size: NSSize) -> NSImage? {
    guard !strokes.isEmpty else { return nil }
    let img = NSImage(size: size)
    img.lockFocus()
    NSColor.black.setStroke()
    for stroke in strokes {
        guard let first = stroke.first else { continue }
        let path = NSBezierPath()
        path.lineWidth = 3
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: NSPoint(x: first.x, y: size.height - first.y))
        for pt in stroke.dropFirst() {
            path.line(to: NSPoint(x: pt.x, y: size.height - pt.y))
        }
        path.stroke()
    }
    img.unlockFocus()
    return img
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { PDFStudioView(selectedTool: $state.tool, incomingURLs: $state.files) }
}
