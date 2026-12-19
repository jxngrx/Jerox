import SwiftUI
import UniformTypeIdentifiers

struct ToolError: LocalizedError, Equatable, ExpressibleByStringLiteral {
    var message: String
    init(_ message: String) { self.message = message }
    init(stringLiteral value: String) { self.message = value }
    var errorDescription: String? { message }
}

enum ToolCategory: String, CaseIterable, Identifiable {
    case home
    case image
    case pdf
    case screenQR
    case media
    case text
    case developer
    case color
    case files
    case resources

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Overview"
        case .image: "Image Studio"
        case .pdf: "PDF Studio"
        case .screenQR: "Screen & QR"
        case .media: "Audio & Video"
        case .text: "Text & Writing"
        case .developer: "Dev & Crypto"
        case .color: "Color & Design"
        case .files: "Files & System"
        case .resources: "Resources"
        }
    }

    var shortTitle: String {
        switch self {
        case .home: "Overview"
        case .image: "Images"
        case .pdf: "PDFs"
        case .screenQR: "Screen & QR"
        case .media: "Media"
        case .text: "Text"
        case .developer: "Dev"
        case .color: "Color"
        case .files: "Files"
        case .resources: "Resources"
        }
    }

    var symbol: String {
        switch self {
        case .home: "sparkles"
        case .image: "photo.stack.fill"
        case .pdf: "doc.richtext.fill"
        case .screenQR: "qrcode.viewfinder"
        case .media: "film.stack.fill"
        case .text: "textformat.abc"
        case .developer: "chevron.left.forwardslash.chevron.right"
        case .color: "paintpalette.fill"
        case .files: "folder.fill"
        case .resources: "books.vertical.fill"
        }
    }

    var color: Color {
        switch self {
        case .home: Color(red: 0.04, green: 0.52, blue: 1.0)
        case .image: Color(red: 0.96, green: 0.38, blue: 0.36)
        case .pdf: Color(red: 0.92, green: 0.27, blue: 0.29)
        case .screenQR: Color(red: 0.20, green: 0.68, blue: 0.98)
        case .media: Color(red: 0.64, green: 0.36, blue: 0.98)
        case .text: Color(red: 0.14, green: 0.72, blue: 0.56)
        case .developer: Color(red: 0.24, green: 0.48, blue: 0.98)
        case .color: Color(red: 0.98, green: 0.56, blue: 0.18)
        case .files: Color(red: 0.34, green: 0.56, blue: 0.78)
        case .resources: Color(red: 0.85, green: 0.36, blue: 0.66)
        }
    }

    var subtitle: String {
        switch self {
        case .home: "All your offline Mac tools, ready where you work."
        case .image: "Convert, resize, crop, compress, remove background, redact, stitch, icons."
        case .pdf: "Images to PDF, merge, split, rotate, compress, OCR, sign, watermark, lock."
        case .screenQR: "Screen OCR, screenshots, pin windows, eyedropper, QR & barcode studio."
        case .media: "Transcribe with Whisper, video to GIF, trim, extract audio, compress, TTS."
        case .text: "Case, clean, sort, diff, extractors, find/replace, markdown, AI rewrite."
        case .developer: "JSON, codegen, encoders, JWT, hashes, AES, UUID, regex, epoch, cron, CIDR."
        case .color: "Converters, WCAG contrast, palettes, gradients, typography, font browser."
        case .files: "Archives, bulk rename, duplicates, checksums, tree, disk, keep awake, shelf."
        case .resources: "Offline cheat sheets, HTTP codes, MIME types, ASCII, snippets & templates."
        }
    }
}

