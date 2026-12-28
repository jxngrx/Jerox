import AVFoundation
import SwiftUI

/// Settings → Face ID.
struct FaceIDSettingsView: SettingsBlocks {
    private let face = FaceID.shared
    @AppStorage(FaceID.onKey) private var isOn = false
    @AppStorage(FaceID.lockKey) private var onLock = true
    @AppStorage(FaceID.windowsKey) private var onWindows = true
    @AppStorage(FaceID.sudoKey) private var onSudo = true
    @AppStorage(FaceID.autoKey) private var isAutomatic = false
    @State private var password = ""
    @State private var problem = ""
    @State private var lesson: Lesson?
    @State private var isTrying = false
    @State private var isErasing = false
    @State private var confirmedUntil = Date.distantPast
    private let permissions = PermissionsChecker.shared
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private struct Lesson: Identifiable { let id = UUID(); var old: Face? }

    private var canLook: Bool { permissions.cameraGranted && FacePrint.isAvailable }

    private var missing: String? {
        if !FacePrint.isAvailable { return "This macOS version has no face matcher that Jerox can use." }
        if !permissions.cameraGranted { return "Allow the camera." }
        if !permissions.axGranted { return "Allow Accessibility." }
        if !face.hasPassword || face.isPasswordOld { return "Save your Mac password." }
        if face.faces.allSatisfy(face.isOutdated) { return face.faces.isEmpty ? "Add your face." : "Recalibrate your face." }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            group("Face ID", hint: "Look at the camera and blink. Jerox then types your Mac password for you.") {
                row("Use Face ID") { switchToggle(Binding(get: { isOn }, set: turn)).disabled(missing != nil && !isOn) }
                if let missing { line { Label(missing, systemImage: "arrow.down.circle.fill").foregroundStyle(JeroxInk.amber) } }
                row("Start") {
                    Picker("Start", selection: Binding(get: { isAutomatic }, set: setAutomatic)) {
                        Text("When I click").tag(false)
                        Text("Automatically").tag(true)
                    }
                    .labelsHidden().pickerStyle(.segmented).fixedSize()
                }
                if isAutomatic {
                    line {
                        Label("Any app can open a password window. If you look and blink, it is approved, even if you did not ask for it.", systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12)).foregroundStyle(JeroxInk.amber).fixedSize(horizontal: false, vertical: true)
                    }
                }
                row("Lock screen") { switchToggle($onLock) }
                row("Password windows, Touch ID windows and Apple app locks") { switchToggle($onWindows) }
                row("sudo in Terminal") { switchToggle($onSudo) }
            }
            .onChange(of: "\(onLock)\(onWindows)\(onSudo)") { _, _ in face.apply() }

            group("Set up") {
                row("Camera") { permission(permissions.cameraGranted) { permissions.requestCamera() } }
                row("Accessibility, to type the password") { permission(permissions.axGranted) { permissions.requestAX() } }
                line {
                    HStack(spacing: 10) {
                        Text("Mac password").frame(maxWidth: .infinity, alignment: .leading)
                        if face.hasPassword && !face.isPasswordOld { Image(systemName: "checkmark.circle.fill").foregroundStyle(JeroxInk.emerald).accessibilityLabel("Saved") }
                        SecureField(face.hasPassword ? "Saved. Type to change" : "Stays in this Mac's Keychain", text: $password)
                            .textFieldStyle(.roundedBorder).frame(width: 210).onSubmit(savePassword)
                        Button("Save", action: savePassword).disabled(password.isEmpty)
                    }
                }
                if !problem.isEmpty { line { Text(problem).foregroundStyle(JeroxInk.danger) } }
            }

            group("Faces") {
                ForEach(face.faces) { person in
                    line {
                        HStack(spacing: 10) {
                            CategoryBadge(symbol: "faceid", color: JeroxInk.accent, size: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name)
                                Text(face.isOutdated(person) ? "macOS changed. Recalibrate it" : "Added \(person.added.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption).foregroundStyle(face.isOutdated(person) ? AnyShapeStyle(JeroxInk.amber) : AnyShapeStyle(.secondary))
                            }
                            Spacer()
                            Button("Recalibrate") { teach(person) }.disabled(!canLook)
                            Button { face.remove(person) } label: { Image(systemName: "trash") }.help("Remove \(person.name)").accessibilityLabel("Remove \(person.name)")
                        }
                    }
                }
                line {
                    HStack {
                        Button { teach(nil) } label: { Label("Add face", systemImage: "plus") }.disabled(face.faces.count >= 5 || !canLook)
                        Button { isTrying = true } label: { Label("Try it", systemImage: "eye") }.disabled(face.faces.isEmpty || !canLook)
                        Spacer()
                        Button("Delete everything", role: .destructive) { isErasing = true }.disabled(face.faces.isEmpty && !face.hasPassword)
                    }
                }
            }

