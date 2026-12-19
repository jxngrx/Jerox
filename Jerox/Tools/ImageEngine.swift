import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

enum ImageOutputFormat: String, CaseIterable, Identifiable {
    case png = "PNG"
    case jpeg = "JPEG"
    case heic = "HEIC"
    case tiff = "TIFF"
    case bmp = "BMP"
    case gif = "GIF"
    case pdf = "PDF"

    var id: String { rawValue }

    var ext: String {
        switch self {
        case .png: "png"
        case .jpeg: "jpg"
        case .heic: "heic"
        case .tiff: "tiff"
        case .bmp: "bmp"
        case .gif: "gif"
        case .pdf: "pdf"
        }
    }

    var utType: UTType {
        switch self {
        case .png: .png
        case .jpeg: .jpeg
        case .heic: .heic
        case .tiff: .tiff
        case .bmp: .bmp
        case .gif: .gif
        case .pdf: .pdf
        }
    }
}

enum ImageFilterPreset: String, CaseIterable, Identifiable {
    case none = "Original"
    case auto = "Auto Enhance"
    case noir = "Noir B&W"
    case mono = "Mono"
    case chrome = "Chrome"
    case vivid = "Vivid"
    case sharpen = "Sharpen"
    case invert = "Invert"

    var id: String { rawValue }
}

enum ImageStitchMode: String, CaseIterable, Identifiable {
    case horizontal = "Horizontal"
    case vertical = "Vertical"
    case grid = "Grid (2 col)"
    var id: String { rawValue }
}

enum ImageCropPreset: String, CaseIterable, Identifiable {
    case square = "1:1"
    case wide169 = "16:9"
    case tall916 = "9:16"
    case standard43 = "4:3"
    case autoTrim = "Auto-Trim"
    var id: String { rawValue }
}

enum ImageEngine {
    static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    static func loadCGImage(from url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    static func encode(_ image: CGImage, format: ImageOutputFormat, quality: Double = 0.85, stripMetadata: Bool = true, sourceMetadata: [CFString: Any]? = nil) -> Data? {
        if format == .pdf {
            let doc = PDFDocument()
            let ns = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            if let page = PDFPage(image: ns) {
                doc.insert(page, at: 0)
                return doc.dataRepresentation()
            }
            return nil
        }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, format.utType.identifier as CFString, 1, nil) else {
            return nil
        }
        var props: [CFString: Any] = [:]
        if format == .jpeg || format == .heic {
            props[kCGImageDestinationLossyCompressionQuality] = max(0.05, min(1.0, quality))
        }
        if !stripMetadata, let sourceMetadata {
            for (k, v) in sourceMetadata { props[k] = v }
        }
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    static func readMetadata(from url: URL) -> [(key: String, value: String)] {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let dict = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] else {
            return []
        }
        var rows: [(String, String)] = []
        func flatten(_ prefix: String, _ map: [String: Any]) {
            for (k, v) in map.sorted(by: { $0.key < $1.key }) {
                let full = prefix.isEmpty ? k : "\(prefix).\(k)"
                if let nested = v as? [String: Any] {
                    flatten(full, nested)
                } else {
                    rows.append((full, "\(v)"))
                }
            }
        }
        flatten("", dict)
        return rows
    }

