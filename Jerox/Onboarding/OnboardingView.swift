import ServiceManagement
import SwiftUI

/// One thing the tour shows: pictures of the real app, or the live Face ID drawing.
struct TourShot {
    enum Place { case notch, panel, face(FaceID.Phase) }
    var label: String
    var text: String
    var frames: [String] = []
    var place = Place.notch
}

enum TourStep: CaseIterable {
    case welcome, music, news, day, work, typing, face, pets, access, ready

    /// Shown after an update; the rest is for new people.
    static let whatsNew: [TourStep] = [.music, .news, .day, .face, .pets, .ready]

    var title: String {
        switch self {
        case .welcome: "Meet your notch"
        case .music: "Music, with the words"
        case .news: "Small news lands around the camera"
        case .day: "Your day, one glance away"
        case .work: "Files, agents and tools"
        case .typing: "Copy, talk, circle, done"
        case .face: "Unlock with your face"
        case .pets: "Pick a friend for your pointer"
        case .access: "Choose what Jerox may use"
        case .ready: "You're ready"
        }
    }

    var shots: [TourShot] {
        switch self {
        case .welcome: [
            TourShot(label: "Closed", text: "Point at it to open it.", frames: ["closed"]),
            TourShot(label: "Open", text: "Music, your Mac, a focus timer and your to-dos. Move the pointer away and it closes again.", frames: ["nook"])]
        case .music: [
            TourShot(label: "Lyrics", text: "The notch grows and follows the song. Click a line to jump to it.", frames: ["lyrics"]),
            TourShot(label: "Full screen", text: "The player fills the screen, and can stay on the lock screen while music plays.", frames: ["player-0", "player-1", "player-2", "player-3"], place: .panel),
            TourShot(label: "Sound and display", text: "Volume and brightness sit in the notch too.", frames: ["sound"])]
        case .news: [
            TourShot(label: "Messages", text: "Notifications open under the camera, and you can answer right there.", frames: ["message"]),
            TourShot(label: "Volume", text: "The volume and brightness keys move a thin bar beside the camera.", frames: ["volume-2", "volume-4", "volume-6", "volume-8"]),
            TourShot(label: "Breaks", text: "Friendly nudges to sit up, drink, rest your eyes and breathe.", frames: ["posture", "water", "eyes", "breathe"])]
        case .day: [
            TourShot(label: "Countdowns", text: "Tea in four minutes, a flight in sixteen days. Both keep counting in the closed notch.", frames: ["countdowns"]),
            TourShot(label: "Calendar", text: "Today's events, with a button to join the call.", frames: ["calendar"]),
            TourShot(label: "Widgets", text: "Tap a widget and it lands in the notch. To-dos sync with Apple Reminders.", frames: ["gallery"], place: .panel),
            TourShot(label: "Your Mac", text: "Processor, memory, disk, network and battery, live.", frames: ["system"])]
        case .work: [
            TourShot(label: "Tray", text: "Drop files on the notch, change their format, and drag them out anywhere.", frames: ["tray"]),
            TourShot(label: "AI sessions", text: "See what your coding agents are doing and reply without switching windows.", frames: ["ai"]),
            TourShot(label: "Studio", text: "Tools for images, PDFs, video, text and code. Each group is a small download from Settings.", frames: ["studio"], place: .panel)]
        case .typing: [
            TourShot(label: "Clipboard", text: "Everything you copied, searchable. Press a number to paste.", frames: ["clipboard"], place: .panel),
            TourShot(label: "Rewrite", text: "Select text anywhere and pick a tone.", frames: ["rewrite"], place: .panel),
            TourShot(label: "Dictate", text: "Speak, and the words appear where you were typing.", frames: ["dictate"], place: .panel),
            TourShot(label: "Circle to ask", text: "Hold Control and Option, draw around anything on the screen, and ask about it.", frames: ["circle"], place: .panel)]
        case .face: [
            TourShot(label: "Look", text: "Jerox finds your face with the Mac's own camera. Pictures never leave this Mac.", place: .face(.looking)),
            TourShot(label: "Blink", text: "A blink shows it's you and not a photo.", place: .face(.blink)),
            TourShot(label: "You're in", text: "Works on the lock screen and for password prompts. Add your face later in Settings, Face ID.", place: .face(.known("")))]
        case .pets, .access, .ready: []
        }
    }