enum ToolID: String, CaseIterable, Identifiable {
    // Image
    case imageConvert, imageResize, imageCrop, imageCompress, imageRemoveBG
    case imageRedact, imageMetadata, imageWatermark, imageStitch, imageIconGen
    case imageFilters, imageBase64
    // PDF
    case imagesToPDF, pdfToImages, pdfMerge, pdfSplit, pdfOrganize
    case pdfCompress, pdfToText, pdfWatermark, pdfLock, pdfSign, markdownToPDF
    // Screen & QR
    case screenOCR, screenshotCapture, screenColorPicker, pinFloatingImage
    case qrGenerator, qrScanner, fileOCR
    // Media
    case mediaTranscribe, videoToGIF, videoToAudio, mediaTrim
    case mediaCompress, videoFrame, mediaMute, audioConvert, textToSpeech
    // Text
    case textCase, textClean, textDiff, textExtract, textStats, textRegexReplace
    case textMarkdown, textLorem, textRephrase
    // Dev & Crypto
    case devJSON, devCodegen, devEncode, devJWT, devHash, devAES
    case devGenerators, devRegex, devTimestamp, devCron, devChmod
    case devBase, devCIDR, devCurl, devFormat
    // Color & Design
    case colorConvert, colorContrast, colorPalette, colorGradient, colorUnits, fontBrowser
    // Files & System
    case fileArchive, fileBulkRename, fileDuplicates, fileChecksum
    case fileTree, fileDisk, keepAwake, dropShelf, clipboardStack, devPorts
    // Resources
    case cheatSheets, savedSnippets

    var id: String { rawValue }
}

struct ToolDescriptor: Identifiable {
    let id: ToolID
    let category: ToolCategory
    let title: String
    let subtitle: String
    let symbol: String
    let keywords: [String]
}

