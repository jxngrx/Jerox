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
/// - Listens by itself only when microphone and speech access were already granted (2 s of silence sends).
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

    #if JEROX_HARNESS
    private var harnessCards = 0
    private var harnessCrop: CGRect?
    private var harnessSession: CircleAskSession?
    #endif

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
        answerPanel?.contentView = nil   // ends its microphone and voice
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
        // Letting go of the mouse and then the keys reports the same circle twice; the first one closes the overlay.
        guard overlayPanel != nil else { return }
        guard viewRect.width >= 16, viewRect.height >= 16 else {
            cancel()
            return
        }
        let cropRect = globalRect(fromTopLeft: viewRect, on: screen.frame)
        if let m = escMonitor { NSEvent.removeMonitor(m); escMonitor = nil }
        overlayPanel?.orderOut(nil)
        overlayPanel = nil
        latestLassoRect = nil

        // The card opens at once, ready for typing. The picture and its text follow.
        let session = CircleAskSession()
        session.reading = Task { @MainActor in
            #if JEROX_HARNESS
            let image = harnessImage(screen, crop: cropRect)
            #else
            let image = await AppDelegate.shared?.screenImage(screen, crop: cropRect)
            #endif
            guard let image else {
                session.context = .noPicture
                return ""
            }
            session.thumbnail = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
            let text = await Task.detached(priority: .userInitiated) { Self.recognizeText(in: image) }.value
            session.context = text.isEmpty ? .noText : .ready
            return text
        }
        showCard(session, on: screen)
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

    private func showCard(_ session: CircleAskSession, on screen: NSScreen) {
        #if JEROX_HARNESS
        harnessCards += 1
        harnessSession = session
        #endif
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
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let root = CircleAskCard(session: session) { [weak self] in
            session.close()
            guard let self, self.answerPanel === p else { return }
            p.orderOut(nil)
            self.answerPanel = nil
        }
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
                    if spotlight != nil {   // a second circle replaces the first
                        spotlight = nil
                        points = []
                    }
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
                    withAnimation(MotionTokens.switchModule) {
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

// MARK: - The question card

/// One circled area and the conversation about it. Typing always wins over the microphone, and waiting can always be cancelled.
@MainActor
@Observable
final class CircleAskSession {
    enum Context { case reading, ready, noText, noPicture }

    var context = Context.reading
    var thumbnail: NSImage?
    @ObservationIgnored var reading: Task<String, Never>?

    private(set) var question = ""
    private(set) var answer = ""
    private(set) var problem = ""
    private(set) var isWaiting = false
    let voice = CircleAskVoice()

    /// Replaced by a stand-in when testing.
    @ObservationIgnored var send: @MainActor (_ instruction: String, _ text: String) async throws -> String = {
        try await requestAI(instruction: $0, text: $1)
    }
    @ObservationIgnored private var request: Task<Void, Never>?

    var canAsk: Bool { !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWaiting }

    init() {
        voice.onText = { [weak self] in self?.question = $0 }
        voice.onSilence = { [weak self] in self?.ask() }
    }

    func typed(_ text: String) {
        guard text != question else { return }
        voice.stopListening()
        question = text
    }

    func ask() {
        guard canAsk else { return }
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        voice.stopListening()
        voice.stopSpeaking()
        isWaiting = true
        problem = ""
        answer = ""
        request = Task {
            let circled = await reading?.value ?? ""
            let result: Result<String, Error>
            do {
                try Task.checkCancellation()
                result = .success(try await send(
                    "Answer clearly and concisely based only on the circled screen text. Start directly with the answer.",
                    "Question: \(q)\n\nCircled text:\n\(circled.isEmpty ? "(no text detected in circled region)" : circled)"
                ))
            } catch {
                result = .failure(error)
            }
            // After Cancel the card may already be waiting for a newer question.
            guard !Task.isCancelled else { return }
            isWaiting = false
            switch result {
            case .success(let reply):
                answer = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                voice.speak(answer)
            case .failure(let error):
                problem = error.localizedDescription
            }
        }
    }

    /// Stops waiting and keeps the question.
    func cancel() {
        request?.cancel()
        request = nil
        isWaiting = false
    }

    func close() {
        cancel()
        reading?.cancel()
        voice.stopListening()
        voice.stopSpeaking()
    }
}

/// Speech in and out for the card.
@MainActor
@Observable
final class CircleAskVoice: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isListening = false
    private(set) var isSpeaking = false
    private(set) var problem = ""

    @ObservationIgnored var onText: ((String) -> Void)?
    @ObservationIgnored var onSilence: (() -> Void)?
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?
    @ObservationIgnored private var silenceTimer: Timer?
    /// Late callbacks from an earlier session must not end or feed the current one.
    @ObservationIgnored private var session = 0
    @ObservationIgnored private lazy var synthesizer: AVSpeechSynthesizer = {
        let s = AVSpeechSynthesizer()
        s.delegate = self
        return s
    }()

    /// No permission dialog pops up over a card that was only just opened.
    func startListeningIfAllowed() {
        #if !JEROX_HARNESS
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        startListening()
        #endif
    }

    func startListening() {
        stopListening()
        stopSpeaking()
        problem = ""
        #if !JEROX_HARNESS
        let current = session
        SFSpeechRecognizer.requestAuthorization { status in
            AVCaptureDevice.requestAccess(for: .audio) { micAllowed in
                Task { @MainActor [weak self] in
                    guard let self, self.session == current else { return }
                    if status == .authorized && micAllowed {
                        self.beginAudio()
                    } else {
                        self.problem = "Allow Microphone and Speech Recognition in System Settings to speak. Typing works without them."
                    }
                }
            }
        }
        #endif
    }

    private func beginAudio() {
        guard let recognizer = SFSpeechRecognizer(locale: Locale.current), recognizer.isAvailable else {
            problem = "Speech recognition is not available right now. You can still type."
            return
        }
        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let input = engine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        guard (try? engine.start()) != nil else {
            input.removeTap(onBus: 0)
            problem = "The microphone did not start. You can still type."
            return
        }

        self.engine = engine
        self.request = request
        isListening = true
        let current = session
        task = recognizer.recognitionTask(with: request) { result, error in
            let text = result?.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let failed = error != nil
            Task { @MainActor [weak self] in
                guard let self, self.session == current, self.isListening else { return }
                if !text.isEmpty {
                    self.onText?(text)
                    self.restartSilenceTimer()
                }
                if failed { self.stopListening() }
            }
        }
    }

    private func restartSilenceTimer() {
        silenceTimer?.invalidate()
        let current = session
        silenceTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { _ in
            Task { @MainActor [weak self] in
                guard let self, self.session == current, self.isListening else { return }
                self.stopListening()
                self.onSilence?()
            }
        }
    }

    func stopListening() {
        session += 1
        silenceTimer?.invalidate()
        silenceTimer = nil
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        engine = nil
        request = nil
        task = nil
        isListening = false
    }

    func speak(_ text: String) {
        #if !JEROX_HARNESS
        stopSpeaking()
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        isSpeaking = true
        synthesizer.speak(utterance)
        #endif
    }

    func stopSpeaking() {
        guard isSpeaking else { return }
        isSpeaking = false
        synthesizer.stopSpeaking(at: .immediate)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.isSpeaking = false }
    }
}