    /// For steps without pictures.
    var text: String {
        switch self {
        case .pets: "It runs after the pointer, taps when you click, jumps on a middle click and naps when you stop. Your choice starts right away."
        case .access: "All optional. macOS asks you to confirm each one."
        case .ready: "Point at the notch whenever you want. These keys work everywhere."
        default: ""
        }
    }
}

/// The first-run tour, and "What's new" after an update. The window is a small Mac: one notch
/// stays at the top edge and changes shape from step to step.
struct OnboardingView: View {
    static let size = CGSize(width: 980, height: 680)
    /// macOS restarts an app to give it screen recording; the tour continues from here.
    static let stepKey = "welcomeStep"

    var steps = TourStep.allCases
    var version: String?
    var still = false
    var onDone: () -> Void

    @State private var index: Int
    @State private var shot: Int
    @State private var frame = 0
    /// Stops moving on by itself once someone picks a picture.
    @State private var picked = false
    @State private var loginItem = SMAppService.mainApp.status == .enabled
    @AppStorage(MouseCursorStyle.key) private var pet = MouseCursorStyle.system.rawValue
    private var access = PermissionsChecker.shared
    private let poll = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()

    init(steps: [TourStep] = TourStep.allCases, version: String? = nil, step: Int = 0, shot: Int = 0, still: Bool = false, onDone: @escaping () -> Void) {
        (self.steps, self.version, self.still, self.onDone) = (steps, version, still, onDone)
        _index = State(initialValue: steps.indices.contains(step) ? step : 0)
        _shot = State(initialValue: shot)
    }

    private var step: TourStep { steps[index] }
    private var current: TourShot? { step.shots.indices.contains(shot) ? step.shots[shot] : nil }
    private var picture: String? { current.flatMap { $0.frames.isEmpty ? nil : $0.frames[frame % $0.frames.count] } }
    private var isLast: Bool { index == steps.count - 1 }
    private var calm: Bool { still || MotionTokens.shouldReduceMotion }
    private var flow: Animation { calm ? .easeOut(duration: 0.15) : .spring(response: 0.55, dampingFraction: 0.8) }

