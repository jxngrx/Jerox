import AppKit
import SwiftUI

final class StatusDropView: NSView {
    var onDropURLs: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return sender.draggingPasteboard.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) ? .copy : []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !urls.isEmpty else { return false }
        onDropURLs?(urls)
        return true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil // Pass mouse clicks straight through to the NSStatusBarButton.
    }
}

extension AppDelegate {
    @objc func openStudioAction(_ sender: Any?) { openStudio() }
    @objc func toggleShelfAction(_ sender: Any?) { toggleShelf() }
    @objc func toggleKeepAwakeAction(_ sender: Any?) {
        KeepAwakeService.shared.toggle()
        showToast(KeepAwakeService.shared.isActive ? "Keep Awake enabled" : "Keep Awake disabled", isError: false)
    }
    @objc func readScreenAction(_ sender: Any?) { readScreen() }
    @objc func dictateAction(_ sender: Any?) { toggleDictation() }
    @objc func pickColorAction(_ sender: Any?) {
        ScreenQREngine.pickScreenColor { [weak self] color in
            guard let color, let self else { return }
            let s = color.usingColorSpace(.sRGB) ?? color
            let hex = colorValues(from: RGBA(r: s.redComponent, g: s.greenComponent, b: s.blueComponent, a: s.alphaComponent)).hex
            self.publish(hex)
            self.model.add(Captured(clip: Clip(hex, kind: .color)))
            self.showToast("Copied \(hex)", isError: false)
        }
    }

    func installStatusDropTarget(on button: NSStatusBarButton) {
        let drop = StatusDropView(frame: button.bounds)
        drop.autoresizingMask = [.width, .height]
        drop.onDropURLs = { [weak self] urls in
            guard let self else { return }
            self.studioState.incomingURLs = urls
            self.studioState.category = ToolCatalog.suggestedCategory(for: urls)
            if let first = ToolCatalog.tools(in: self.studioState.category).first {
                self.studioState.selectedTool = first.id
            }
            self.openStudio()
        }
        button.addSubview(drop)
        statusDropView = drop
    }

    func toggleStudio() {
        if let studioWindow, studioWindow.isVisible, studioWindow.isKeyWindow {
            studioWindow.close()
        } else {
            openStudio()
        }
    }

    func openStudio() {
        closePanel()
        let window = studioWindow ?? {
            let host = NSHostingView(rootView: StudioView(state: studioState, model: model))
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1080, height: 700),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Jerox Studio"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = false
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(red: 0.032, green: 0.036, blue: 0.048, alpha: 1)
            window.minSize = NSSize(width: 960, height: 620)
            window.contentView = host
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            studioWindow = window
            return window
        }()
        NSApp.setActivationPolicy(.regular)
        applyAppIcon()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func sendClipToStudio(_ clip: Clip, tool: ToolID? = nil) {
        closePanel()
        if let tool, let desc = ToolCatalog.descriptor(tool) {
            studioState.category = desc.category
            studioState.selectedTool = tool
        } else if clip.kind == .code || prettyJSONDocument(clip.text) != nil {
            studioState.category = .developer
            studioState.selectedTool = .devJSON
        } else {
            studioState.category = .text
            studioState.selectedTool = .textClean
        }
        studioState.incomingText = clip.text
        openStudio()
    }

    func toggleShelf() {
        if let shelfPanel, shelfPanel.isVisible {
            shelfPanel.orderOut(nil)
            return
        }
        let panel = shelfPanel ?? {
            let host = NSHostingView(rootView: DropShelfView(state: studioState, onClose: { [weak self] in
                self?.shelfPanel?.orderOut(nil)
            }))
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 260, height: 260),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.isMovableByWindowBackground = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = host
            shelfPanel = p
            return p
        }()
        let mouse = NSEvent.mouseLocation
        let origin = clamp(NSPoint(x: mouse.x - 130, y: mouse.y - 130), around: mouse, size: NSSize(width: 260, height: 260))
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
    }

    func pinImage(_ image: NSImage, title: String) {
        let id = UUID()
        let maxDim: CGFloat = 420
        let scale = min(1, maxDim / max(max(1, image.size.width), max(1, image.size.height)))
        let size = NSSize(width: max(120, image.size.width * scale), height: max(80, image.size.height * scale))
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = PinnedImageView(image: image, title: title) { [weak self] in
            self?.pinnedPanels[id]?.orderOut(nil)
            self?.pinnedPanels.removeValue(forKey: id)
        }
        panel.contentView = NSHostingView(rootView: view)
        let mouse = NSEvent.mouseLocation
        panel.setFrame(NSRect(origin: clamp(NSPoint(x: mouse.x - size.width / 2, y: mouse.y - size.height / 2), around: mouse, size: size), size: size), display: true)
        panel.orderFrontRegardless()
        pinnedPanels[id] = panel
    }
}

private struct PinnedImageView: View {
    var image: NSImage
    var title: String
    var onClose: () -> Void
    @State private var hover = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
            if hover {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white, Color.black.opacity(0.65))
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
        .onHover { hover = $0 }
    }
}