    static func resize(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        let w = max(1, width), h = max(1, height)
        let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    static func rotate(_ image: CGImage, degrees: CGFloat, flipH: Bool = false, flipV: Bool = false) -> CGImage? {
        var ci = CIImage(cgImage: image)
        if flipH {
            ci = ci.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -ci.extent.width, y: 0))
        }
        if flipV {
            ci = ci.transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -ci.extent.height))
        }
        if abs(degrees) > 0.01 {
            let rad = -degrees * .pi / 180
            ci = ci.transformed(by: CGAffineTransform(rotationAngle: rad))
            ci = ci.transformed(by: CGAffineTransform(translationX: -ci.extent.origin.x, y: -ci.extent.origin.y))
        }
        return ciContext.createCGImage(ci, from: ci.extent)
    }

    static func crop(_ image: CGImage, to rect: CGRect) -> CGImage? {
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let clamped = rect.integral.intersection(bounds)
        guard clamped.width >= 1, clamped.height >= 1 else { return nil }
        return image.cropping(to: clamped)
    }

    static func cropAspect(_ image: CGImage, ratioW: CGFloat, ratioH: CGFloat, rounded: Bool = false) -> CGImage? {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let target = ratioW / ratioH
        let cropRect: CGRect
        if w / h > target {
            let newW = h * target
            cropRect = CGRect(x: (w - newW) / 2, y: 0, width: newW, height: h)
        } else {
            let newH = w / target
            cropRect = CGRect(x: 0, y: (h - newH) / 2, width: w, height: newH)
        }
        guard let cropped = crop(image, to: cropRect) else { return nil }
        if !rounded { return cropped }
        guard let ctx = CGContext(
            data: nil, width: cropped.width, height: cropped.height,
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return cropped }
        let r = CGRect(x: 0, y: 0, width: cropped.width, height: cropped.height)
        let radius = min(r.width, r.height) * (ratioW == ratioH ? 0.5 : 0.08)
        let path = CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
        ctx.addPath(path)
        ctx.clip()
        ctx.draw(cropped, in: r)
        return ctx.makeImage()
    }

    static func autoTrim(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return image }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let ptr = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        let r0 = ptr[0], g0 = ptr[1], b0 = ptr[2], a0 = ptr[3]
        func isBG(_ x: Int, _ y: Int) -> Bool {
            let idx = (y * w + x) * 4
            if a0 < 10 { return ptr[idx + 3] < 10 }
            return abs(Int(ptr[idx]) - Int(r0)) < 12 && abs(Int(ptr[idx + 1]) - Int(g0)) < 12 && abs(Int(ptr[idx + 2]) - Int(b0)) < 12
        }
        var minX = w, maxX = 0, minY = h, maxY = 0
        for y in 0..<h {
            for x in 0..<w where !isBG(x, y) {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
        guard minX < maxX, minY < maxY else { return image }
        return crop(image, to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))
    }

    static func applyFilter(_ image: CGImage, preset: ImageFilterPreset, exposure: Double = 0, saturation: Double = 1, contrast: Double = 1) -> CGImage? {
        var ci = CIImage(cgImage: image)
        switch preset {
        case .none: break
        case .auto:
            for filter in ci.autoAdjustmentFilters() {
                filter.setValue(ci, forKey: kCIInputImageKey)
                if let out = filter.outputImage { ci = out }
            }
        case .noir:
            let f = CIFilter.photoEffectNoir(); f.inputImage = ci; ci = f.outputImage ?? ci
        case .mono:
            let f = CIFilter.photoEffectMono(); f.inputImage = ci; ci = f.outputImage ?? ci
        case .chrome:
            let f = CIFilter.photoEffectChrome(); f.inputImage = ci; ci = f.outputImage ?? ci
        case .vivid:
            let f = CIFilter.vibrance(); f.inputImage = ci; f.amount = 0.7; ci = f.outputImage ?? ci
        case .sharpen:
            let f = CIFilter.sharpenLuminance(); f.inputImage = ci; f.sharpness = 0.75; ci = f.outputImage ?? ci
        case .invert:
            let f = CIFilter.colorInvert(); f.inputImage = ci; ci = f.outputImage ?? ci
        }
        if abs(exposure) > 0.01 {
            let f = CIFilter.exposureAdjust(); f.inputImage = ci; f.ev = Float(exposure); ci = f.outputImage ?? ci
        }
        if abs(saturation - 1) > 0.01 || abs(contrast - 1) > 0.01 {
            let f = CIFilter.colorControls()
            f.inputImage = ci
            f.saturation = Float(saturation)
            f.contrast = Float(contrast)
            ci = f.outputImage ?? ci
        }
        return ciContext.createCGImage(ci, from: ci.extent)
    }

    /// On-device Vision background removal using Apple's foreground instance mask.
    static func removeBackground(_ image: CGImage) -> Result<CGImage, ToolError> {
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            guard let observation = request.results?.first else {
                return .failure("No foreground subject detected.")
            }
            let maskBuffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances, from: handler)
            let maskCI = CIImage(cvPixelBuffer: maskBuffer)
            let origCI = CIImage(cgImage: image)
            let blend = CIFilter.blendWithMask()
            blend.inputImage = origCI
            blend.backgroundImage = CIImage.empty().cropped(to: origCI.extent)
            blend.maskImage = maskCI
            guard let out = blend.outputImage, let cg = ciContext.createCGImage(out, from: origCI.extent) else {
                return .failure("Failed to composite subject mask.")
            }
            return .success(cg)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    /// Auto-detect and blur/pixelate faces or text regions for privacy.
    static func redact(_ image: CGImage, faces: Bool, text: Bool, pixelScale: Float = 28) -> (image: CGImage, count: Int) {
        var rects: [CGRect] = []
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        var requests: [VNRequest] = []
        let faceReq = VNDetectFaceRectanglesRequest()
        let textReq = VNRecognizeTextRequest()
        textReq.recognitionLevel = .fast
        if faces { requests.append(faceReq) }
        if text { requests.append(textReq) }
        try? handler.perform(requests)
        if faces {
            for r in faceReq.results ?? [] {
                let b = r.boundingBox
                rects.append(CGRect(x: b.minX * w, y: b.minY * h, width: b.width * w, height: b.height * h).insetBy(dx: -8, dy: -8))
            }
        }
        if text {
            for r in textReq.results ?? [] {
                let b = r.boundingBox
                rects.append(CGRect(x: b.minX * w, y: b.minY * h, width: b.width * w, height: b.height * h).insetBy(dx: -4, dy: -4))
            }
        }
        guard !rects.isEmpty else { return (image, 0) }
        let ci = CIImage(cgImage: image)
        let pix = CIFilter.pixellate()
        pix.inputImage = ci
        pix.scale = pixelScale
        guard let pixelated = pix.outputImage?.cropped(to: ci.extent),
              let blurredCG = ciContext.createCGImage(pixelated, from: ci.extent),
              let ctx = CGContext(
                  data: nil, width: image.width, height: image.height,
                  bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else { return (image, 0) }
        let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        ctx.draw(image, in: full)
        for rect in rects {
            let clamped = rect.intersection(full)
            if clamped.width > 1, clamped.height > 1 {
                ctx.saveGState()
                ctx.clip(to: clamped)
                ctx.draw(blurredCG, in: full)
                ctx.restoreGState()
            }
        }
        return (ctx.makeImage() ?? image, rects.count)
    }

    static func watermark(_ image: CGImage, text: String, opacity: CGFloat, fontSize: CGFloat, tiled: Bool) -> CGImage? {
        guard !text.isEmpty else { return image }
        let w = image.width, h = image.height
        let ns = NSImage(size: NSSize(width: w, height: h))
        ns.lockFocus()
        NSImage(cgImage: image, size: NSSize(width: w, height: h)).draw(at: .zero, from: .zero, operation: .copy, fraction: 1)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: max(12, fontSize), weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(opacity),
            .shadow: {
                let s = NSShadow()
                s.shadowColor = NSColor.black.withAlphaComponent(opacity * 0.6)
                s.shadowBlurRadius = 4
                return s
            }(),
        ]
        let str = NSAttributedString(string: text, attributes: attrs)
        let sz = str.size()
        if tiled {
            let stepX = max(sz.width + 80, 180)
            let stepY = max(sz.height + 80, 140)
            if let cg = NSGraphicsContext.current?.cgContext {
                var y: CGFloat = -CGFloat(h)
                while y < CGFloat(h) * 2 {
                    var x: CGFloat = -CGFloat(w)
                    while x < CGFloat(w) * 2 {
                        cg.saveGState()
                        cg.translateBy(x: x, y: y)
                        cg.rotate(by: -.pi / 6)
                        str.draw(at: .zero)
                        cg.restoreGState()
                        x += stepX
                    }
                    y += stepY
                }
            }
        } else {
            str.draw(at: NSPoint(x: CGFloat(w) - sz.width - 24, y: 24))
        }
        ns.unlockFocus()
        return ns.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    static func stitch(_ images: [CGImage], mode: ImageStitchMode, spacing: Int = 8) -> CGImage? {
        guard !images.isEmpty else { return nil }
        if images.count == 1 { return images[0] }
        let gap = CGFloat(spacing)
        let canvasW: CGFloat
        let canvasH: CGFloat
        var frames: [CGRect] = []
        switch mode {
        case .horizontal:
            let totalW = images.reduce(CGFloat(0)) { $0 + CGFloat($1.width) } + gap * CGFloat(images.count - 1)
            let maxH = CGFloat(images.map(\.height).max() ?? 1)
            canvasW = totalW; canvasH = maxH
            var x: CGFloat = 0
            for img in images {
                frames.append(CGRect(x: x, y: (maxH - CGFloat(img.height)) / 2, width: CGFloat(img.width), height: CGFloat(img.height)))
                x += CGFloat(img.width) + gap
            }
        case .vertical:
            let maxW = CGFloat(images.map(\.width).max() ?? 1)
            let totalH = images.reduce(CGFloat(0)) { $0 + CGFloat($1.height) } + gap * CGFloat(images.count - 1)
            canvasW = maxW; canvasH = totalH
            var y = totalH
            for img in images {
                y -= CGFloat(img.height)
                frames.append(CGRect(x: (maxW - CGFloat(img.width)) / 2, y: y, width: CGFloat(img.width), height: CGFloat(img.height)))
                y -= gap
            }
        case .grid:
            let cols = 2
            let rows = (images.count + 1) / 2
            let cellW = CGFloat(images.map(\.width).max() ?? 1)
            let cellH = CGFloat(images.map(\.height).max() ?? 1)
            canvasW = cellW * CGFloat(cols) + gap * CGFloat(cols - 1)
            canvasH = cellH * CGFloat(rows) + gap * CGFloat(rows - 1)
            for (idx, img) in images.enumerated() {
                let r = idx / cols, c = idx % cols
                let x = CGFloat(c) * (cellW + gap) + (cellW - CGFloat(img.width)) / 2
                let y = canvasH - CGFloat(r + 1) * cellH - CGFloat(r) * gap + (cellH - CGFloat(img.height)) / 2
                frames.append(CGRect(x: x, y: y, width: CGFloat(img.width), height: CGFloat(img.height)))
            }
        }
        guard let ctx = CGContext(
            data: nil, width: max(1, Int(canvasW)), height: max(1, Int(canvasH)),
            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        for (img, frame) in zip(images, frames) {
            ctx.draw(img, in: frame)
        }
        return ctx.makeImage()
    }

    /// Exports a full macOS AppIcon .iconset folder and optional .icns using iconutil.
    static func exportIconPack(from image: CGImage, to folder: URL) -> Result<String, ToolError> {
        let iconset = folder.appendingPathComponent("AppIcon.iconset")
        let fm = FileManager.default
        do {
            try? fm.removeItem(at: iconset)
            try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
            let specs: [(String, Int)] = [
                ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
                ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
                ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
                ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
                ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
            ]
            for (name, px) in specs {
                if let resized = resize(image, width: px, height: px),
                   let data = encode(resized, format: .png) {
                    try data.write(to: iconset.appendingPathComponent(name))
                }
            }
            for fav in [16, 32, 48, 180, 192, 512] {
                if let resized = resize(image, width: fav, height: fav),
                   let data = encode(resized, format: .png) {
                    try data.write(to: folder.appendingPathComponent("favicon-\(fav)x\(fav).png"))
                }
            }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
            proc.arguments = ["-c", "icns", iconset.path, "-o", folder.appendingPathComponent("AppIcon.icns").path]
            try? proc.run()
            proc.waitUntilExit()
            return .success("Exported AppIcon.icns, AppIcon.iconset & favicon PNGs to \(folder.lastPathComponent)/")
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }
}
