import AppKit
import AVFoundation
import Speech
import SwiftUI
import Vision

/// Borderless NSPanel that can accept keyboard focus and clicks for Circle-to-Ask input.
private final class CircleAskKeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// HeyPebble-style "Circle-to-Ask":
/// - Hold Control + Option (⌃⌥) anywhere to draw a glowing freehand circle on screen.
/// - Release ⌃⌥ to finalize the circled crop (privacy spotlight), capture ONLY that crop,
///   run Vision OCR, and immediately open a clean tabless Notch notification card.
/// - Auto-listens with on-device Speech Recognition (2-second silence timer auto-sends).
/// - Also lets you type or edit the question directly in the pill and click Ask.
/// - Expands vertically for longer answers and reads the answer aloud via AVSpeechSynthesizer.
@MainActor
final class NotchCircleAskController {
    static let shared = NotchCircleAskController()

    private var overlayPanel: CircleAskKeyPanel?
    private var answerPanel: CircleAskKeyPanel?
    private var escMonitor: Any?
    private var flagsGlobalMonitor: Any?
    private var flagsLocalMonitor: Any?
    private var shortcutActive = false
    private var latestLassoRect: CGRect?
    private var activeScreen: NSScreen?

    private init() {}

    func installHoldShortcut() {
        guard flagsGlobalMonitor == nil else { return }
        flagsGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in self?.handleFlags(event.modifierFlags) }
        }
        flagsLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in self?.handleFlags(event.modifierFlags) }
            return event
        }
    }

    private func handleFlags(_ rawFlags: NSEvent.ModifierFlags) {
        let flags = rawFlags.intersection(.deviceIndependentFlagsMask)
        let bothHeld = flags.contains(.control) && flags.contains(.option) && !flags.contains(.command)
        if bothHeld && !shortcutActive {
            shortcutActive = true
            start()
        } else if !bothHeld && shortcutActive {
            shortcutActive = false
            // Releasing the hold keys triggers analysis of the circled area (or cancels if nothing was drawn).
            if let rect = latestLassoRect, let screen = activeScreen {
                finishLasso(viewRect: rect, on: screen)
            } else {
                cancel()
            }
        }
    }

    func start() {
        if overlayPanel != nil { return }
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main ?? NSScreen.screens.first else {
            return
        }
        latestLassoRect = nil
        activeScreen = screen
        answerPanel?.orderOut(nil)
        answerPanel = nil
        AppDelegate.shared?.notch.collapse()

        let panel = CircleAskKeyPanel(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: CircleLassoOverlayView(
            screenSize: screen.frame.size,
            onRectChanged: { [weak self] rect in
                self?.latestLassoRect = rect
            },
            onComplete: { [weak self] viewRect in
                // If user wasn't holding keys (opened via Notch button), finalize on mouse up.
                guard let self, !self.shortcutActive else { return }
                self.finishLasso(viewRect: viewRect, on: screen)
            },
            onCancel: { [weak self] in
                self?.shortcutActive = false
                self?.cancel()
            }
        ))
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        overlayPanel = panel

        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 {
                self?.shortcutActive = false
                self?.cancel()
                return nil
            }
            return ev
        }
    }

    func cancel() {
        if let m = escMonitor { NSEvent.removeMonitor(m); escMonitor = nil }
        overlayPanel?.orderOut(nil)
        overlayPanel = nil
        latestLassoRect = nil
    }

    private func finishLasso(viewRect: CGRect, on screen: NSScreen) {
        guard viewRect.width >= 16, viewRect.height >= 16 else {
            cancel()
            return
        }
        let cropRect = NSRect(
            x: viewRect.minX,
            y: screen.frame.height - viewRect.maxY,
            width: viewRect.width,
            height: viewRect.height
        )
        if let m = escMonitor { NSEvent.removeMonitor(m); escMonitor = nil }
        overlayPanel?.orderOut(nil)
        overlayPanel = nil
        latestLassoRect = nil

        Task { @MainActor in
            let image = await AppDelegate.shared?.screenImage(screen, crop: cropRect)
            let ocrText = image.map { Self.recognizeText(in: $0) } ?? ""
            self.showAnswerPill(thumbnail: image, ocrText: ocrText, on: screen)
        }
    }

    private nonisolated static func recognizeText(in cgImage: CGImage) -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        return (req.results ?? [])
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }

    private func showAnswerPill(thumbnail: CGImage?, ocrText: String, on screen: NSScreen) {
        answerPanel?.orderOut(nil)
        let w: CGFloat = 490
        let h: CGFloat = 240
        let p = CircleAskKeyPanel(
            contentRect: NSRect(
                x: screen.frame.midX - w / 2,
                y: screen.frame.maxY - h - 18,
                width: w,
                height: h
            ),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 3)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let root = CircleAskPillView(
            thumbnail: thumbnail.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) },
            ocrText: ocrText,
            onDismiss: { [weak self] in
                self?.answerPanel?.orderOut(nil)
                self?.answerPanel = nil
            }
        )
        p.contentView = NSHostingView(rootView: root)
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        answerPanel = p
    }
}