            group("Good to know") {
                fact("exclamationmark.shield.fill", JeroxInk.amber, "Weaker than Touch ID and iPhone Face ID. The Mac camera sees no depth: a photo fails, but a good video of you blinking, or a close lookalike, may pass.")
                fact("person.2.fill", JeroxInk.violet, "Everyone you add can open this Mac and approve changes on it.")
                fact("cursorarrow.click", JeroxInk.accent, "\"When I click\" is safer: nothing gets your password just because you look at the screen. \"Automatically\" looks as soon as a password is asked for; after you lock the Mac yourself, it looks when you touch it again. Websites and the password fields of other apps are never filled in.")
                fact("power", JeroxInk.emerald, "After a restart macOS wants the password once. After 5 unknown faces, too.")
            }
        }
        .onAppear { face.load(); permissions.refreshAll() }
        .onReceive(timer) { _ in permissions.refreshAll() }
        .sheet(item: $lesson) { FaceLessonView(old: $0.old) }
        .sheet(isPresented: $isTrying) { FaceTryView() }
        .confirmationDialog("Delete all faces and the saved password?", isPresented: $isErasing) {
            Button("Delete", role: .destructive) { face.removeAll() }
        } message: { Text("This cannot be undone. Face ID turns off.") }
    }

    private func permission(_ ok: Bool, _ ask: @escaping () -> Void) -> some View {
        Group {
            if ok { Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(JeroxInk.emerald) } else { Button("Allow", action: ask) }
        }
    }

    private func fact(_ symbol: String, _ color: Color, _ text: String) -> some View {
        line {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol).foregroundStyle(color).frame(width: 20)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: 12))
        }
    }

    private func turn(_ on: Bool) {
        guard on else { isOn = false; return face.apply() }
        guarded("turn on Face ID") { isOn = true; face.apply() }
    }

    /// Less safe, so it is confirmed; going back is not.
    private func setAutomatic(_ on: Bool) {
        guard on else { return isAutomatic = false }
        guarded("let Face ID start by itself") { isAutomatic = true }
    }

    private func teach(_ person: Face?) {
        guarded(person == nil ? "add a face" : "recalibrate a face") { lesson = Lesson(old: person) }
    }

    /// macOS checks the password itself, which is proof enough of who types it.
    private func savePassword() {
        problem = face.save(password: password) ?? ""
        password = ""
    }

    /// One confirmation covers the next three minutes.
    private func guarded(_ reason: String, _ action: @escaping () -> Void) {
        if confirmedUntil > Date() { return action() }
        Task { @MainActor in
            guard await face.confirm(reason) else { return }
            confirmedUntil = Date() + 180
            action()
        }
    }
}

/// Adds a face: the ring fills while you look, turn, nod and blink.
struct FaceLessonView: View {
    var old: Face?
    @Environment(\.dismiss) private var dismiss
    @State private var camera = FaceCamera()
    @State private var lesson = FaceLesson()
    @State private var name = ""
    @State private var isSeen = false
    @State private var problem = ""
    #if JEROX_HARNESS
    static var harnessLesson: FaceLesson?
    #endif

    private var words: String {
        if lesson.step != .done && !isSeen { return "Come closer, in good light" }
        if lesson.isSomeoneElse { return "Only one person at a time" }
        switch lesson.step {
        case .front: return "Look at the camera"
        case .side: return "Turn your head a little to one side"
        case .otherSide: return "Now to the other side"
        case .nod: return "Look a little up, then down"
        case .blink: return "Blink slowly, three times"
        case .done: return old == nil ? "Who is this?" : "Recalibrated"
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            FaceRing(session: camera.session, progress: lesson.progress, isDone: lesson.step == .done)
            Text(words).font(.system(size: 17, weight: .semibold)).multilineTextAlignment(.center).frame(height: 24)
                .accessibilityAddTraits(.updatesFrequently)
            if lesson.step == .done && old == nil {
                TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 200).onSubmit(save)
            }
            if !problem.isEmpty { Text(problem).font(.system(size: 12)).foregroundStyle(JeroxInk.danger) }
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(old == nil ? "Save" : "Done", action: save).keyboardShortcut(.defaultAction)
                    .disabled(lesson.step != .done || (old == nil && name.trimmingCharacters(in: .whitespaces).isEmpty))
            }
        }
        .padding(28)
        .frame(width: 400, height: 440)
        .background(.black)
        .environment(\.colorScheme, .dark)
        .onAppear {
            #if JEROX_HARNESS
            if let sample = Self.harnessLesson { lesson = sample; isSeen = true }
            #endif
            camera.start { frame in
                isSeen = frame != nil
                guard let frame, lesson.step != .done else { return }
                lesson.add(frame)
                if lesson.step == .done { camera.stop() }
            }
        }
        .onDisappear { camera.stop() }
        #if JEROX_HARNESS
        .onReceive(NotificationCenter.default.publisher(for: .init("harnessFace"))) { if let frame = $0.object as? FaceFrame { lesson.add(frame) } }
        #endif
    }

    private func save() {
        guard lesson.step == .done else { return }
        let person = Face(id: old?.id ?? UUID(), name: old?.name ?? name.trimmingCharacters(in: .whitespaces), prints: lesson.prints,
                          openEyes: lesson.openEyes, shutEyes: lesson.shutEyes, model: FacePrint.model)
        if FaceID.shared.save(person) { dismiss() } else { problem = "The Keychain did not save it." }
    }
}

