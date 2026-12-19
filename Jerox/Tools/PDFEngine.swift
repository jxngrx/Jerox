import AppKit
import Foundation
import PDFKit
import Vision

enum PDFPageSize: String, CaseIterable, Identifiable {
    case fit = "Fit Image"
    case a4 = "A4"
    case letter = "US Letter"
    var id: String { rawValue }
}

/// Parses ranges like "1-3, 5, 8-" into 0-based page indices clamped to pageCount.
func parsePDFPageRanges(_ input: String, pageCount: Int) -> [Int] {
    guard pageCount > 0 else { return [] }
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return Array(0..<pageCount) }
    var out: [Int] = []
    var seen = Set<Int>()
    for token in trimmed.split(separator: ",") {
        let part = token.trimmingCharacters(in: .whitespaces)
        if part.contains("-") {
            let bounds = part.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            let start = Int(bounds.first ?? "") ?? 1
            let end = bounds.count > 1 && !bounds[1].isEmpty ? (Int(bounds[1]) ?? pageCount) : pageCount
            guard start <= end else { continue }
            for p in max(1, start)...min(pageCount, end) {
                if seen.insert(p - 1).inserted { out.append(p - 1) }
            }
        } else if let single = Int(part), (1...pageCount).contains(single) {
            if seen.insert(single - 1).inserted { out.append(single - 1) }
        }
    }
    return out
}