enum ToolCatalog {
    static let all: [ToolDescriptor] = [
        // Image
        ToolDescriptor(id: .imageConvert, category: .image, title: "Convert Format", subtitle: "PNG, JPEG, HEIC, TIFF, BMP, GIF, PDF", symbol: "arrow.triangle.2.circlepath", keywords: ["convert", "png", "jpg", "jpeg", "heic", "tiff", "bmp", "webp", "image"]),
        ToolDescriptor(id: .imageResize, category: .image, title: "Resize & Scale", subtitle: "Exact px, %, fit width/height", symbol: "arrow.up.left.and.arrow.down.right", keywords: ["resize", "scale", "dimensions", "width", "height"]),
        ToolDescriptor(id: .imageCrop, category: .image, title: "Crop & Aspect", subtitle: "1:1, 16:9, 4:3, rounded, auto-trim", symbol: "crop", keywords: ["crop", "trim", "ratio", "square", "circle"]),
        ToolDescriptor(id: .imageCompress, category: .image, title: "Compress Image", subtitle: "Quality slider & live size savings", symbol: "arrow.down.right.and.arrow.up.left", keywords: ["compress", "optimize", "shrink", "size"]),
        ToolDescriptor(id: .imageRemoveBG, category: .image, title: "Remove Background", subtitle: "On-device Vision subject cutout", symbol: "person.and.background.dotted", keywords: ["background", "remove", "cutout", "transparent", "mask"]),
        ToolDescriptor(id: .imageRedact, category: .image, title: "Blur & Redact", subtitle: "Auto-detect & blur faces or text", symbol: "eye.slash.fill", keywords: ["redact", "blur", "pixelate", "face", "privacy"]),
        ToolDescriptor(id: .imageMetadata, category: .image, title: "EXIF & Metadata", subtitle: "Inspect & strip GPS/camera tags", symbol: "info.circle", keywords: ["exif", "metadata", "gps", "strip", "privacy"]),
        ToolDescriptor(id: .imageWatermark, category: .image, title: "Watermark", subtitle: "Add text overlay or tiled mark", symbol: "text.below.photo", keywords: ["watermark", "stamp", "copyright", "overlay"]),
        ToolDescriptor(id: .imageStitch, category: .image, title: "Combine & Stitch", subtitle: "Horizontal, vertical, or grid collage", symbol: "rectangle.split.2x2", keywords: ["stitch", "combine", "merge", "collage", "join"]),
        ToolDescriptor(id: .imageIconGen, category: .image, title: "App Icon Pack", subtitle: "Export .icns, iconset & favicons", symbol: "app.badge.fill", keywords: ["icon", "icns", "favicon", "appicon", "mac"]),
        ToolDescriptor(id: .imageFilters, category: .image, title: "Enhance & Filters", subtitle: "Auto-enhance, B&W, sharpen, adjust", symbol: "camera.filters", keywords: ["filter", "enhance", "grayscale", "sharpen", "invert"]),
        ToolDescriptor(id: .imageBase64, category: .image, title: "Image ↔ Base64", subtitle: "Encode data URI or decode image", symbol: "number.square", keywords: ["base64", "datauri", "uri", "encode"]),

        // PDF
        ToolDescriptor(id: .imagesToPDF, category: .pdf, title: "Images → PDF", subtitle: "Turn images into a multi-page PDF", symbol: "photo.on.rectangle.angled", keywords: ["img to pdf", "image to pdf", "photos", "pdf"]),
        ToolDescriptor(id: .pdfToImages, category: .pdf, title: "PDF → Images", subtitle: "Render pages to PNG/JPEG at custom DPI", symbol: "doc.on.doc", keywords: ["pdf to image", "pdf to png", "render", "export"]),
        ToolDescriptor(id: .pdfMerge, category: .pdf, title: "Merge PDFs", subtitle: "Combine multiple PDFs in order", symbol: "doc.badge.plus", keywords: ["merge", "combine", "join", "pdf"]),
        ToolDescriptor(id: .pdfSplit, category: .pdf, title: "Split / Extract", subtitle: "Extract ranges like 1-3, 5, 8-", symbol: "scissors", keywords: ["split", "extract", "pages", "pdf"]),
        ToolDescriptor(id: .pdfOrganize, category: .pdf, title: "Organize Pages", subtitle: "Reorder, rotate, or delete pages", symbol: "square.grid.3x2", keywords: ["rotate", "reorder", "delete", "pages"]),
        ToolDescriptor(id: .pdfCompress, category: .pdf, title: "Compress PDF", subtitle: "Downscale pages for smaller files", symbol: "arrow.down.doc", keywords: ["compress", "shrink", "optimize", "pdf"]),
        ToolDescriptor(id: .pdfToText, category: .pdf, title: "PDF → Text & OCR", subtitle: "Extract text with Vision OCR fallback", symbol: "doc.plaintext", keywords: ["pdf text", "ocr", "markdown", "extract"]),
        ToolDescriptor(id: .pdfWatermark, category: .pdf, title: "Watermark & Numbers", subtitle: "Stamp text and page numbers", symbol: "number", keywords: ["watermark", "page numbers", "stamp", "header"]),
        ToolDescriptor(id: .pdfLock, category: .pdf, title: "Lock / Unlock PDF", subtitle: "Add or remove PDF password", symbol: "lock.doc", keywords: ["lock", "unlock", "password", "encrypt", "decrypt"]),
        ToolDescriptor(id: .pdfSign, category: .pdf, title: "Sign PDF", subtitle: "Draw signature & stamp onto page", symbol: "signature", keywords: ["sign", "signature", "stamp", "pdf"]),
        ToolDescriptor(id: .markdownToPDF, category: .pdf, title: "Markdown / Text → PDF", subtitle: "Format notes into a clean PDF", symbol: "doc.text.below.ecg", keywords: ["markdown to pdf", "text to pdf", "html"]),

        // Screen & QR
        ToolDescriptor(id: .screenOCR, category: .screenQR, title: "Read Screen Text", subtitle: "Drag anywhere to capture OCR text", symbol: "text.viewfinder", keywords: ["ocr", "screen", "read", "capture"]),
        ToolDescriptor(id: .screenshotCapture, category: .screenQR, title: "Screenshot Capture", subtitle: "Selection, window, full screen, timer", symbol: "camera.viewfinder", keywords: ["screenshot", "capture", "snap", "timer"]),
        ToolDescriptor(id: .screenColorPicker, category: .screenQR, title: "Screen Eyedropper", subtitle: "Pick any pixel color on screen", symbol: "eyedropper.halffull", keywords: ["color", "eyedropper", "picker", "hex"]),
        ToolDescriptor(id: .pinFloatingImage, category: .screenQR, title: "Pin Image Window", subtitle: "Keep a floating reference on top", symbol: "pin.fill", keywords: ["pin", "float", "overlay", "reference"]),
        ToolDescriptor(id: .qrGenerator, category: .screenQR, title: "QR & Barcode Studio", subtitle: "URL, Wi-Fi, vCard, Code128, Aztec", symbol: "qrcode", keywords: ["qr", "barcode", "wifi", "vcard", "code128"]),
        ToolDescriptor(id: .qrScanner, category: .screenQR, title: "Scan QR / Barcode", subtitle: "Decode codes from any image file", symbol: "barcode.viewfinder", keywords: ["scan", "qr", "decode", "barcode"]),
        ToolDescriptor(id: .fileOCR, category: .screenQR, title: "OCR from Image", subtitle: "Extract text from PNG/JPG/HEIC", symbol: "doc.text.image", keywords: ["ocr", "image text", "extract"]),

        // Media
        ToolDescriptor(id: .mediaTranscribe, category: .media, title: "File → Transcript", subtitle: "Offline Whisper TXT / SRT / VTT", symbol: "waveform.badge.mic", keywords: ["transcribe", "whisper", "srt", "vtt", "subtitle", "audio"]),
        ToolDescriptor(id: .videoToGIF, category: .media, title: "Video → GIF", subtitle: "Trim, FPS, width, animated loop", symbol: "photo.tv", keywords: ["gif", "video", "convert", "animation"]),
        ToolDescriptor(id: .videoToAudio, category: .media, title: "Extract Audio", subtitle: "Pull M4A or WAV from video", symbol: "music.note", keywords: ["audio", "extract", "m4a", "wav", "mp4"]),
        ToolDescriptor(id: .mediaTrim, category: .media, title: "Trim Media", subtitle: "Cut video or audio clip range", symbol: "timeline.selection", keywords: ["trim", "cut", "clip", "video", "audio"]),
        ToolDescriptor(id: .mediaCompress, category: .media, title: "Compress Video", subtitle: "Resize to 1080p, 720p, or 540p", symbol: "film", keywords: ["compress", "resize", "video", "shrink"]),
        ToolDescriptor(id: .videoFrame, category: .media, title: "Grab Video Frame", subtitle: "Export high-res PNG at timestamp", symbol: "photo.fill", keywords: ["frame", "still", "thumbnail", "snapshot"]),
        ToolDescriptor(id: .mediaMute, category: .media, title: "Mute Video", subtitle: "Strip audio track cleanly", symbol: "speaker.slash.fill", keywords: ["mute", "silent", "strip audio"]),
        ToolDescriptor(id: .audioConvert, category: .media, title: "Convert Audio", subtitle: "M4A, WAV, AIFF, CAF", symbol: "waveform", keywords: ["audio", "convert", "wav", "aiff", "m4a", "caf"]),
        ToolDescriptor(id: .textToSpeech, category: .media, title: "Text to Speech", subtitle: "Speak or export voice audio", symbol: "speaker.wave.3.fill", keywords: ["tts", "speech", "voice", "read aloud"]),

        // Text
        ToolDescriptor(id: .textCase, category: .text, title: "Case Converter", subtitle: "camel, snake, kebab, Pascal, Title", symbol: "textformat", keywords: ["case", "upper", "lower", "camel", "snake", "kebab", "title"]),
        ToolDescriptor(id: .textClean, category: .text, title: "Clean & Transform", subtitle: "Trim, dedupe, sort, wrap, slug, strip MD", symbol: "wand.and.stars", keywords: ["clean", "sort", "dedupe", "lines", "slug", "markdown", "quotes"]),
        ToolDescriptor(id: .textDiff, category: .text, title: "Text Diff Checker", subtitle: "Compare two texts line by line", symbol: "arrow.left.arrow.right", keywords: ["diff", "compare", "changes", "patch"]),
        ToolDescriptor(id: .textExtract, category: .text, title: "Extractors", subtitle: "Emails, URLs, IPs, numbers, hashtags", symbol: "line.3.horizontal.decrease.circle", keywords: ["extract", "email", "url", "ip", "hashtag", "phone"]),
        ToolDescriptor(id: .textStats, category: .text, title: "Stats & Unicode", subtitle: "Words, reading time & invisible chars", symbol: "chart.bar.doc.horizontal", keywords: ["count", "words", "chars", "unicode", "invisible"]),
        ToolDescriptor(id: .textRegexReplace, category: .text, title: "Find & Replace", subtitle: "Plain or Regex with match count", symbol: "magnifyingglass", keywords: ["find", "replace", "regex"]),
        ToolDescriptor(id: .textMarkdown, category: .text, title: "Markdown Preview", subtitle: "Live preview & HTML/MD strip", symbol: "doc.richtext", keywords: ["markdown", "preview", "html"]),
        ToolDescriptor(id: .textLorem, category: .text, title: "Lorem Ipsum", subtitle: "Generate placeholder copy", symbol: "text.alignleft", keywords: ["lorem", "dummy", "placeholder"]),
        ToolDescriptor(id: .textRephrase, category: .text, title: "AI Rewrite Studio", subtitle: "Tone presets & custom prompts", symbol: "sparkles", keywords: ["rephrase", "rewrite", "ai", "tone", "grammar"]),

        // Dev & Crypto
        ToolDescriptor(id: .devJSON, category: .developer, title: "JSON Studio", subtitle: "Format, minify, validate, CSV & table", symbol: "curlybraces", keywords: ["json", "format", "minify", "validate", "csv"]),
        ToolDescriptor(id: .devCodegen, category: .developer, title: "JSON → Code", subtitle: "Swift Codable & TypeScript types", symbol: "swift", keywords: ["swift", "codable", "typescript", "interface", "model"]),
        ToolDescriptor(id: .devEncode, category: .developer, title: "Encode / Decode", subtitle: "Base64, URL, HTML, Hex, Binary, Escape", symbol: "arrow.left.arrow.right.square", keywords: ["base64", "url", "html", "hex", "binary", "escape"]),
        ToolDescriptor(id: .devJWT, category: .developer, title: "JWT Inspector", subtitle: "Decode header, payload & expiry", symbol: "key.horizontal", keywords: ["jwt", "token", "decode", "claims", "auth"]),
        ToolDescriptor(id: .devHash, category: .developer, title: "Hash & HMAC", subtitle: "MD5, SHA-1/256/512, HMAC-SHA256", symbol: "number", keywords: ["hash", "sha256", "md5", "hmac", "checksum"]),
        ToolDescriptor(id: .devAES, category: .developer, title: "AES-GCM Vault", subtitle: "Encrypt & decrypt text locally", symbol: "lock.shield", keywords: ["aes", "encrypt", "decrypt", "crypto"]),
        ToolDescriptor(id: .devGenerators, category: .developer, title: "ID & Password Gen", subtitle: "UUID, NanoID, passwords, tokens", symbol: "die.face.5", keywords: ["uuid", "password", "nanoid", "token", "random"]),
        ToolDescriptor(id: .devRegex, category: .developer, title: "Regex Tester", subtitle: "Live matches & capture groups", symbol: "text.magnifyingglass", keywords: ["regex", "pattern", "match", "groups"]),
        ToolDescriptor(id: .devTimestamp, category: .developer, title: "Epoch & Timezones", subtitle: "Unix s/ms ↔ ISO & world zones", symbol: "clock", keywords: ["timestamp", "epoch", "unix", "date", "timezone"]),
        ToolDescriptor(id: .devCron, category: .developer, title: "Cron Explainer", subtitle: "Human meaning & next 5 runs", symbol: "calendar.badge.clock", keywords: ["cron", "schedule", "crontab"]),
        ToolDescriptor(id: .devChmod, category: .developer, title: "Chmod Calculator", subtitle: "755 ↔ rwxr-xr-x interactive", symbol: "terminal", keywords: ["chmod", "permissions", "octal", "unix"]),
        ToolDescriptor(id: .devBase, category: .developer, title: "Number Bases", subtitle: "Binary, Octal, Decimal, Hex", symbol: "01.square", keywords: ["binary", "hex", "octal", "decimal", "radix"]),
        ToolDescriptor(id: .devCIDR, category: .developer, title: "IP / CIDR Subnet", subtitle: "Range, mask, broadcast & hosts", symbol: "network", keywords: ["cidr", "subnet", "ip", "netmask"]),
        ToolDescriptor(id: .devCurl, category: .developer, title: "cURL → Code", subtitle: "Swift URLSession, fetch, Python", symbol: "arrow.up.right.square", keywords: ["curl", "fetch", "python", "http", "swift"]),
        ToolDescriptor(id: .devFormat, category: .developer, title: "XML / SQL / CSS", subtitle: "Quick indent & minify formatters", symbol: "doc.badge.gearshape", keywords: ["xml", "sql", "css", "html", "format", "minify"]),

        // Color & Design
        ToolDescriptor(id: .colorConvert, category: .color, title: "Color Converter", subtitle: "HEX, RGB, HSL, HSV, CMYK, OKLCH", symbol: "drop.fill", keywords: ["color", "hex", "rgb", "hsl", "oklch", "cmyk"]),
        ToolDescriptor(id: .colorContrast, category: .color, title: "WCAG Contrast", subtitle: "AA/AAA accessibility checker", symbol: "circle.lefthalf.filled", keywords: ["contrast", "wcag", "accessibility", "a11y"]),
        ToolDescriptor(id: .colorPalette, category: .color, title: "Palette & Shades", subtitle: "50–950 scale & color harmonies", symbol: "swatchpalette", keywords: ["palette", "shades", "tailwind", "harmony"]),
        ToolDescriptor(id: .colorGradient, category: .color, title: "Gradient Builder", subtitle: "Live preview → CSS & SwiftUI", symbol: "rectangle.fill.on.rectangle.fill", keywords: ["gradient", "linear", "css", "swiftui"]),
        ToolDescriptor(id: .colorUnits, category: .color, title: "CSS & Aspect Units", subtitle: "px ↔ rem ↔ pt & ratio solver", symbol: "ruler", keywords: ["px", "rem", "em", "pt", "aspect", "ratio"]),
        ToolDescriptor(id: .fontBrowser, category: .color, title: "Font Browser", subtitle: "Preview installed Mac fonts", symbol: "textformat.size", keywords: ["font", "typography", "family", "preview"]),

        // Files & System
        ToolDescriptor(id: .fileArchive, category: .files, title: "ZIP Archive", subtitle: "Compress or extract archives", symbol: "archivebox.fill", keywords: ["zip", "archive", "extract", "compress"]),
        ToolDescriptor(id: .fileBulkRename, category: .files, title: "Bulk Renamer", subtitle: "Live preview, regex, numbers, dates", symbol: "pencil.and.list.clipboard", keywords: ["rename", "bulk", "batch", "files"]),
        ToolDescriptor(id: .fileDuplicates, category: .files, title: "Duplicate Finder", subtitle: "SHA-256 duplicate scan & Trash", symbol: "doc.on.doc.fill", keywords: ["duplicate", "cleanup", "hash", "files"]),
        ToolDescriptor(id: .fileChecksum, category: .files, title: "File Checksum", subtitle: "Verify MD5 / SHA-256 / SHA-512", symbol: "checkmark.shield.fill", keywords: ["checksum", "sha256", "md5", "verify"]),
        ToolDescriptor(id: .fileTree, category: .files, title: "Directory Tree", subtitle: "ASCII folder map for READMEs", symbol: "list.bullet.indent", keywords: ["tree", "directory", "folder", "ascii"]),
        ToolDescriptor(id: .fileDisk, category: .files, title: "Folder Disk Map", subtitle: "Find largest subfolders & files", symbol: "internaldrive.fill", keywords: ["disk", "size", "storage", "space"]),
        ToolDescriptor(id: .keepAwake, category: .files, title: "Keep Mac Awake", subtitle: "Prevent sleep with timer presets", symbol: "cup.and.saucer.fill", keywords: ["awake", "caffeinate", "sleep", "power"]),
        ToolDescriptor(id: .dropShelf, category: .files, title: "Floating Drop Shelf", subtitle: "Park files across Spaces & apps", symbol: "tray.and.arrow.down.fill", keywords: ["shelf", "tray", "drop", "park"]),
        ToolDescriptor(id: .clipboardStack, category: .files, title: "Clipboard Queue", subtitle: "Inspect & copy saved clip stack", symbol: "square.stack.3d.up.fill", keywords: ["stack", "queue", "clipboard"]),
        ToolDescriptor(id: .devPorts, category: .files, title: "Local Ports", subtitle: "Inspect listening dev servers", symbol: "point.3.connected.trianglepath.dotted", keywords: ["ports", "localhost", "server", "lsof"]),

        // Resources
        ToolDescriptor(id: .cheatSheets, category: .resources, title: "Cheat Sheets", subtitle: "Git, Regex, Docker, HTTP, MIME, ASCII", symbol: "book.closed.fill", keywords: ["cheatsheet", "git", "http", "mime", "ascii", "docker", "vim", "sql"]),
        ToolDescriptor(id: .savedSnippets, category: .resources, title: "Snippets & Templates", subtitle: "Saved text with {{date}} / {{uuid}}", symbol: "bookmark.fill", keywords: ["snippets", "templates", "saved", "resources"]),
    ]

