import AppKit
import AVFoundation
import Foundation
import PDFKit
import UniformTypeIdentifiers

enum NotchQuickAction: String, Identifiable, Sendable {
    case m4a = "M4A"
    case wav = "WAV"
    case aiff = "AIFF"
    case caf = "CAF"
    case gif = "GIF"
    case png = "PNG"
    case jpeg = "JPG"
    case heic = "HEIC"
    case pdf = "PDF"
    case removeBG = "No BG"
    case noBGToPDF = "No BG→PDF"
    case gifToShare = "GIF→Share"
    case pdfText = "Text"
    case share = "Share"
    case studio = "Studio"

    var id: String { rawValue }

    static func actions(for url: URL) -> [NotchQuickAction] {
        let ext = url.pathExtension.lowercased()
        let videoExts: Set<String> = ["mov", "mp4", "m4v", "mkv", "avi", "webm"]
        let audioExts: Set<String> = ["mp3", "m4a", "wav", "aiff", "caf", "flac", "aac"]
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "bmp", "webp", "gif"]

        if videoExts.contains(ext) {
            return [.aiff, .caf, .m4a, .wav, .gif, .gifToShare, .share]
        } else if audioExts.contains(ext) {
            return [.aiff, .caf, .m4a, .wav, .share]
        } else if imageExts.contains(ext) {
            return [.png, .jpeg, .heic, .pdf, .removeBG, .noBGToPDF, .share]
        } else if ext == "pdf" {
            return [.pdfText, .png, .studio, .share]
        }
        return [.studio, .share]
    }
}

enum NotchConversionState: Equatable {
    case idle
    case running(fileName: String, sourceURL: URL, progress: Double)
    case completed(outputURL: URL, sourceURL: URL)
    case failed(message: String)
}

@MainActor
final class NotchQuickConverter {
    private var activeTask: Task<Void, Never>?
    private var progressTimer: Timer?
    private weak var activeExport: AVAssetExportSession?

    nonisolated init() {}

    func cancel(state: NotchState) {
        activeTask?.cancel()
        activeTask = nil
        activeExport?.cancelExport()
        activeExport = nil
        progressTimer?.invalidate()
        progressTimer = nil
        state.conversionState = .idle
        NotchSharePicker.performHaptic()
    }

