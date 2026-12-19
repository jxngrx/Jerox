import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum AudioOutputFormat: String, CaseIterable, Identifiable {
    case m4a = "M4A"
    case wav = "WAV"
    case aiff = "AIFF"
    case caf = "CAF"
    var id: String { rawValue }
    var ext: String { rawValue.lowercased() }
    var fileType: AVFileType {
        switch self {
        case .m4a: .m4a
        case .wav: .wav
        case .aiff: .aiff
        case .caf: .caf
        }
    }
}

enum MediaEngine {
    static func mediaDuration(url: URL) async -> Double {
        let asset = AVURLAsset(url: url)
        guard let dur = try? await asset.load(.duration) else { return 0 }
        let sec = CMTimeGetSeconds(dur)
        return sec.isFinite ? max(0, sec) : 0
    }

    /// Reads audio from any AVFoundation-compatible audio/video file as 16 kHz mono Float32 for WhisperEngine.
    static func decodeSamples16k(from url: URL) -> Result<[Float], ToolError> {
        let asset = AVURLAsset(url: url)
        let sem = DispatchSemaphore(value: 0)
        var tracks: [AVAssetTrack] = []
        asset.loadTracks(withMediaType: .audio) { t, _ in
            tracks = t ?? []
            sem.signal()
        }
        sem.wait()
        guard let track = tracks.first else { return .failure("No audio track found in file.") }
        do {
            let reader = try AVAssetReader(asset: asset)
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false,
            ]
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
            reader.add(output)
            guard reader.startReading() else { return .failure(ToolError(reader.error?.localizedDescription ?? "Could not start reader.")) }
            var samples: [Float] = []
            while let buffer = output.copyNextSampleBuffer() {
                if let block = CMSampleBufferGetDataBuffer(buffer) {
                    let length = CMBlockBufferGetDataLength(block)
                    let count = length / MemoryLayout<Float>.size
                    var chunk = [Float](repeating: 0, count: count)
                    CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: &chunk)
                    samples.append(contentsOf: chunk)
                }
            }
            return .success(samples)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    static func videoToGIF(url: URL, start: Double, end: Double, fps: Double, maxWidth: CGFloat, destination: URL) async -> Result<URL, ToolError> {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: maxWidth, height: maxWidth)
        gen.requestedTimeToleranceBefore = CMTime(seconds: 0.05, preferredTimescale: 600)
        gen.requestedTimeToleranceAfter = CMTime(seconds: 0.05, preferredTimescale: 600)
        let dur = max(0.2, end - start)
        let frameCount = max(2, min(240, Int(dur * fps)))
        let delay = 1.0 / max(1, fps)
        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, UTType.gif.identifier as CFString, frameCount, nil) else {
            return .failure("Could not create GIF destination.")
        }
        let fileProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)
        let frameProps: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
        var written = 0
        for i in 0..<frameCount {
            let t = CMTime(seconds: start + Double(i) * delay, preferredTimescale: 600)
            if let cg = try? await gen.image(at: t).image {
                CGImageDestinationAddImage(dest, cg, frameProps as CFDictionary)
                written += 1
            }
        }
        guard written > 0, CGImageDestinationFinalize(dest) else {
            return .failure("Failed to write GIF frames.")
        }
        return .success(destination)
    }

    static func grabFrame(url: URL, at seconds: Double) async -> CGImage? {
        let asset = AVURLAsset(url: url)
        let gen = AVAssetImageGenerator(asset: asset)
        gen.appliesPreferredTrackTransform = true
        return try? await gen.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }

    static func extractAudio(url: URL, destination: URL) async -> Result<URL, ToolError> {
        let asset = AVURLAsset(url: url)
        try? FileManager.default.removeItem(at: destination)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            return .failure("Could not create audio export session.")
        }
        do {
            try await session.export(to: destination, as: .m4a)
            return .success(destination)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    static func trimMedia(url: URL, start: Double, end: Double, isAudioOnly: Bool, destination: URL) async -> Result<URL, ToolError> {
        let asset = AVURLAsset(url: url)
        try? FileManager.default.removeItem(at: destination)
        let preset = isAudioOnly ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            return .failure("Could not create export session.")
        }
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: max(0, start), preferredTimescale: 600),
            end: CMTime(seconds: max(start + 0.1, end), preferredTimescale: 600)
        )
        do {
            try await session.export(to: destination, as: isAudioOnly ? .m4a : .mp4)
            return .success(destination)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    static func compressVideo(url: URL, preset: String, destination: URL) async -> Result<URL, ToolError> {
        let asset = AVURLAsset(url: url)
        try? FileManager.default.removeItem(at: destination)
        guard let session = AVAssetExportSession(asset: asset, presetName: preset) else {
            return .failure("Preset not supported for this video.")
        }
        session.shouldOptimizeForNetworkUse = true
        do {
            try await session.export(to: destination, as: .mp4)
            return .success(destination)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }

    static func muteVideo(url: URL, destination: URL) async -> Result<URL, ToolError> {
        let asset = AVURLAsset(url: url)
        let comp = AVMutableComposition()
        guard let vTrack = try? await asset.loadTracks(withMediaType: .video).first,
              let dur = try? await asset.load(.duration),
              let dstTrack = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            return .failure("No video track found.")
        }
        do {
            try dstTrack.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: vTrack, at: .zero)
            dstTrack.preferredTransform = try await vTrack.load(.preferredTransform)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
        try? FileManager.default.removeItem(at: destination)
        guard let session = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetHighestQuality) else {
            return .failure("Could not create export session.")
        }
        do {
            try await session.export(to: destination, as: .mp4)
            return .success(destination)
        } catch {
            return .failure(ToolError(error.localizedDescription))
        }
    }
}

@MainActor
final class TTSController: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    let synth = AVSpeechSynthesizer()
    @Published var isSpeaking = false

    override init() {
        super.init()
        synth.delegate = self
    }

    func speak(_ text: String, voiceID: String?, rate: Float) {
        stop()
        let utt = AVSpeechUtterance(string: text)
        utt.rate = rate
        if let voiceID, let v = AVSpeechSynthesisVoice(identifier: voiceID) { utt.voice = v }
        isSpeaking = true
        synth.speak(utt)
    }

    func stop() {
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        isSpeaking = false
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}
