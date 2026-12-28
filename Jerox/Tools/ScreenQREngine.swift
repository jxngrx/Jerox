import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import Vision

enum BarcodeKind: String, CaseIterable, Identifiable {
    case qr = "QR Code"
    case code128 = "Code 128"
    case aztec = "Aztec"
    case pdf417 = "PDF417"
    var id: String { rawValue }
}

enum ScreenQREngine {
    static let context = CIContext()

    static func generateBarcode(
        payload: String,
        kind: BarcodeKind,
        foreground: NSColor = .black,
        background: NSColor = .white,
        scale: CGFloat = 10
    ) -> CGImage? {
        guard !payload.isEmpty, let data = payload.data(using: .utf8) else { return nil }
        let rawCI: CIImage?
        switch kind {
        case .qr:
            let f = CIFilter.qrCodeGenerator()
            f.message = data
            f.correctionLevel = "M"
            rawCI = f.outputImage
        case .code128:
            let f = CIFilter.code128BarcodeGenerator()
            f.message = data
            rawCI = f.outputImage
        case .aztec:
            let f = CIFilter.aztecCodeGenerator()
            f.message = data
            rawCI = f.outputImage
        case .pdf417:
            let f = CIFilter.pdf417BarcodeGenerator()
            f.message = data
            rawCI = f.outputImage
        }
        guard var image = rawCI else { return nil }
        let color = CIFilter.falseColor()
        color.inputImage = image
        color.color0 = CIColor(color: foreground) ?? CIColor.black
        color.color1 = CIColor(color: background) ?? CIColor.white
        if let colored = color.outputImage { image = colored }
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return context.createCGImage(scaled, from: scaled.extent)
    }

    static func scanBarcodes(in image: CGImage) -> [String] {
        let req = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do {
            try handler.perform([req])
            return (req.results ?? []).compactMap(\.payloadStringValue)
        } catch {
            return []
        }
    }

    static func captureScreenshot(mode: String, delaySeconds: Int = 0, outputURL: URL) -> Result<URL, ToolError> {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        var args: [String] = []
        if delaySeconds > 0 { args += ["-T", "\(delaySeconds)"] }
        switch mode {
        case "region": args.append("-i")
        case "window": args += ["-i", "-w"]
        default:
            // Without a rectangle only the main display is taken; people mean the one they are looking at.
            var display = CGMainDisplayID(), count: UInt32 = 0
            if let point = CGEvent(source: nil)?.location { CGGetDisplaysWithPoint(point, 1, &display, &count) }
            let area = CGDisplayBounds(display)
            args.append("-R\(Int(area.minX)),\(Int(area.minY)),\(Int(area.width)),\(Int(area.height))")
        }
        args.append(outputURL.path)
        proc.arguments = args
        do {
            try proc.run()
            proc.waitUntilExit()
            if FileManager.default.fileExists(atPath: outputURL.path) {
                return .success(outputURL)
            }
            return .failure("Capture cancelled.")
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    static func pickScreenColor(done: @escaping (NSColor?) -> Void) {
        NSColorSampler().show { color in
            DispatchQueue.main.async { done(color) }
        }
    }
}