struct CircleAskCard: View {
    let session: CircleAskSession
    let onDismiss: () -> Void

    @FocusState private var fieldFocused: Bool
    private var voice: CircleAskVoice { session.voice }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                picture

                TextField("Type a question about this", text: Binding(get: { session.question }, set: { session.typed($0) }))
                    .notchField()
                    .focused($fieldFocused)
                    .onSubmit { session.ask() }

                Button {
                    if voice.isListening { voice.stopListening() } else { voice.startListening() }
                } label: {
                    Image(systemName: voice.isListening ? "waveform" : "mic.fill")
                        .font(.system(size: NotchStyle.body, weight: .semibold))
                        .foregroundStyle(.white.opacity(voice.isListening ? 1 : 0.85))
                        .frame(width: 26, height: 26)
                        .background(voice.isListening ? NotchStyle.button : Color.white.opacity(0.08), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(voice.isListening ? "Stop listening" : "Speak your question")
                .accessibilityLabel(voice.isListening ? "Stop listening" : "Speak your question")

                if session.isWaiting {
                    Button("Cancel") { session.cancel() }
                        .buttonStyle(NotchQuietButtonStyle())
                } else {
                    Button("Ask") { session.ask() }
                        .buttonStyle(NotchPrimaryButtonStyle())
                        .disabled(!session.canAsk)
                        .help(session.canAsk ? "Ask" : "Type a question first")
                }

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.system(size: NotchStyle.caption, weight: .semibold))
                        .foregroundStyle(NotchStyle.secondary)
                        .frame(width: 22, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Close")
                .accessibilityLabel("Close")
            }

            if session.answer.isEmpty { statusLine } else { answerView }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.97))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(voice.isListening ? NotchStyle.accent : Color.white.opacity(0.14), lineWidth: 1)
                )
        )
        .frame(maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .onExitCommand { session.isWaiting ? session.cancel() : onDismiss() }
        .defaultFocus($fieldFocused, true)
        .onAppear {
            fieldFocused = true
            voice.startListeningIfAllowed()
        }
        .onDisappear { session.close() }
    }

    @ViewBuilder
    private var picture: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Group {
            if let thumbnail = session.thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFill()
            } else {
                Image(systemName: "circle.dashed")
                    .font(.system(size: 15))
                    .foregroundStyle(NotchStyle.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.08))
            }
        }
        .frame(width: 42, height: 34)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
        .accessibilityLabel("Circled area")
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            if session.isWaiting { ProgressView().controlSize(.mini) }
            Text(status)
                .font(.system(size: NotchStyle.body))
                .foregroundStyle(session.problem.isEmpty ? NotchStyle.secondary : Color.orange)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !session.problem.isEmpty {
                Button("Try again") { session.ask() }
                    .buttonStyle(NotchQuietButtonStyle())
                    .disabled(!session.canAsk)
            }
        }
        .padding(.horizontal, 4)
    }

    private var status: String {
        if session.isWaiting { return "Waiting for an answer…" }
        if !session.problem.isEmpty { return session.problem }
        if voice.isListening { return "Listening. A 2 second pause sends the question." }
        if !voice.problem.isEmpty { return voice.problem }
        switch session.context {
        case .reading: return "Reading the circled area…"
        case .ready: return "Text found. Type a question first, then Ask."
        case .noText: return "No text found in the circle. Jerox can only answer about text."
        case .noPicture: return "The screen could not be captured. Allow Screen Recording for Jerox in System Settings."
        }
    }

    private var answerView: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.vertical, showsIndicators: false) {
                Text(session.answer)
                    .font(.system(size: NotchStyle.title))
                    .foregroundStyle(NotchStyle.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxHeight: 110)

            HStack(spacing: 8) {
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(session.answer, forType: .string)
                }
                Button(voice.isSpeaking ? "Stop reading" : "Read aloud") {
                    if voice.isSpeaking { voice.stopSpeaking() } else { voice.speak(session.answer) }
                }
            }
            .buttonStyle(NotchQuietButtonStyle())
        }
        .padding(.horizontal, 4)
    }
}