    func run(_ action: NotchQuickAction, on sourceURL: URL, state: NotchState) {
        if action == .share {
            NotchSharePicker.show(for: [sourceURL])
            return
        }
        if action == .studio {
            AppDelegate.shared?.studioState.incomingURLs = [sourceURL]
            AppDelegate.shared?.studioState.category = ToolCatalog.suggestedCategory(for: [sourceURL])
            AppDelegate.shared?.openStudio()
            return
        }

        cancel(state: state)
        let name = sourceURL.lastPathComponent
        state.conversionState = .running(fileName: name, sourceURL: sourceURL, progress: 0.04)
        NotchSharePicker.performHaptic()

        activeTask = Task { [weak self] in
            guard let self else { return }
            let result: Result<URL, ToolError>

            switch action {
            case .m4a:
                result = await self.exportAudio(sourceURL: sourceURL, format: .m4a, state: state)
            case .wav:
                result = await self.exportAudio(sourceURL: sourceURL, format: .wav, state: state)
            case .aiff:
                result = await self.exportAudio(sourceURL: sourceURL, format: .aiff, state: state)
            case .caf:
                result = await self.exportAudio(sourceURL: sourceURL, format: .caf, state: state)
            case .gif:
                let dest = Self.uniqueDestination(for: sourceURL, ext: "gif")
                state.conversionState = .running(fileName: name, sourceURL: sourceURL, progress: 0.35)
                let dur = await MediaEngine.mediaDuration(url: sourceURL)
                result = await MediaEngine.videoToGIF(url: sourceURL, start: 0, end: min(8.0, max(1.0, dur)), fps: 12, maxWidth: 640, destination: dest)
            case .png:
                result = await self.convertImageOrPDFToPNG(sourceURL: sourceURL, format: .png)
            case .jpeg:
                result = await self.convertImageOrPDFToPNG(sourceURL: sourceURL, format: .jpeg)
            case .heic:
                result = await self.convertImageOrPDFToPNG(sourceURL: sourceURL, format: .heic)
            case .pdf:
                result = await self.convertImageOrPDFToPNG(sourceURL: sourceURL, format: .pdf)
            case .removeBG:
                result = await self.removeBackground(sourceURL: sourceURL)
            case .noBGToPDF:
                let cutout = await self.removeBackground(sourceURL: sourceURL)
                switch cutout {
                case .success(let pngURL):
                    result = await self.convertImageOrPDFToPNG(sourceURL: pngURL, format: .pdf)
                case .failure(let err):
                    result = .failure(err)
                }
            case .gifToShare:
                let dest = Self.uniqueDestination(for: sourceURL, ext: "gif")
                state.conversionState = .running(fileName: name, sourceURL: sourceURL, progress: 0.35)
                let dur = await MediaEngine.mediaDuration(url: sourceURL)
                result = await MediaEngine.videoToGIF(url: sourceURL, start: 0, end: min(8.0, max(1.0, dur)), fps: 12, maxWidth: 640, destination: dest)
                if case .success(let gifURL) = result {
                    NotchSharePicker.show(for: [gifURL])
                }
            case .pdfText:
                result = await self.extractPDFText(sourceURL: sourceURL)
            case .share, .studio:
                return
            }

            if Task.isCancelled { return }
            self.progressTimer?.invalidate()
            self.progressTimer = nil
            self.activeExport = nil

            switch result {
            case .success(let outputURL):
                state.conversionState = .completed(outputURL: outputURL, sourceURL: sourceURL)
                NotchSharePicker.performHaptic()
                if !state.shelfItems.contains(outputURL) {
                    state.shelfItems.insert(outputURL, at: 0)
                }
            case .failure(let err):
                state.conversionState = .failed(message: err.message)
                try? await Task.sleep(for: .seconds(2.5))
                if case .failed = state.conversionState {
                    state.conversionState = .idle
                }
            }
        }
    }