    var body: some View {
        ZStack(alignment: .top) {
            wallpaper
            stage
            notch
            VStack(spacing: 0) {
                Spacer()
                if step != .welcome, step.shots.count > 1 { chips.padding(.bottom, 20).transition(.opacity) }
                words
                footer
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(.black)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .task(id: [index, shot]) { await play() }
        .onAppear { access.refreshAll() }
        .onReceive(poll) { _ in if step == .access { access.refreshAll() } }
    }

    /// The old one is gone before the notch has changed shape.
    private func swap(_ arrive: AnyTransition) -> AnyTransition {
        calm ? .opacity : .asymmetric(insertion: arrive, removal: .opacity.animation(.easeOut(duration: 0.12)))
    }

    // MARK: Moving through it

    private func go(_ next: Int) {
        guard steps.indices.contains(next) else { return }
        withAnimation(flow) { (index, shot, frame, picked) = (next, 0, 0, false) }
        if version == nil { UserDefaults.standard.set(next, forKey: Self.stepKey) }
    }

    private func pick(_ next: Int) { withAnimation(flow) { (shot, frame, picked) = (next, 0, true) } }

    private func finish() {
        if version == nil { UserDefaults.standard.removeObject(forKey: Self.stepKey) }
        onDone()
    }

    /// Plays the pictures of one shot, then the next shot, around and around.
    private func play() async {
        guard !calm, let current else { return }
        let count = max(1, current.frames.count)
        let pace = count > 1 ? (step == .news && shot == 1 ? 0.55 : 1.5) : step == .welcome ? 4.5 : step == .face ? 2.6 : 4
        while !Task.isCancelled {
            for next in 1...count {
                try? await Task.sleep(for: .seconds(pace))
                if Task.isCancelled { return }
                if next < count { withAnimation(flow) { frame = next } }
            }
            if picked || step == .welcome && shot == 1 {
                if count == 1 { return }
                withAnimation(flow) { frame = 0 }
            } else {
                withAnimation(flow) { (shot, frame) = ((shot + 1) % step.shots.count, 0) }
                return
            }
        }
    }

    // MARK: The small Mac

    private var wallpaper: some View {
        Group { if let wall = Self.image("wall") { Image(nsImage: wall).resizable().aspectRatio(contentMode: .fill) } }
            .frame(width: Self.size.width * 1.3, height: 620)
            .offset(x: Self.size.width * (0.13 - 0.26 * Double(index) / Double(max(1, steps.count - 1))))
            .animation(calm ? nil : .spring(response: 1.3, dampingFraction: 0.95), value: index)
            .frame(width: Self.size.width, height: 620)
            .overlay(LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .black.opacity(0.35), location: 0.45), .init(color: .black, location: 0.72)], startPoint: .top, endPoint: .bottom))
            .clipped()
            .accessibilityHidden(true)
    }

    /// Size of the black shape for what it holds; pictures are twice their size on screen.
    private var notchSize: CGSize {
        if case .face(let phase)? = current?.place { return CGSize(width: 200, height: phase == .blink ? 176 : 142) }
        guard case .notch? = current?.place, let picture, let image = Self.image(picture) else { return CGSize(width: 190, height: 34) }
        let scale = Self.scale(image)
        // Open tabs carry their tab bar under the notch; the black shape ends above it.
        return CGSize(width: image.size.width * scale - 4, height: (image.size.height - (image.size.width > 1500 ? 83 : 2)) * scale)
    }

    private static func scale(_ image: NSImage) -> CGFloat { min(0.5, 800 / image.size.width) }

    private var notch: some View {
        let size = notchSize
        return ZStack(alignment: .top) {
            NotchShape(topCornerRadius: 9, bottomCornerRadius: size.height > 60 ? 28 : 11)
                .fill(.black)
                .frame(width: size.width, height: size.height)
                .shadow(color: .black.opacity(0.5), radius: 22, y: 12)
            if case .notch? = current?.place, let picture, let image = Self.image(picture) {
                Image(nsImage: image).resizable()
                    .frame(width: image.size.width * Self.scale(image), height: image.size.height * Self.scale(image))
                    .id(picture)
                    .transition(swap(AnyTransition(.blurReplace).combined(with: .scale(scale: 0.9, anchor: .top))))
            }
            if case .face(let phase)? = current?.place {
                VStack(spacing: 12) {
                    FaceMark(phase: phase).frame(width: 72, height: 72)
                    if phase == .blink { Text("Now blink").font(.system(size: 13, weight: .medium)).transition(.opacity) }
                }
                .padding(.top, 42)
                .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onHover { if step == .welcome, shot != ($0 ? 1 : 0) { pick($0 ? 1 : 0) } }
        .onTapGesture { if step == .welcome { pick(1 - shot) } }
        .accessibilityElement()
        .accessibilityLabel(current.map { "Example: \($0.label)" } ?? "Notch")
        .accessibilityAction { if step == .welcome { pick(1 - shot) } }
    }

    @ViewBuilder private var stage: some View {
        ZStack {
            if case .panel? = current?.place, let picture, let image = Self.image(picture) {
                let scale = min(0.5, 620 / image.size.width, 350 / image.size.height)
                Image(nsImage: image).resizable()
                    .frame(width: image.size.width * scale, height: image.size.height * scale)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.55), radius: 30, y: 18)
                    .id(current?.label)
                    // Out of the notch, and back into it.
                    .transition(calm ? .opacity : .scale(scale: 0.25, anchor: .top).combined(with: .offset(y: -60)).combined(with: .opacity))
                    .accessibilityHidden(true)
            }
            switch step {
            case .welcome where shot == 0:
                Image(systemName: "chevron.compact.up").font(.system(size: 44, weight: .light)).foregroundStyle(.white.opacity(0.85))
                    .symbolEffect(.wiggle.up, options: .repeating, isActive: !calm)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .transition(.opacity).accessibilityHidden(true)
            case .pets: pets.transition(.blurReplace)
            case .access: permissions.transition(.blurReplace)
            case .ready: keys.transition(.blurReplace)
            default: EmptyView()
            }
        }
        .frame(height: 360)
        .padding(.top, 52)
    }

    // MARK: Steps you can use

    private var pets: some View {
        HStack(spacing: 14) {
            ForEach(MouseCursorStyle.allCases) { style in
                let on = pet == style.rawValue
                Button {
                    pet = style.rawValue
                    MouseCursor.shared.apply()
                } label: {
                    VStack(spacing: 10) {
                        Group {
                            if let companion = style.companion { turning(companion) } else { Image(systemName: "cursorarrow").font(.system(size: 40)) }
                        }
                        .frame(width: 130, height: 130)
                        Text(style.title).font(.system(size: 13, weight: .semibold))
                    }
                    .padding(.vertical, 16)
                    .frame(width: 156)
                    .background(on ? AnyShapeStyle(Color(red: 0.03, green: 0.16, blue: 0.4)) : AnyShapeStyle(.black.opacity(0.78)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(on ? FaceMark.blue : .white.opacity(0.12), lineWidth: on ? 2 : 0.7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(TourPress())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(flow, value: pet)
    }

    private func turning(_ companion: Companion) -> some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: calm)) { time in
            Canvas { context, size in
                context.withCGContext { ctx in
                    // CompanionArt draws with y up.
                    ctx.translateBy(x: size.width / 2, y: size.height * 0.74)
                    ctx.scaleBy(x: 1.45, y: -1.45)
                    var frame = CompanionFrame(pose: companion.stand)
                    if !calm {
                        frame.time = time.date.timeIntervalSinceReferenceDate
                        frame.yaw = frame.time * 0.9
                    }
                    CompanionArt.draw(companion, frame, in: ctx, ground: .zero)
                }
            }
        }
    }

    private var permissions: some View {
        LazyVGrid(columns: [GridItem(.fixed(390), spacing: 12), GridItem(.fixed(390))], spacing: 12) {
            row("Accessibility", "Paste, media keys, notifications", "hand.raised.fill", access.axGranted, access.requestAX)
            row("Screen recording", "Circle to ask, read text on screen", "rectangle.dashed.badge.record", access.screenGranted, access.requestScreen)
            row("Microphone", "Dictation", "mic.fill", access.micGranted, access.requestMic)
            row("Speech recognition", "Live text while you talk", "waveform", access.speechGranted, access.requestSpeech)
            row("Camera", "Face ID and the mirror", "video.fill", access.cameraGranted, access.requestCamera)
            row("Calendar", "Events and call links", "calendar", access.calendarGranted, access.requestCalendar)
            row("Reminders", "Your to-dos in the notch", "checklist", access.remindersGranted, access.requestReminders)
        }
    }

    private func row(_ title: String, _ detail: String, _ symbol: String, _ allowed: Bool, _ ask: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
            if allowed {
                Label("Allowed", systemImage: "checkmark").font(.system(size: 12, weight: .semibold)).foregroundStyle(FaceMark.blue)
                    .transition(.blurReplace)
            } else {
                Button("Allow", action: ask).buttonStyle(TourPill()).accessibilityLabel("Allow \(title)")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 62)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .animation(flow, value: allowed)
    }

    private var keys: some View {
        VStack(spacing: 0) {
            key("Clipboard history", "show", ShortcutDefaults.showCode, ShortcutDefaults.showMods)
            key("Rewrite selected text", "rephrase", ShortcutDefaults.rephraseCode, ShortcutDefaults.rephraseMods)
            key("Dictate", "dictate", ShortcutDefaults.dictateCode, ShortcutDefaults.dictateMods)
            key("Read text on screen", "read", ShortcutDefaults.readCode, ShortcutDefaults.readMods)
            key("Open Studio", "studio", ShortcutDefaults.studioCode, ShortcutDefaults.studioMods)
            line("Circle to ask") { Text("Hold").foregroundStyle(.white.opacity(0.7)); caps(["⌃", "⌥"]) }
            line("Open Jerox when you log in") {
                Toggle("Open Jerox when you log in", isOn: $loginItem).labelsHidden().toggleStyle(.switch).tint(FaceMark.blue)
                    .onChange(of: loginItem) { _, on in
                        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
                        catch { loginItem = SMAppService.mainApp.status == .enabled }
                    }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 8)
        .frame(width: 480)
        .background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func key(_ title: String, _ name: String, _ code: Int, _ mods: Int) -> some View {
        let saved = UserDefaults.standard
        return line(title) {
            caps(shortcutParts(code: saved.object(forKey: "hotkey.\(name).code") as? Int ?? code, mods: saved.object(forKey: "hotkey.\(name).mods") as? Int ?? mods))
        }
    }

    private func line(_ title: String, @ViewBuilder _ trailing: () -> some View) -> some View {
        HStack(spacing: 6) { Text(title); Spacer(); trailing() }.font(.system(size: 13, weight: .medium)).frame(height: 44)
    }

    private func caps(_ parts: [String]) -> some View {
        HStack(spacing: 4) {
            ForEach(parts, id: \.self) { part in
                Text(part).font(.system(size: 13, weight: .medium)).padding(.horizontal, 6).frame(minWidth: 26, minHeight: 26)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
    }

    // MARK: Words and buttons

    private var chips: some View {
        HStack(spacing: 6) {
            ForEach(Array(step.shots.enumerated()), id: \.offset) { i, item in
                Button(item.label) { pick(i) }
                    .buttonStyle(TourPill(on: i == shot))
                    .accessibilityAddTraits(i == shot ? .isSelected : [])
            }
        }
    }

    private var words: some View {
        VStack(spacing: 10) {
            Text(step.title).font(.system(size: 34, weight: .semibold)).tracking(-0.7)
                .id(step).transition(swap(AnyTransition(.blurReplace)))
                .accessibilityAddTraits(.isHeader)
            let text = current?.text ?? step.text
            Text(text).font(.system(size: 15)).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).lineSpacing(3)
                .frame(width: 640, height: 46, alignment: .top)
                .id(text).transition(swap(AnyTransition(.blurReplace)))
        }
        .foregroundStyle(.white)
    }

    private var footer: some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(steps.indices, id: \.self) { i in
                    Button { go(i) } label: {
                        Capsule().fill(i == index ? FaceMark.blue : .white.opacity(0.25)).frame(width: i == index ? 26 : 7, height: 7)
                            .padding(.vertical, 8).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Step \(i + 1) of \(steps.count): \(steps[i].title)")
                }
            }
            HStack {
                if index > 0 {
                    Button("Back") { go(index - 1) }.buttonStyle(TourPill(large: true)).keyboardShortcut(.leftArrow, modifiers: [])
                } else if let version {
                    Text("New in Jerox \(version)").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                } else {
                    Button("Skip the tour", action: finish).buttonStyle(TourPill(large: true))
                }
                Spacer()
                // The right arrow goes on too, but never closes the window.
                if !isLast { Button("") { go(index + 1) }.keyboardShortcut(.rightArrow, modifiers: []).opacity(0).frame(width: 0).accessibilityHidden(true) }
                Button(isLast ? version == nil ? "Start using Jerox" : "Done" : "Continue") { isLast ? finish() : go(index + 1) }
                    .buttonStyle(TourPill(on: true, large: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 14).padding(.bottom, 24)
    }

    // MARK: Pictures

    private static var images: [String: NSImage] = [:]
    /// `size` is in pixels.
    private static func image(_ name: String) -> NSImage? {
        if let known = images[name] { return known }
        guard let url = Bundle.main.url(forResource: "tour-\(name)", withExtension: "webp"), let image = NSImage(contentsOf: url), let rep = image.representations.first else { return nil }
        image.size = NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        images[name] = image
        return image
    }
    /// The tour is seen once; its pictures should not stay in memory.
    static func forgetPictures() { images = [:] }
}

private struct TourPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct TourPill: ButtonStyle {
    var on = false
    var large = false
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 14 : 12.5, weight: .semibold))
            .foregroundStyle(on ? .black : .white)
            .padding(.horizontal, large ? 20 : 13).frame(height: large ? 38 : 28)
            .background(.white.opacity(on ? (isOver ? 0.88 : 1) : (isOver ? 0.24 : 0.14)), in: Capsule())
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .onHover { isOver = $0 }
    }
}