enum PDFEngine {
    static func imagesToPDF(urls: [URL], pageSize: PDFPageSize = .fit, margin: CGFloat = 16) -> Data? {
        let doc = PDFDocument()
        for url in urls {
            guard let img = NSImage(contentsOf: url), img.size.width > 0, img.size.height > 0 else { continue }
            if pageSize == .fit {
                if let page = PDFPage(image: img) {
                    doc.insert(page, at: doc.pageCount)
                }
            } else {
                let targetSize = pageSize == .a4 ? CGSize(width: 595, height: 842) : CGSize(width: 612, height: 792)
                let pdfData = NSMutableData()
                var mediaBox = CGRect(origin: .zero, size: targetSize)
                guard let consumer = CGDataConsumer(data: pdfData),
                      let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil),
                      let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
                ctx.beginPDFPage(nil)
                ctx.setFillColor(NSColor.white.cgColor)
                ctx.fill(mediaBox)
                let avail = mediaBox.insetBy(dx: margin, dy: margin)
                let scale = min(avail.width / CGFloat(cg.width), avail.height / CGFloat(cg.height))
                let drawW = CGFloat(cg.width) * scale, drawH = CGFloat(cg.height) * scale
                let drawRect = CGRect(x: avail.midX - drawW / 2, y: avail.midY - drawH / 2, width: drawW, height: drawH)
                ctx.draw(cg, in: drawRect)
                ctx.endPDFPage()
                ctx.closePDF()
                if let tmp = PDFDocument(data: pdfData as Data), let page = tmp.page(at: 0) {
                    doc.insert(page, at: doc.pageCount)
                }
            }
        }
        return doc.pageCount > 0 ? doc.dataRepresentation() : nil
    }

    static func mergePDFs(urls: [URL]) -> Data? {
        let merged = PDFDocument()
        for url in urls {
            guard let doc = PDFDocument(url: url) else { continue }
            for i in 0..<doc.pageCount {
                if let page = doc.page(at: i) {
                    merged.insert(page, at: merged.pageCount)
                }
            }
        }
        return merged.pageCount > 0 ? merged.dataRepresentation() : nil
    }

    static func splitPDF(url: URL, rangeExpression: String) -> Data? {
        guard let doc = PDFDocument(url: url) else { return nil }
        let indices = parsePDFPageRanges(rangeExpression, pageCount: doc.pageCount)
        guard !indices.isEmpty else { return nil }
        let out = PDFDocument()
        for i in indices {
            if let page = doc.page(at: i) { out.insert(page, at: out.pageCount) }
        }
        return out.dataRepresentation()
    }

    static func renderPagesToImages(url: URL, dpi: CGFloat = 144, format: ImageOutputFormat = .png, rangeExpression: String = "") -> [(name: String, data: Data)] {
        guard let doc = PDFDocument(url: url) else { return [] }
        let indices = parsePDFPageRanges(rangeExpression, pageCount: doc.pageCount)
        let scale = dpi / 72.0
        var results: [(String, Data)] = []
        let stem = url.deletingPathExtension().lastPathComponent
        for idx in indices {
            guard let page = doc.page(at: idx) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let w = Int(bounds.width * scale), h = Int(bounds.height * scale)
            let img = page.thumbnail(of: NSSize(width: w, height: h), for: .mediaBox)
            if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil),
               let data = ImageEngine.encode(cg, format: format, quality: 0.88) {
                results.append(("\(stem)-page-\(idx + 1).\(format.ext)", data))
            }
        }
        return results
    }

    static func compressPDF(url: URL, dpi: CGFloat = 110, quality: Double = 0.62) -> Data? {
        guard let doc = PDFDocument(url: url) else { return nil }
        let out = PDFDocument()
        let scale = dpi / 72.0
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let thumb = page.thumbnail(of: NSSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale)), for: .mediaBox)
            if let cg = thumb.cgImage(forProposedRect: nil, context: nil, hints: nil),
               let jpgData = ImageEngine.encode(cg, format: .jpeg, quality: quality),
               let jpgImg = NSImage(data: jpgData),
               let newPage = PDFPage(image: jpgImg) {
                out.insert(newPage, at: out.pageCount)
            }
        }
        return out.pageCount > 0 ? out.dataRepresentation() : nil
    }

    static func extractText(url: URL, ocrFallback: Bool = true) -> String {
        guard let doc = PDFDocument(url: url) else { return "" }
        var sections: [String] = []
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let native = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !native.isEmpty {
                sections.append("--- Page \(i + 1) ---\n\(native)")
            } else if ocrFallback {
                let bounds = page.bounds(for: .mediaBox)
                let thumb = page.thumbnail(of: NSSize(width: bounds.width * 2, height: bounds.height * 2), for: .mediaBox)
                if let cg = thumb.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                    let ocr = readText(cg)
                    if !ocr.isEmpty { sections.append("--- Page \(i + 1) (OCR) ---\n\(ocr)") }
                }
            }
        }
        return sections.joined(separator: "\n\n")
    }

    static func addWatermarkAndNumbers(url: URL, watermark: String, addNumbers: Bool) -> Data? {
        guard let doc = PDFDocument(url: url) else { return nil }
        let outData = NSMutableData()
        guard let consumer = CGDataConsumer(data: outData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            var box = page.bounds(for: .mediaBox)
            ctx.beginPage(mediaBox: &box)
            page.draw(with: .mediaBox, to: ctx)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            if !watermark.isEmpty {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.boldSystemFont(ofSize: max(28, box.width * 0.08)),
                    .foregroundColor: NSColor.red.withAlphaComponent(0.18),
                ]
                let s = NSAttributedString(string: watermark, attributes: attrs)
                ctx.saveGState()
                ctx.translateBy(x: box.midX, y: box.midY)
                ctx.rotate(by: .pi / 6)
                let sz = s.size()
                s.draw(at: NSPoint(x: -sz.width / 2, y: -sz.height / 2))
                ctx.restoreGState()
            }
            if addNumbers {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 10),
                    .foregroundColor: NSColor.darkGray,
                ]
                let label = NSAttributedString(string: "\(i + 1) / \(doc.pageCount)", attributes: attrs)
                let sz = label.size()
                label.draw(at: NSPoint(x: box.midX - sz.width / 2, y: 18))
            }
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPage()
        }
        ctx.closePDF()
        return outData as Data
    }

    static func lockPDF(url: URL, password: String) -> Data? {
        guard let doc = PDFDocument(url: url) else { return nil }
        if password.isEmpty { return doc.dataRepresentation() }
        return doc.dataRepresentation(options: [
            PDFDocumentWriteOption.userPasswordOption: password,
            PDFDocumentWriteOption.ownerPasswordOption: password,
        ])
    }

    static func stampSignature(url: URL, signature: NSImage, pageIndex: Int, rectFraction: CGRect = CGRect(x: 0.62, y: 0.08, width: 0.28, height: 0.12)) -> Data? {
        guard let doc = PDFDocument(url: url),
              doc.page(at: max(0, min(doc.pageCount - 1, pageIndex))) != nil,
              let cgSig = signature.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let outData = NSMutableData()
        guard let consumer = CGDataConsumer(data: outData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        for i in 0..<doc.pageCount {
            guard let p = doc.page(at: i) else { continue }
            var box = p.bounds(for: .mediaBox)
            ctx.beginPage(mediaBox: &box)
            p.draw(with: .mediaBox, to: ctx)
            if i == pageIndex {
                let target = CGRect(
                    x: box.minX + box.width * rectFraction.minX,
                    y: box.minY + box.height * rectFraction.minY,
                    width: box.width * rectFraction.width,
                    height: box.height * rectFraction.height
                )
                ctx.draw(cgSig, in: target)
            }
            ctx.endPage()
        }
        ctx.closePDF()
        return outData as Data
    }

    static func textToPDF(_ text: String, title: String = "") -> Data? {
        let content = title.isEmpty ? text : "\(title)\n\n\(text)"
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let textRect = pageRect.insetBy(dx: 54, dy: 54)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.labelColor,
        ]
        let attr = (try? AttributedString(markdown: content)).map { NSAttributedString($0) }
            ?? NSAttributedString(string: content, attributes: attrs)
        let printInfo = NSPrintInfo.shared.copy() as! NSPrintInfo
        printInfo.paperSize = pageRect.size
        printInfo.leftMargin = 54; printInfo.rightMargin = 54; printInfo.topMargin = 54; printInfo.bottomMargin = 54
        let tv = NSTextView(frame: NSRect(origin: .zero, size: textRect.size))
        tv.textStorage?.setAttributedString(attr)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else { return nil }
        var box = pageRect
        let framesetter = CTFramesetterCreateWithAttributedString(attr)
        var startIdx = 0
        while startIdx < attr.length {
            ctx.beginPage(mediaBox: &box)
            let path = CGPath(rect: textRect, transform: nil)
            let frame = CTFramesetterCreateFrame(framesetter, CFRange(location: startIdx, length: 0), path, nil)
            CTFrameDraw(frame, ctx)
            let visible = CTFrameGetVisibleStringRange(frame)
            ctx.endPage()
            if visible.length <= 0 { break }
            startIdx += visible.length
        }
        ctx.closePDF()
        return data as Data
    }
}