#if JEROX_HARNESS
extension NotchCircleAskController {
    /// Stand-in for the screen capture (which needs a permission): keeps the crop that would be used,
    /// and returns a picture with known text so the real text recognition runs.
    fileprivate func harnessImage(_ screen: NSScreen, crop: NSRect) -> CGImage? {
        harnessCrop = CGRect(
            x: crop.minX - screen.frame.minX,
            y: screen.frame.height - (crop.minY - screen.frame.minY) - crop.height,
            width: crop.width, height: crop.height
        )
        let size = NSSize(width: 480, height: 320)
        return NSImage(size: size, flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            "Example total 42".draw(at: NSPoint(x: 40, y: 140), withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
            return true
        }.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    func harnessCheck(out: URL, label: String) async {
        var lines: [String] = []
        func check(_ ok: Bool, _ what: String) { lines.append((ok ? "ok    " : "FAIL  ") + what) }

        // A circle is drawn with real mouse events, then the keys are let go quickly or slowly, on each screen.
        for (name, gap) in [("quick release", 0.03), ("slow release", 0.4)] {
            for screen in NSScreen.screens {
                await circle(on: screen, gap: gap)
                let place = "\(name), screen at \(Int(screen.frame.minX)),\(Int(screen.frame.minY))"
                check(harnessCards == 1, "\(place): one card (\(harnessCards))")
                check(harnessCrop == CGRect(x: 380, y: 320, width: 240, height: 160), "\(place): captures the circled area \(harnessCrop.map { "\($0)" } ?? "none")")
                check(answerPanel?.isKeyWindow == true && answerPanel?.firstResponder is NSTextView, "\(place): the field has the focus")
                type("hi")
                await NotchHarness.pause(0.2)
                check(harnessSession?.question == "hi", "\(place): typing works at once (\"\(harnessSession?.question ?? "")\")")
                endCard()
            }
        }

        // The conversation, on the first screen, with a stand-in for the AI. Buttons are pressed with real clicks.
        await circle(on: NSScreen.screens[0], gap: 0.4)
        guard let session = harnessSession else { check(false, "card opened"); return save(lines, out, label) }
        var sent: [String] = []
        var reply: @MainActor () async throws -> String = { "Example answer: 42." }
        session.send = { _, text in sent.append(text); return try await reply() }
        for _ in 0..<40 where session.context == .reading { await NotchHarness.pause(0.1) }
        check(session.context == .ready, "text in the circle is recognised")
        snapCard(out, "circle-1-ready")
        await click("Ask"); check(sent.isEmpty && !session.isWaiting, "Ask is off while the question is empty")
        type("What is the total?"); await NotchHarness.pause(0.3)
        await click("Ask"); await NotchHarness.pause(0.3)
        check(sent.count == 1 && sent[0].contains("What is the total?") && sent[0].contains("42"), "Ask sends the question with the circled text")
        check(session.answer == "Example answer: 42.", "the answer is shown")
        snapCard(out, "circle-2-answer")

        reply = { try await Task.sleep(for: .seconds(30)); return "late" }
        type("\r"); await NotchHarness.pause(0.3)
        check(session.isWaiting, "Return asks as well")
        snapCard(out, "circle-3-waiting")
        type("?"); await NotchHarness.pause(0.2)
        let edited = session.question   // Return selects the text, as in any Mac field, so the next key replaces it
        check(edited == "?", "the field stays editable while waiting (\"\(edited)\")")
        await click("Cancel"); await NotchHarness.pause(0.2)
        check(!session.isWaiting && session.question == edited && session.problem.isEmpty, "Cancel stops waiting and keeps the question")

        reply = { throw AIError(message: "Example error: the service did not answer.") }
        await click("Ask"); await NotchHarness.pause(0.3)
        check(session.problem.hasPrefix("Example error") && session.canAsk, "an error is shown and Ask stays available")
        snapCard(out, "circle-4-error")
        reply = { "Second answer." }
        await click("Try again"); await NotchHarness.pause(0.3)
        check(session.answer == "Second answer." && session.problem.isEmpty, "Try again works")

        session.voice.onText?("spoken words"); await NotchHarness.pause(0.2)
        check(session.question == "spoken words", "speech fills the field")
        type("!"); await NotchHarness.pause(0.2)
        check(session.question.contains("!") && !session.voice.isListening, "typing takes over from speech (\"\(session.question)\")")
        await click("Close"); await NotchHarness.pause(0.2)
        check(answerPanel == nil, "Close closes the card")
        save(lines, out, label)
    }

    private func save(_ lines: [String], _ out: URL, _ label: String) {
        let text = lines.joined(separator: "\n") + "\n"
        print(text)
        try? text.write(to: out.appendingPathComponent("\(label).txt"), atomically: true, encoding: .utf8)
    }

    private func circle(on screen: NSScreen, gap: Double) async {
        harnessCards = 0; harnessCrop = nil; harnessSession = nil
        handleFlags([.control, .option])
        overlayPanel?.setFrame(screen.frame, display: true)
        activeScreen = screen
        await NotchHarness.pause(0.4)
        let points = (0...24).map { i -> CGPoint in
            let a = Double(i) / 24 * 2 * .pi
            return CGPoint(x: 500 + 120 * cos(a), y: 400 + 80 * sin(a))   // from the top left
        }
        if let overlayPanel {
            mouse(.leftMouseDown, points[0], overlayPanel)
            for p in points { mouse(.leftMouseDragged, p, overlayPanel); await NotchHarness.pause(0.01) }
            mouse(.leftMouseUp, points[24], overlayPanel)
        }
        await NotchHarness.pause(gap)
        handleFlags([])
        await NotchHarness.pause(1.0)
    }

    private func endCard() {
        harnessSession?.close()
        answerPanel?.orderOut(nil); answerPanel = nil; cancel()
    }

    private func mouse(_ type: NSEvent.EventType, _ p: CGPoint, _ panel: NSPanel) {
        guard let e = NSEvent.mouseEvent(
            with: type, location: NSPoint(x: p.x, y: panel.frame.height - p.y), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
            context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        panel.sendEvent(e)
    }

    private func type(_ text: String) {
        guard let answerPanel else { return }
        for c in text {
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                guard let e = NSEvent.keyEvent(
                    with: kind, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: answerPanel.windowNumber, context: nil, characters: String(c),
                    charactersIgnoringModifiers: String(c), isARepeat: false, keyCode: c == "\r" ? 36 : 0) else { continue }
                answerPanel.sendEvent(e)
            }
        }
    }

    /// Real clicks at the buttons' places in the card, from its top left. SwiftUI offers no list of buttons
    /// unless VoiceOver is on. "Try again" has no fixed place, so the status line is clicked from right to left.
    private func click(_ name: String) async {
        guard let answerPanel else { return }
        let w = answerPanel.frame.width
        let points: [CGPoint] = switch name {
        case "Close": [CGPoint(x: w - 25, y: 31)]
        case "Try again": stride(from: w - 24, to: 20, by: -14).map { CGPoint(x: $0, y: 66) }
        default: [CGPoint(x: w - 69, y: 31)]
        }
        for p in points where self.answerPanel != nil {
            mouse(.leftMouseDown, p, answerPanel)
            await NotchHarness.pause(0.03)
            mouse(.leftMouseUp, p, answerPanel)
            await NotchHarness.pause(0.05)
            if name == "Try again", harnessSession?.problem.isEmpty == true { return }
        }
    }

    private func snapCard(_ out: URL, _ name: String) {
        guard let view = answerPanel?.contentView else { return }
        NotchHarness.write(view, to: out.appendingPathComponent("\(name).png"))
    }
}
#endif