/// The real check without typing anything, to see whether it knows you and not someone else.
struct FaceTryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var camera = FaceCamera()
    @State private var match = FaceMatch(faces: FaceID.shared.usable)
    @State private var likeness: Float = 0
    @State private var known: String?

    var body: some View {
        VStack(spacing: 18) {
            FaceRing(session: camera.session, progress: Double(min(1, max(0, likeness))), isDone: known != nil)
            Text(known.map { "Unlocked for \($0)" } ?? (likeness >= FaceMatch.limit ? "Now blink" : "Look at the camera"))
                .font(.system(size: 17, weight: .semibold)).foregroundStyle(known == nil ? AnyShapeStyle(.primary) : AnyShapeStyle(FaceMark.blue))
            Text("Likeness \(Int(likeness * 100)) %, needs \(Int(FaceMatch.limit * 100)) %. Let someone else try too: it must not unlock.")
                .font(.system(size: 12)).monospacedDigit().foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("Again") { known = nil; match = FaceMatch(faces: FaceID.shared.usable) }.disabled(known == nil)
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 400, height: 440)
        .background(.black)
        .environment(\.colorScheme, .dark)
        .onAppear {
            camera.start { frame in
                likeness = frame.map { frame in FaceID.shared.usable.map { $0.likeness(frame.print) }.max() ?? 0 } ?? 0
                guard known == nil, case .known(let id) = match.add(frame) else { return }
                known = FaceID.shared.faces.first { $0.id == id }?.name
            }
        }
        .onDisappear { camera.stop() }
    }
}

/// The camera in a circle of fine ticks that turn blue; at the end one solid ring with a tick.
private struct FaceRing: View {
    var session: AVCaptureSession
    var progress: Double
    var isDone = false

    var body: some View {
        ZStack {
            if !isDone {
                Image(systemName: "faceid").font(.system(size: 60)).foregroundStyle(.white.opacity(0.25))
                CameraLayer(session: session).clipShape(Circle()).transition(.opacity)
            }
            ForEach(0..<72, id: \.self) { tick in
                let isFull = Double(tick) < progress * 72
                Capsule().fill(isFull ? FaceMark.blue : .white.opacity(0.75)).frame(width: 2, height: isFull ? 15 : 10)
                    .offset(y: -113).rotationEffect(.degrees(Double(tick) * 5 - 110))
            }
            .opacity(isDone ? 0 : 1)
            Circle().stroke(FaceMark.blue, lineWidth: 11).padding(-14).scaleEffect(isDone ? 1 : 1.04).opacity(isDone ? 1 : 0)
            Tick().trim(from: 0, to: isDone ? 1 : 0).stroke(FaceMark.blue, style: StrokeStyle(lineWidth: 9, lineCap: .round, lineJoin: .round))
                .frame(width: 150, height: 150).opacity(isDone ? 1 : 0)
        }
        .frame(width: 196, height: 196)
        .padding(24)
        .animation(.easeOut(duration: 0.25), value: progress)
        .animation(MotionTokens.shouldReduceMotion ? nil : .easeOut(duration: 0.4), value: isDone)
        .accessibilityElement()
        .accessibilityLabel("Camera")
        .accessibilityValue("\(Int(progress * 100)) percent")
    }
}

private struct CameraLayer: NSViewRepresentable {
    var session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView(), layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard let connection = (view.layer as? AVCaptureVideoPreviewLayer)?.connection, connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = true
    }
}
