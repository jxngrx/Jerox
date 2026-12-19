import AVFoundation
import AppKit
import SwiftUI

/// Live mirrored front-camera preview strictly active only while visible.
struct NotchMirrorView: NSViewRepresentable {
    var mirrored: Bool = true
    var controller: CameraPreviewNSView? = nil

    func makeNSView(context: Context) -> CameraPreviewNSView {
        let view = controller ?? CameraPreviewNSView()
        view.setMirrored(mirrored)
        view.start()
        return view
    }

    func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {
        nsView.setMirrored(mirrored)
    }

    static func dismantleNSView(_ nsView: CameraPreviewNSView, coordinator: Coordinator) {
        nsView.stop()
    }
}

final class CameraPreviewNSView: NSView {
    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.jxngrx.jerox.notch.camera")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var started = false
    private var mirrored = true

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }

    func setMirrored(_ value: Bool) {
        mirrored = value
        if let conn = previewLayer?.connection, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = value
        }
    }

    func start() {
        guard !started else { return }
        started = true
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted { self?.configureAndRun() }
            }
        } else if status == .authorized {
            configureAndRun()
        }
    }

    private func configureAndRun() {
        queue.async { [weak self] in
            guard let self else { return }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
                    ?? AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: device) else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .high
            if self.session.canAddInput(input) { self.session.addInput(input) }
            if self.session.canAddOutput(self.photoOutput) { self.session.addOutput(self.photoOutput) }
            self.session.commitConfiguration()
            DispatchQueue.main.async {
                let preview = AVCaptureVideoPreviewLayer(session: self.session)
                preview.videoGravity = .resizeAspectFill
                preview.frame = self.bounds
                if let conn = preview.connection, conn.isVideoMirroringSupported {
                    conn.automaticallyAdjustsVideoMirroring = false
                    conn.isVideoMirrored = self.mirrored
                }
                self.layer?.addSublayer(preview)
                self.previewLayer = preview
            }
            self.session.startRunning()
        }
    }

    func stop() {
        guard started else { return }
        started = false
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }
}

// MARK: - Resizable Pop-Out Big Mirror Window

final class MirrorWindowController: NSObject, NSWindowDelegate {
    static let shared = MirrorWindowController()
    private var window: NSWindow?

    func open() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let host = NSHostingView(rootView: PopOutMirrorView(
            onTogglePin: { [weak self] pinned in
                self?.window?.level = pinned ? .floating : .normal
            },
            onClose: { [weak self] in
                self?.window?.close()
            }
        ))
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 380),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "Jerox Mirror"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.backgroundColor = NSColor(red: 0.06, green: 0.065, blue: 0.08, alpha: 1)
        w.minSize = NSSize(width: 240, height: 180)
        w.level = .floating
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.contentView = host
        w.center()
        window = w
        w.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
    }
}

private struct PopOutMirrorView: View {
    var onTogglePin: (Bool) -> Void
    var onClose: () -> Void
    @State private var mirrored = true
    @State private var pinned = true
    @State private var hover = false

    var body: some View {
        ZStack(alignment: .bottom) {
            NotchMirrorView(mirrored: mirrored)
                .ignoresSafeArea()

            HStack(spacing: 10) {
                Button {
                    mirrored.toggle()
                } label: {
                    Label(mirrored ? "Mirrored" : "Normal", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    pinned.toggle()
                    onTogglePin(pinned)
                } label: {
                    Label(pinned ? "On Top" : "Normal", systemImage: pinned ? "pin.fill" : "pin")
                        .font(.system(size: 11.5, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(pinned ? JeroxInk.accent.opacity(0.85) : .black.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)

                Spacer()

                Text("Drag corner to resize")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
            )
            .opacity(hover ? 1 : 0.35)
            .animation(.easeOut(duration: 0.18), value: hover)
        }
        .onHover { hover = $0 }
    }
}