    static func tools(in category: ToolCategory) -> [ToolDescriptor] {
        all.filter { $0.category == category }
    }

    static func search(_ query: String) -> [ToolDescriptor] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { tool in
            tool.title.lowercased().contains(q)
                || tool.subtitle.lowercased().contains(q)
                || tool.category.title.lowercased().contains(q)
                || tool.keywords.contains { $0.contains(q) }
        }
    }

    static func suggestedCategory(for urls: [URL]) -> ToolCategory {
        guard let first = urls.first else { return .home }
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: first.path, isDirectory: &isDir), isDir.boolValue {
            return .files
        }
        let ext = first.pathExtension.lowercased()
        if ["png", "jpg", "jpeg", "heic", "webp", "tif", "tiff", "bmp", "gif", "svg"].contains(ext) {
            return .image
        }
        if ext == "pdf" { return .pdf }
        if ["mp4", "mov", "m4v", "m4a", "wav", "mp3", "aiff", "caf", "flac", "ogg"].contains(ext) {
            return .media
        }
        if ["json", "xml", "yaml", "yml", "sql", "css", "js", "ts", "swift", "py"].contains(ext) {
            return .developer
        }
        if ["txt", "md", "rtf"].contains(ext) { return .text }
        return .files
    }

    static func descriptor(_ id: ToolID) -> ToolDescriptor? {
        all.first { $0.id == id }
    }
}