    private func exportAudio(sourceURL: URL, format: AudioOutputFormat, state: NotchState) async -> Result<URL, ToolError> {
        let dest = Self.uniqueDestination(for: sourceURL, ext: format.ext)
        if format == .m4a {
            let asset = AVURLAsset(url: sourceURL)
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                return await MediaEngine.extractAudio(url: sourceURL, destination: dest)
            }
            activeExport = session
            let fileName = sourceURL.lastPathComponent
            progressTimer?.invalidate()
            progressTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self, weak state] _ in
                guard let self, let state else { return }
                Task { @MainActor in
                    let p = Double(self.activeExport?.progress ?? 0)
                    if case .running = state.conversionState {
                        state.conversionState = .running(fileName: fileName, sourceURL: sourceURL, progress: max(0.05, min(0.99, p)))
                    }
                }
            }
            do {
                try await session.export(to: dest, as: .m4a)
                return .success(dest)
            } catch {
                if Task.isCancelled { return .failure("Cancelled") }
                return .failure(ToolError(error.localizedDescription))
            }
        }

        // PCM formats (WAV / AIFF / CAF) via AVAssetReader + AVAssetWriter with live progress.
        let fileName = sourceURL.lastPathComponent
        let asset = AVURLAsset(url: sourceURL)
        let duration = max(0.1, await MediaEngine.mediaDuration(url: sourceURL))
        guard let audioTrack = try? await asset.loadTracks(withMediaType: .audio).first else {
            return .failure("No audio track found.")
        }

        do {
            let reader = try AVAssetReader(asset: asset)
            let readSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let readerOut = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: readSettings)
            reader.add(readerOut)

            try? FileManager.default.removeItem(at: dest)
            let writer = try AVAssetWriter(outputURL: dest, fileType: format.fileType)
            let writeSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 2,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: format == .aiff,
                AVLinearPCMIsNonInterleaved: false
            ]
            let writerIn = AVAssetWriterInput(mediaType: .audio, outputSettings: writeSettings)
            writer.add(writerIn)

            guard reader.startReading(), writer.startWriting() else {
                return .failure(ToolError(reader.error?.localizedDescription ?? writer.error?.localizedDescription ?? "Failed to start audio export."))
            }
            writer.startSession(atSourceTime: .zero)

            let cancelCheck = Task.detached(priority: .userInitiated) { () -> Result<URL, ToolError> in
                var lastReported = 0.0
                while let buffer = readerOut.copyNextSampleBuffer() {
                    if Task.isCancelled {
                        reader.cancelReading()
                        writer.cancelWriting()
                        try? FileManager.default.removeItem(at: dest)
                        return .failure("Cancelled")
                    }
                    while !writerIn.isReadyForMoreMediaData {
                        try? await Task.sleep(for: .milliseconds(4))
                    }
                    writerIn.append(buffer)
                    let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(buffer))
                    if pts.isFinite {
                        let frac = min(0.99, max(0.04, pts / duration))
                        if frac - lastReported >= 0.04 {
                            lastReported = frac
                            await MainActor.run {
                                if case .running = state.conversionState {
                                    state.conversionState = .running(fileName: fileName, sourceURL: sourceURL, progress: frac)
                                }
                            }
                        }
                    }
                }
                writerIn.markAsFinished()
                await writer.finishWriting()
                guard writer.status == .completed else {
                    return .failure(ToolError(writer.error?.localizedDescription ?? "Audio export failed."))
                }
                return .success(dest)
            }
            return await cancelCheck.value
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    private func convertImageOrPDFToPNG(sourceURL: URL, format: ImageOutputFormat) async -> Result<URL, ToolError> {
        let dest = Self.uniqueDestination(for: sourceURL, ext: format.ext)
        return await Task.detached(priority: .userInitiated) {
            if sourceURL.pathExtension.lowercased() == "pdf", format == .png {
                let pages = PDFEngine.renderPagesToImages(url: sourceURL, dpi: 144, format: .png, rangeExpression: "1")
                guard let first = pages.first else { return .failure("Could not render PDF page.") }
                do {
                    try first.data.write(to: dest)
                    return .success(dest)
                } catch {
                    return .failure(ToolError(error.localizedDescription))
                }
            }
            guard let cg = ImageEngine.loadCGImage(from: sourceURL),
                  let encoded = ImageEngine.encode(cg, format: format, quality: 0.88) else {
                return .failure("Failed to convert image.")
            }
            do {
                try encoded.write(to: dest)
                return .success(dest)
            } catch {
                return .failure(ToolError(error.localizedDescription))
            }
        }.value
    }

    private func removeBackground(sourceURL: URL) async -> Result<URL, ToolError> {
        let dest = Self.uniqueDestination(for: sourceURL, suffix: "_nobg", ext: "png")
        return await Task.detached(priority: .userInitiated) {
            guard let cg = ImageEngine.loadCGImage(from: sourceURL) else {
                return .failure("Could not load image.")
            }
            switch ImageEngine.removeBackground(cg) {
            case .success(let cutout):
                guard let data = ImageEngine.encode(cutout, format: .png) else {
                    return .failure("Failed to encode cutout image.")
                }
                do {
                    try data.write(to: dest)
                    return .success(dest)
                } catch {
                    return .failure(ToolError(error.localizedDescription))
                }
            case .failure(let err):
                return .failure(err)
            }
        }.value
    }

    private func extractPDFText(sourceURL: URL) async -> Result<URL, ToolError> {
        let dest = Self.uniqueDestination(for: sourceURL, suffix: "_text", ext: "txt")
        return await Task.detached(priority: .userInitiated) {
            guard let doc = PDFDocument(url: sourceURL) else {
                return .failure("Could not open PDF.")
            }
            let text = doc.string ?? ""
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure("No selectable text found.")
            }
            do {
                try text.write(to: dest, atomically: true, encoding: .utf8)
                return .success(dest)
            } catch {
                return .failure(ToolError(error.localizedDescription))
            }
        }.value
    }

    static func uniqueDestination(for sourceURL: URL, suffix: String = "", ext: String) -> URL {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        var candidate = downloads.appendingPathComponent("\(stem)\(suffix).\(ext)")
        var index = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = downloads.appendingPathComponent("\(stem)\(suffix)-\(index).\(ext)")
            index += 1
        }
        return candidate
    }
}
