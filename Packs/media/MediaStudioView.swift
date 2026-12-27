import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct MediaStudioView: View {
    @Binding var selectedTool: ToolID
    @Binding var incomingURLs: [URL]

    @State private var mediaURL: URL?
    @State private var duration: Double = 10
    @State private var startSec: Double = 0
    @State private var endSec: Double = 5
    @State private var fps: Double = 12
    @State private var gifWidth: Double = 480
    @State private var frameTime: Double = 1
    @State private var framePreview: CGImage?
    @State private var videoPreset: String = AVAssetExportPreset1280x720
    @State private var transcript = ""
    @State private var transcriptSegments: [WhisperSegment] = []
    @State private var ttsText = "Welcome to Jerox Studio — your offline Mac toolbox."
    @State private var ttsRate: Float = AVSpeechUtteranceDefaultSpeechRate
    @State private var selectedVoiceID = ""
    @StateObject private var tts = TTSController()
    @State private var busy = false
    @State private var statusMessage = ""

    private let voices = AVSpeechSynthesisVoice.speechVoices().sorted { $0.name < $1.name }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ToolHeader(
                    title: "Media",
                    subtitle: "Transcribe, trim, convert and compress. Nothing leaves this Mac.",
                    symbol: ToolCategory.media.symbol,
                    color: ToolCategory.media.color
                )

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ToolCatalog.tools(in: .media)) { tool in
                            Button {
                                selectedTool = tool.id
                                statusMessage = ""
                            } label: {
                                Label(tool.title, systemImage: tool.symbol)
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.horizontal, 11).padding(.vertical, 6)
                                    .foregroundStyle(selectedTool == tool.id ? .white : .primary)
                                    .background(selectedTool == tool.id ? ToolCategory.media.color : Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if selectedTool == .textToSpeech {
                    ttsCard
                } else {
                    StudioDropZone(
                        title: mediaURL?.lastPathComponent ?? "Drop a video or audio file here",
                        subtitle: mediaURL == nil ? "MP4, MOV, M4V, M4A, WAV, MP3, AIFF, CAF." : String(format: "Duration: %.1fs — drop another file to replace.", duration),
                        symbol: "film.stack.fill",
                        accent: ToolCategory.media.color,
                        allowedTypes: [.audiovisualContent, .movie, .audio]
                    ) { urls in
                        if let first = urls.first { loadMedia(first) }
                    }
                    toolBody
                }

                if busy {
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Working…").font(.caption).foregroundStyle(.secondary) }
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
        .onAppear { consumeIncoming() }
        .onChange(of: incomingURLs) { _, _ in consumeIncoming() }
    }

    @ViewBuilder
    private var toolBody: some View {
        switch selectedTool {
        case .mediaTranscribe:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    if let active = AppDelegate.shared?.host.speechModel() {
                        Label("Using \(active) (offline)", systemImage: "cpu").font(.caption).foregroundStyle(.green)
                    } else {
                        Label("Download a Whisper model in Settings → Models to transcribe files offline.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Spacer()
                    Button("Transcribe File") { transcribeFile() }
                        .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                        .disabled(mediaURL == nil || AppDelegate.shared?.host.speechModel() == nil || busy)
                    if !transcriptSegments.isEmpty {
                        Button("Export .SRT") {
                            let srt = formatSRT(transcriptSegments)
                            _ = saveDataPanel(data: Data(srt.utf8), defaultName: "\(mediaURL?.deletingPathExtension().lastPathComponent ?? "subtitles").srt", contentTypes: [.plainText])
                        }.buttonStyle(.bordered).controlSize(.small)
                        Button("Export .VTT") {
                            let vtt = formatVTT(transcriptSegments)
                            _ = saveDataPanel(data: Data(vtt.utf8), defaultName: "\(mediaURL?.deletingPathExtension().lastPathComponent ?? "subtitles").vtt", contentTypes: [.plainText])
                        }.buttonStyle(.bordered).controlSize(.small)
                    }
                    CopyActionButton(text: transcript)
                }
                MonoEditor(text: $transcript, placeholder: "Transcript will appear here…", editable: false, minHeight: 200)
            }.glassCard()

        case .videoToGIF:
            VStack(alignment: .leading, spacing: 12) {
                rangeSliders
                HStack(spacing: 16) {
                    VStack(alignment: .leading) {
                        Text("Frames per second: \(Int(fps))").font(.caption)
                        Slider(value: $fps, in: 5...24)
                    }
                    VStack(alignment: .leading) {
                        Text("Width: \(Int(gifWidth))px").font(.caption)
                        Slider(value: $gifWidth, in: 240...960)
                    }
                }
                Button("Export GIF…") {
                    guard let url = mediaURL else { return }
                    let p = NSSavePanel(); p.allowedContentTypes = [.gif]; p.nameFieldStringValue = "\(url.deletingPathExtension().lastPathComponent).gif"
                    guard p.runModal() == .OK, let dest = p.url else { return }
                    busy = true
                    Task {
                        let res = await MediaEngine.videoToGIF(url: url, start: startSec, end: endSec, fps: fps, maxWidth: gifWidth, destination: dest)
                        await MainActor.run {
                            busy = false
                            switch res {
                            case .success(let u): statusMessage = "Saved \(u.lastPathComponent)."
                            case .failure(let e): statusMessage = e.message
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                .disabled(mediaURL == nil || busy)
            }.glassCard()

        case .videoToAudio, .audioConvert:
            VStack(alignment: .leading, spacing: 12) {
                Text("Saves the sound as an M4A file.").font(.caption).foregroundStyle(.secondary)
                Button("Export M4A Audio…") {
                    guard let url = mediaURL else { return }
                    let p = NSSavePanel(); p.allowedContentTypes = [.mpeg4Audio]; p.nameFieldStringValue = "\(url.deletingPathExtension().lastPathComponent).m4a"
                    guard p.runModal() == .OK, let dest = p.url else { return }
                    busy = true
                    Task {
                        let res = await MediaEngine.extractAudio(url: url, destination: dest)
                        await MainActor.run {
                            busy = false
                            switch res {
                            case .success(let u): statusMessage = "Saved \(u.lastPathComponent)."
                            case .failure(let e): statusMessage = e.message
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                .disabled(mediaURL == nil || busy)
            }.glassCard()

        case .mediaTrim:
            VStack(alignment: .leading, spacing: 12) {
                rangeSliders
                HStack {
                    Button("Export Trimmed MP4…") { exportTrim(audioOnly: false) }
                        .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                    Button("Export Trimmed M4A…") { exportTrim(audioOnly: true) }
                        .buttonStyle(.bordered)
                }.disabled(mediaURL == nil || busy)
            }.glassCard()

        case .mediaCompress:
            VStack(alignment: .leading, spacing: 12) {
                Picker("Target Quality", selection: $videoPreset) {
                    Text("1080p (High)").tag(AVAssetExportPreset1920x1080)
                    Text("720p (Balanced)").tag(AVAssetExportPreset1280x720)
                    Text("540p (Compact)").tag(AVAssetExportPreset960x540)
                    Text("Medium (Smallest)").tag(AVAssetExportPresetMediumQuality)
                }
                Button("Compress & Save MP4…") {
                    guard let url = mediaURL else { return }
                    let p = NSSavePanel(); p.allowedContentTypes = [.mpeg4Movie]; p.nameFieldStringValue = "\(url.deletingPathExtension().lastPathComponent)-compressed.mp4"
                    guard p.runModal() == .OK, let dest = p.url else { return }
                    busy = true
                    Task {
                        let res = await MediaEngine.compressVideo(url: url, preset: videoPreset, destination: dest)
                        await MainActor.run {
                            busy = false
                            switch res {
                            case .success(let u): statusMessage = "Saved \(u.lastPathComponent)."
                            case .failure(let e): statusMessage = e.message
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                .disabled(mediaURL == nil || busy)
            }.glassCard()

        case .videoFrame:
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(String(format: "Timestamp: %.2fs", frameTime)).font(.caption.monospacedDigit())
                    Slider(value: $frameTime, in: 0...max(0.1, duration))
                    Button("Grab Frame") {
                        guard let url = mediaURL else { return }
                        busy = true
                        Task {
                            let frame = await MediaEngine.grabFrame(url: url, at: frameTime)
                            await MainActor.run {
                                busy = false
                                framePreview = frame
                                statusMessage = frame == nil ? "Could not capture frame." : "Captured frame."
                            }
                        }
                    }.buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color)).disabled(mediaURL == nil || busy)
                }
                if let cg = framePreview {
                    Image(nsImage: NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height)))
                        .resizable().scaledToFit().frame(maxHeight: 240)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    Button("Save Frame PNG…") {
                        if let data = ImageEngine.encode(cg, format: .png) {
                            _ = saveDataPanel(data: data, defaultName: "frame.png", contentTypes: [.png])
                        }
                    }.buttonStyle(.bordered)
                }
            }.glassCard()

        case .mediaMute:
            VStack(alignment: .leading, spacing: 12) {
                Text("Saves a copy of the video without sound.").font(.caption).foregroundStyle(.secondary)
                Button("Export Muted MP4…") {
                    guard let url = mediaURL else { return }
                    let p = NSSavePanel(); p.allowedContentTypes = [.mpeg4Movie]; p.nameFieldStringValue = "\(url.deletingPathExtension().lastPathComponent)-muted.mp4"
                    guard p.runModal() == .OK, let dest = p.url else { return }
                    busy = true
                    Task {
                        let res = await MediaEngine.muteVideo(url: url, destination: dest)
                        await MainActor.run {
                            busy = false
                            switch res {
                            case .success(let u): statusMessage = "Saved muted \(u.lastPathComponent)."
                            case .failure(let e): statusMessage = e.message
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
                .disabled(mediaURL == nil || busy)
            }.glassCard()

        default:
            EmptyView()
        }
    }

    private var rangeSliders: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading) {
                Text(String(format: "Start: %.1fs", startSec)).font(.caption.monospacedDigit())
                Slider(value: $startSec, in: 0...max(0.1, duration))
            }
            VStack(alignment: .leading) {
                Text(String(format: "End: %.1fs", endSec)).font(.caption.monospacedDigit())
                Slider(value: $endSec, in: 0...max(0.1, duration))
            }
        }
    }

    private var ttsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            MonoEditor(text: $ttsText, placeholder: "Type or paste text to read aloud…", minHeight: 150)
            HStack(spacing: 14) {
                Picker("Voice", selection: $selectedVoiceID) {
                    Text("System Default").tag("")
                    ForEach(voices, id: \.identifier) { v in
                        Text("\(v.name) (\(v.language))").tag(v.identifier)
                    }
                }.frame(maxWidth: 280)
                VStack(alignment: .leading) {
                    Text("Speed").font(.caption)
                    Slider(value: $ttsRate, in: AVSpeechUtteranceMinimumSpeechRate...AVSpeechUtteranceMaximumSpeechRate)
                }
                Button(tts.isSpeaking ? "Stop" : "Speak") {
                    if tts.isSpeaking { tts.stop() }
                    else { tts.speak(ttsText, voiceID: selectedVoiceID.isEmpty ? nil : selectedVoiceID, rate: ttsRate) }
                }
                .buttonStyle(PrimaryGlassButtonStyle(color: ToolCategory.media.color))
            }
        }.glassCard()
    }

    private func consumeIncoming() {
        let media = incomingURLs.filter {
            ["mp4", "mov", "m4v", "m4a", "wav", "mp3", "aiff", "caf", "flac"].contains($0.pathExtension.lowercased())
        }
        if let first = media.first {
            loadMedia(first)
            incomingURLs.removeAll()
        }
    }

    private func loadMedia(_ url: URL) {
        mediaURL = url
        framePreview = nil
        statusMessage = ""
        Task {
            let d = await MediaEngine.mediaDuration(url: url)
            await MainActor.run {
                duration = max(0.5, d)
                startSec = 0
                endSec = min(duration, 10)
                frameTime = min(1, duration / 2)
            }
        }
    }

    private func transcribeFile() {
        guard let url = mediaURL, let host = AppDelegate.shared?.host, let model = host.speechModel() else { return }
        busy = true
        statusMessage = "Decoding audio & running \(model)…"
        DispatchQueue.global(qos: .userInitiated).async {
            let decoded = MediaEngine.decodeSamples16k(from: url)
            switch decoded {
            case .failure(let err):
                DispatchQueue.main.async { busy = false; statusMessage = err.message }
            case .success(let samples):
                host.transcribe(samples.withUnsafeBytes { Data($0) }) { reply in
                    let segments = reply?.compactMap { item -> WhisperSegment? in
                        guard let start = item["start"] as? Double, let end = item["end"] as? Double, let text = item["text"] as? String else { return nil }
                        return WhisperSegment(start: start, end: end, text: text)
                    }
                    busy = false
                    transcriptSegments = segments ?? []
                    transcript = whisperText((segments ?? []).map(\.text))
                    statusMessage = segments == nil ? "Transcription failed." : "Transcribed \(transcriptSegments.count) segment(s) (\(samples.count / 16_000)s) — ready for TXT/SRT/VTT."
                }
            }
        }
    }

    private func exportTrim(audioOnly: Bool) {
        guard let url = mediaURL else { return }
        let p = NSSavePanel()
        p.allowedContentTypes = audioOnly ? [.mpeg4Audio] : [.mpeg4Movie]
        p.nameFieldStringValue = "\(url.deletingPathExtension().lastPathComponent)-trimmed.\(audioOnly ? "m4a" : "mp4")"
        guard p.runModal() == .OK, let dest = p.url else { return }
        busy = true
        Task {
            let res = await MediaEngine.trimMedia(url: url, start: startSec, end: endSec, isAudioOnly: audioOnly, destination: dest)
            await MainActor.run {
                busy = false
                switch res {
                case .success(let u): statusMessage = "Saved \(u.lastPathComponent)."
                case .failure(let e): statusMessage = e.message
                }
            }
        }
    }
}

struct PackRoot: View {
    @Bindable var state: PackState
    var body: some View { MediaStudioView(selectedTool: $state.tool, incomingURLs: $state.files) }
}
