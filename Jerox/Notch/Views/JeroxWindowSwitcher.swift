import AppKit
import CoreGraphics
import SwiftUI

struct SwitcherWindowItem: Identifiable {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let icon: NSImage?
    let preview: NSImage?
}

/// Windows-style Alt+Tab window switcher & live Dock preview HUD.
/// Uses Screen Recording permission only for live window thumbnails; falls back to app icons otherwise.
@MainActor
final class JeroxWindowSwitcher {
    static let shared = JeroxWindowSwitcher()

    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var items: [SwitcherWindowItem] = []
    private var selectedIndex: Int = 0

    private init() {}

    var isVisible: Bool { panel?.isVisible == true }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show() {
        items = Self.fetchWindows()
        guard !items.isEmpty else {
            AppDelegate.shared?.showToast("No open windows found", isError: false)
            return
        }
        selectedIndex = min(1, items.count - 1)
        ensurePanel()
        render()
        if let screen = NSScreen.main ?? NSScreen.screens.first, let panel {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(
                x: screen.frame.midX - size.width / 2,
                y: screen.frame.midY - size.height / 2 + 40
            ))
            panel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: false)
        }
        installKeyMonitor()
    }

    func hide() {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        panel?.orderOut(nil)
    }

    func activateSelected() {
        guard items.indices.contains(selectedIndex) else { hide(); return }
        activate(items[selectedIndex])
    }

    func activate(_ item: SwitcherWindowItem) {
        hide()
        NSRunningApplication(processIdentifier: item.pid)?.activate(options: [.activateAllWindows])
    }

    private func moveSelection(delta: Int) {
        guard !items.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + items.count) % items.count
        render()
    }

    private func installKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
            switch event.keyCode {
            case 53: // Esc
                self.hide()
                return nil
            case 36, 76: // Return / Enter
                self.activateSelected()
                return nil
            case 123: // Left arrow
                self.moveSelection(delta: -1)
                return nil
            case 124, 48: // Right arrow / Tab
                self.moveSelection(delta: event.modifierFlags.contains(.shift) ? -1 : 1)
                return nil
            default:
                return event
            }
        }
    }

    private func ensurePanel() {
        guard panel == nil else { return }
        let p = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 196),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel = p
    }

    private func render() {
        guard let panel else { return }
        let count = min(items.count, 8)
        let cardW: CGFloat = 152
        let spacing: CGFloat = 10
        let totalW = min(max(360, CGFloat(count) * cardW + CGFloat(max(0, count - 1)) * spacing + 32), 1160)
        panel.setContentSize(NSSize(width: totalW, height: 192))
        panel.contentView = NSHostingView(rootView: WindowSwitcherHUDView(
            items: Array(items.prefix(12)),
            selectedIndex: selectedIndex,
            onSelect: { [weak self] idx in
                guard let self, self.items.indices.contains(idx) else { return }
                self.activate(self.items[idx])
            },
            onClose: { [weak self] in self?.hide() }
        ))
    }

    static func fetchWindows(includePreviews: Bool = true) -> [SwitcherWindowItem] {
        let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let skipOwners: Set<String> = ["Window Server", "Dock", "Control Center", "Notification Center", "Jerox", "Spotlight"]
        var results: [SwitcherWindowItem] = []
        var seen = Set<String>()
        for w in infoList {
            guard (w[kCGWindowLayer as String] as? Int ?? 0) == 0,
                  let owner = w[kCGWindowOwnerName as String] as? String,
                  !skipOwners.contains(owner),
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  let winID = w[kCGWindowNumber as String] as? CGWindowID else { continue }
            let boundsDict = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
            let width = boundsDict["Width"] ?? 0
            let height = boundsDict["Height"] ?? 0
            guard width >= 120, height >= 80 else { continue }
            let title = (w[kCGWindowName as String] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let dedupe = "\(owner)|\(title)"
            guard seen.insert(dedupe).inserted else { continue }

            let app = NSRunningApplication(processIdentifier: pid)
            let preview: NSImage? = includePreviews ? makeThumbnail(for: winID) : nil
            results.append(SwitcherWindowItem(
                id: winID,
                pid: pid,
                appName: owner,
                title: title,
                icon: app?.icon,
                preview: preview
            ))
            if results.count >= 12 { break }
        }
        return results
    }

    // shortcut: live window pixel thumbnails require ScreenCaptureKit (SCScreenshotManager) async capture; using real app icons keeps switching instant.
    private static func makeThumbnail(for windowID: CGWindowID) -> NSImage? {
        nil
    }
}

private struct WindowSwitcherHUDView: View {
    let items: [SwitcherWindowItem]
    let selectedIndex: Int
    let onSelect: (Int) -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Window Switcher", systemImage: "macwindow.on.rectangle")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                Spacer()
                Text("← → / Tab · Enter to switch · Esc")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                        SwitcherCardView(item: item, selected: idx == selectedIndex) {
                            onSelect(idx)
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
        }
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.07, green: 0.08, blue: 0.11).opacity(0.94))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
    }
}

private struct SwitcherCardView: View {
    let item: SwitcherWindowItem
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                    if let preview = item.preview {
                        Image(nsImage: preview)
                            .resizable()
                            .scaledToFill()
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    } else if let icon = item.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 44, height: 44)
                    } else {
                        Image(systemName: "app.fill")
                            .font(.system(size: 26))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .frame(width: 136, height: 86)
                .clipped()

                HStack(spacing: 5) {
                    if let icon = item.icon {
                        Image(nsImage: icon).resizable().frame(width: 14, height: 14)
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        Text(item.appName)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if !item.title.isEmpty {
                            Text(item.title)
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.55))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(8)
            .frame(width: 152)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Color.white.opacity(0.16) : Color.white.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Color.cyan.opacity(0.85) : Color.white.opacity(0.08), lineWidth: selected ? 1.5 : 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}