// MARK: - Glowing Freehand Lasso Overlay

private struct CircleLassoOverlayView: View {
    let screenSize: CGSize
    let onRectChanged: (CGRect) -> Void
    let onComplete: (CGRect) -> Void
    let onCancel: () -> Void

    @State private var points: [CGPoint] = []
    @State private var spotlight: CGRect?

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let full = Path(CGRect(origin: .zero, size: size))
                ctx.fill(full, with: .color(.black.opacity(spotlight == nil ? 0.14 : 0.44)))
                if let rect = spotlight {
                    ctx.blendMode = .destinationOut
                    ctx.fill(Path(roundedRect: rect.insetBy(dx: -8, dy: -8), cornerRadius: 16), with: .color(.white))
                }
            }
            .compositingGroup()

            if points.count >= 2 && spotlight == nil {
                let strokePath = Path { $0.addLines(points) }
                // Layered outer glow for vivid HeyPebble-style luminous circle
                strokePath
                    .stroke(Color(red: 0.35, green: 0.68, blue: 1.0).opacity(0.45), style: StrokeStyle(lineWidth: 14, lineCap: .round, lineJoin: .round))
                    .blur(radius: 6)
                strokePath
                    .stroke(Color(red: 0.55, green: 0.80, blue: 1.0).opacity(0.75), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                    .blur(radius: 2)
                strokePath
                    .stroke(
                        LinearGradient(colors: [.white, Color(red: 0.72, green: 0.86, blue: 1.0), .white], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )
            }

            if let rect = spotlight {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color(red: 1.0, green: 0.82, blue: 0.45), lineWidth: 2.2)
                    .frame(width: rect.width + 16, height: rect.height + 16)
                    .position(x: rect.midX, y: rect.midY)
                    .shadow(color: Color(red: 1.0, green: 0.80, blue: 0.40).opacity(0.6), radius: 12)
            }

            VStack {
                Text("Circle anything · Release ⌃⌥ to ask · Esc to cancel")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Color.black.opacity(0.78), in: Capsule())
                    .padding(.top, 46)
                Spacer()
            }
            .allowsHitTesting(false)
        }
        .frame(width: screenSize.width, height: screenSize.height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .onChanged { value in
                    if points.isEmpty { points.append(value.startLocation) }
                    points.append(value.location)
                    if points.count >= 3 {
                        onRectChanged(boundingRect(for: points))
                    }
                }
                .onEnded { _ in
                    guard points.count >= 3 else { onCancel(); return }
                    let rect = boundingRect(for: points)
                    onRectChanged(rect)
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                        spotlight = rect
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                        onComplete(rect)
                    }
                }
        )
    }

    private func boundingRect(for pts: [CGPoint]) -> CGRect {
        let xs = pts.map(\.x), ys = pts.map(\.y)
        return CGRect(
            x: xs.min() ?? 0,
            y: ys.min() ?? 0,
            width: (xs.max() ?? 0) - (xs.min() ?? 0),
            height: (ys.max() ?? 0) - (ys.min() ?? 0)
        )
    }
}

// MARK: - Voice + Text Tabless Notch Notification Answer Pill

@MainActor
private final class CircleAskVoice: NSObject, ObservableObject {
    @Published var isListening = false
    @Published var transcript = ""

    private var audioEngine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var silenceTimer: Timer?
    var onSilenceAutoSend: ((String) -> Void)?

    func startListening() {
        stop()
        let recognizer = SFSpeechRecognizer(locale: Locale.current)
        guard let recognizer, recognizer.isAvailable else { return }

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            guard status == .authorized else { return }
            Task { @MainActor in
                self?.beginAudio(recognizer: recognizer)
            }
        }
    }

    private func beginAudio(recognizer: SFSpeechRecognizer) {
        let engine = AVAudioEngine()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            req.append(buffer)
        }
        engine.prepare()
        guard (try? engine.start()) != nil else { return }

        audioEngine = engine
        request = req
        isListening = true

        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    let text = result.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty {
                        self.transcript = text
                        self.resetSilenceTimer()
                    }
                }
                if error != nil {
                    self.stop()
                }
            }
        }
    }

    private func resetSilenceTimer() {
        silenceTimer?.invalidate()
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isListening else { return }
                let final = self.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                self.stop()
                if !final.isEmpty {
                    self.onSilenceAutoSend?(final)
                }
            }
        }
    }

    func stop() {
        silenceTimer?.invalidate()
        silenceTimer = nil
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        audioEngine = nil
        request = nil
        task = nil
        isListening = false
    }
}

