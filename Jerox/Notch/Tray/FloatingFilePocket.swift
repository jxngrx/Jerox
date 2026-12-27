import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Floating drop pocket opened at the cursor when shaking a dragged file horizontally
/// (3 direction reversals within 500 ms). Keeps originals untouched; sends items to Notch Tray.
@MainActor
final class FloatingFilePocketController {
    static let shared = FloatingFilePocketController()

    private var panel: NSPanel?
    private var dragMonitor: Any?
    private var lastX: CGFloat?
    private var lastDir: Int = 0
    private var reversals: [TimeInterval] = []
    private var items: [URL] = []

    private init() {}

    func start() {
        guard dragMonitor == nil else { return }
        dragMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDragged) { [weak self] _ in
            Task { @MainActor in self?.handleDrag() }
        }
    }

    func stop() {
        if let m = dragMonitor { NSEvent.removeMonitor(m); dragMonitor = nil }
        panel?.orderOut(nil)
    }

    private func handleDrag() {
        guard UserDefaults.standard.bool(forKey: "notchShakePocket") else { return }
        let board = NSPasteboard(name: .drag)
        guard board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) else { return }

        let x = NSEvent.mouseLocation.x
        defer { lastX = x }
        guard let prev = lastX else { return }
        let dx = x - prev
        guard abs(dx) >= 8 else { return }

        let dir = dx > 0 ? 1 : -1
        if lastDir != 0 && dir != lastDir {
            let now = ProcessInfo.processInfo.systemUptime
            reversals.append(now)
            reversals.removeAll { now - $0 > 0.5 }
            if reversals.count >= 3 {
                reversals.removeAll()
                show(at: NSEvent.mouseLocation)
            }
        }
        lastDir = dir
    }

    func show(at point: NSPoint) {
        ensurePanel()
        render()
        panel?.setFrameOrigin(NSPoint(x: point.x - 110, y: point.y - 68))
        panel?.orderFrontRegardless()
    }

    func sendToTray() {
        if let notch = AppDelegate.shared?.notch {
            for u in items where !notch.state.shelfItems.contains(u) {
                notch.state.shelfItems.insert(u, at: 0)
            }
            if !items.isEmpty { notch.open(tab: .shelf) }
        }
        items.removeAll()
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 136),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel = p
    }

    private func render() {
        panel?.contentView = NSHostingView(rootView: PocketDropView(
            items: items,
            onDrop: { [weak self] urls in
                guard let self else { return }
                for u in urls where !self.items.contains(u) { self.items.append(u) }
                self.render()
            },
            onSendToTray: { [weak self] in self?.sendToTray() },
            onClose: { [weak self] in self?.items.removeAll(); self?.panel?.orderOut(nil) }
        ))
    }
}

private struct PocketDropView: View {
    let items: [URL]
    let onDrop: ([URL]) -> Void
    let onSendToTray: () -> Void
    let onClose: () -> Void
    @State private var targeted = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Label("File Pocket", systemImage: "tray.and.arrow.down.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                }.buttonStyle(.plain)
            }
            Text(items.isEmpty ? "Drop files here" : "\(items.count) file(s) parked")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(targeted ? 1 : 0.65))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Button("Send to Tray", action: onSendToTray)
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
                .disabled(items.isEmpty)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.95))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(targeted ? Color.cyan : Color.white.opacity(0.16), lineWidth: targeted ? 1.8 : 1)
                )
        )
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            loadDroppedURLs(providers, onDone: onDrop)
            return true
        }
    }
}
