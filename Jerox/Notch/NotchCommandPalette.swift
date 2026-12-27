import AppKit
import SwiftUI

final class NotchCommandPaletteController {
    static let shared = NotchCommandPaletteController()

    private var panel: NSPanel?

    func toggle() {
        if let panel, panel.isVisible {
            panel.orderOut(nil)
            return
        }
        show()
    }

    func show() {
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 560, height: 380),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.contentView = NSHostingView(rootView: NotchCommandPaletteView { [weak p] in
                p?.orderOut(nil)
            })
            panel = p
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]
        let sf = screen.visibleFrame
        let x = sf.midX - 280
        let y = sf.midY + 40
        panel?.setFrameOrigin(NSPoint(x: x, y: y))
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }
}

private struct PaletteEntry: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
}

struct NotchCommandPaletteView: View {
    var onClose: () -> Void
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    private var allEntries: [PaletteEntry] {
        var list: [PaletteEntry] = []

        // Quick Actions
        list.append(PaletteEntry(id: "qa-water", title: "Show water reminder", subtitle: "Wellness", symbol: "drop.fill") {
            AppDelegate.shared?.notch.previewWaterReminder()
        })
        list.append(PaletteEntry(id: "qa-mute", title: "Mute or unmute", subtitle: "Sound", symbol: "speaker.slash.fill") {
            _ = SystemAudioControl.toggleMute()
        })
        list.append(PaletteEntry(id: "qa-awake", title: "Keep Mac awake on or off", subtitle: "System", symbol: "cup.and.saucer.fill") {
            KeepAwakeService.shared.toggle()
        })
        list.append(PaletteEntry(id: "qa-menubar", title: "Hide or show menu bar icons", subtitle: "System", symbol: "chevron.left.to.line") {
            NotchMenuBarHider.shared.setEnabled(true)
            NotchMenuBarHider.shared.toggle()
        })
        list.append(PaletteEntry(id: "qa-gallery", title: "Choose widgets", subtitle: "Jerox tab", symbol: "square.grid.2x2") {
            if let st = AppDelegate.shared?.notch.state {
                NotchWidgetGalleryController.shared.open(state: st)
            }
        })
        list.append(PaletteEntry(id: "qa-ambient", title: "Ambient screen", subtitle: "Full-screen clock and media", symbol: "moon.stars.fill") {
            if let notch = AppDelegate.shared?.notch {
                NotchAmbientScreenController.shared.toggle(state: notch.state, media: notch.media)
            }
        })
        list.append(PaletteEntry(id: "qa-fullscreen-media", title: "Full-screen player", subtitle: "Media", symbol: "arrow.up.left.and.arrow.down.right") {
            if let notch = AppDelegate.shared?.notch {
                NotchFullscreenPlayerController.shared.toggle(state: notch.state, media: notch.media)
            }
        })

        // Window Snaps
        for pos in WindowSnapPosition.allCases {
            list.append(PaletteEntry(id: "win-\(pos.rawValue)", title: "Snap: \(pos.rawValue)", subtitle: "Window Manager", symbol: pos.symbol) {
                NotchWindowSnapper.snapFrontmost(pos)
            })
        }

        // Notch Tabs
        for tab in NotchTab.allCases {
            list.append(PaletteEntry(id: "tab-\(tab.rawValue)", title: "Notch: \(tab.title)", subtitle: "Switch tab", symbol: tab.symbol) {
                AppDelegate.shared?.notch.open(tab: tab)
            })
        }

        // AI Sessions
        if let sessions = AppDelegate.shared?.notch.state.aiSessions {
            for s in sessions.prefix(6) {
                list.append(PaletteEntry(id: "ai-\(s.id)", title: s.title, subtitle: "\(s.provider.rawValue) · \(s.projectName)", symbol: s.provider.symbol) {
                    AppDelegate.shared?.notch.state.selectedAISessionID = s.id
                    AppDelegate.shared?.notch.open(tab: .ai)
                })
            }
        }

        // Calendar Events
        if let events = AppDelegate.shared?.notch.state.events {
            for ev in events.prefix(5) {
                list.append(PaletteEntry(id: "ev-\(ev.id)", title: ev.title, subtitle: "Calendar Event", symbol: "calendar") {
                    if let url = ev.meetingURL { NSWorkspace.shared.open(url) }
                    else { AppDelegate.shared?.notch.open(tab: .calendar) }
                })
            }
        }

        // Recent Clips
        if let items = AppDelegate.shared?.model.history.items {
            for clip in items.prefix(8) {
                list.append(PaletteEntry(id: "clip-\(clip.id)", title: displayTitle(clip), subtitle: "Clipboard · \(clip.kind.rawValue)", symbol: kindSymbol(clip.kind)) {
                    AppDelegate.shared?.writeClipboard(clip, plain: false)
                    AppDelegate.shared?.showToast("Copied to clipboard", isError: false)
                })
            }
        }

        // All 81 Studio Tools
        for tool in ToolCatalog.all {
            list.append(PaletteEntry(id: "tool-\(tool.id.rawValue)", title: tool.title, subtitle: tool.category.shortTitle, symbol: tool.symbol) {
                AppDelegate.shared?.studioState.category = tool.category
                AppDelegate.shared?.studioState.selectedTool = tool.id
                AppDelegate.shared?.openStudio()
            })
        }

        return list
    }

    private var filtered: [PaletteEntry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(allEntries.prefix(18)) }
        return allEntries.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }.prefix(20).map { $0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                TextField("Search tools, clips, AI sessions, actions…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .focused($searchFocused)
                    .onSubmit {
                        if let first = filtered.first {
                            first.action()
                            onClose()
                        }
                    }
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.4))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            Divider().overlay(Color.white.opacity(0.10))

            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(filtered) { item in
                        Button {
                            item.action()
                            onClose()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.75))
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.94))
                                        .lineLimit(1)
                                    Text(item.subtitle)
                                        .font(.system(size: 10))
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(8)
            }
        }
        .frame(width: 560, height: 380)
        .background(Color(red: 0.07, green: 0.075, blue: 0.095).opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8))
        .preferredColorScheme(.dark)
        .onAppear {
            searchFocused = true
            #if JEROX_HARNESS
            query = NotchHarness.page
            #endif
        }
        .onExitCommand { onClose() }
    }
}