private struct CircleAskPillView: View {
    let thumbnail: NSImage?
    let ocrText: String
    let onDismiss: () -> Void

    @StateObject private var voice = CircleAskVoice()
    @State private var synthesizer = AVSpeechSynthesizer()
    @State private var question = ""
    @State private var answer = ""
    @State private var status = ""
    @State private var busy = false
    @State private var isSpeaking = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if let thumbnail {
                    Image(nsImage: thumbnail)
                        .resizable().scaledToFill()
                        .frame(width: 44, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8))
                } else {
                    Image(systemName: "circle.dashed")
                        .font(.system(size: 16))
                        .foregroundStyle(.cyan)
                        .frame(width: 34, height: 34)
                        .background(Color.cyan.opacity(0.15), in: Circle())
                }

                TextField("Speak or type your question…", text: $question)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white)
                    .focused($fieldFocused)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.white.opacity(0.10), in: Capsule())
                    .onChange(of: question) { _, _ in
                        // If the user starts typing, cancel auto-mic listening so it never overwrites typed text.
                        if fieldFocused && voice.isListening { voice.stop() }
                    }
                    .onSubmit { ask() }

                Button {
                    if voice.isListening { voice.stop() } else { voice.startListening() }
                } label: {
                    Image(systemName: voice.isListening ? "waveform" : "mic.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(voice.isListening ? .black : .white.opacity(0.85))
                        .frame(width: 28, height: 28)
                        .background(voice.isListening ? Color(red: 1.0, green: 0.28, blue: 0.52) : Color.white.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
                .help(voice.isListening ? "Listening (2s pause sends)" : "Speak question")

                Button(busy ? "…" : "Ask") { ask() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.cyan, in: Capsule())
                    .disabled(busy)

                Button {
                    synthesizer.stopSpeaking(at: .immediate)
                    voice.stop()
                    onDismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }

            if !answer.isEmpty || !status.isEmpty || voice.isListening {
                VStack(alignment: .leading, spacing: 6) {
                    if !answer.isEmpty {
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(answer)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxHeight: 110)

                        HStack(spacing: 10) {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(answer, forType: .string)
                            } label: {
                                Label("Copy", systemImage: "doc.on.doc").font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.cyan)

                            Button {
                                if isSpeaking {
                                    synthesizer.stopSpeaking(at: .immediate)
                                    isSpeaking = false
                                } else {
                                    speak(answer)
                                }
                            } label: {
                                Label(isSpeaking ? "Stop Voice" : "Speak", systemImage: isSpeaking ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 10, weight: .semibold))
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.white.opacity(0.75))
                            Spacer()
                        }
                    } else {
                        Text(voice.isListening ? "Listening… pause 2s to send automatically" : status)
                            .font(.system(size: 11))
                            .foregroundStyle(voice.isListening ? Color(red: 1.0, green: 0.42, blue: 0.62) : .white.opacity(0.60))
                    }
                }
                .padding(.horizontal, 4)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(voice.isListening ? Color(red: 1.0, green: 0.28, blue: 0.52).opacity(0.75) : Color.cyan.opacity(0.32), lineWidth: 1.2)
                )
        )
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear {
            voice.onSilenceAutoSend = { text in
                question = text
                ask()
            }
            voice.startListening()
        }
        .onChange(of: voice.transcript) { _, newVal in
            if voice.isListening && !newVal.isEmpty {
                question = newVal
            }
        }
        .onDisappear {
            voice.stop()
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func ask() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !busy else { return }
        voice.stop()
        busy = true
        status = "Thinking…"
        answer = ""
        Task { @MainActor in
            do {
                let context = ocrText.isEmpty ? "(no text detected in circled region)" : ocrText
                let reply = try await requestAI(
                    instruction: "Answer clearly and concisely based only on the circled screen text. Start directly with the answer.",
                    text: "Question: \(q)\n\nCircled text:\n\(context)"
                )
                let clean = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                answer = clean
                status = ""
                speak(clean)
            } catch {
                status = error.localizedDescription
            }
            busy = false
        }
    }

    private func speak(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        isSpeaking = true
        synthesizer.speak(u)
    }
}
