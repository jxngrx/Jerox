import AVFoundation
import AppKit
import ApplicationServices
import CoreGraphics
import EventKit
import Speech
import SwiftUI

struct PermissionItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let color: Color
    let granted: Bool
    let isManualSetting: Bool
}

@Observable
final class PermissionsChecker: NSObject, NSWindowDelegate {
    static let shared = PermissionsChecker()

    var axGranted = false
    var micGranted = false
    var speechGranted = false
    var screenGranted = false
    var cameraGranted = false
    var calendarGranted = false
    var remindersGranted = false

    private var window: NSWindow?
    private var eventStore = EKEventStore()

    func refreshAll() {
        axGranted = AXIsProcessTrusted()
        micGranted = (AVAudioApplication.shared.recordPermission == .granted)
        speechGranted = (SFSpeechRecognizer.authorizationStatus() == .authorized)
        screenGranted = CGPreflightScreenCaptureAccess()
        cameraGranted = (AVCaptureDevice.authorizationStatus(for: .video) == .authorized)
        let calStatus = EKEventStore.authorizationStatus(for: .event)
        calendarGranted = (calStatus == .fullAccess)
        remindersGranted = EKEventStore.authorizationStatus(for: .reminder) == .fullAccess
    }

    var allRequiredGranted: Bool {
        axGranted && micGranted && screenGranted
    }

    /// Called on startup: only auto-opens if core permissions are missing AND user hasn't dismissed it.
    func checkOnStartup() {
        refreshAll()
        if UserDefaults.standard.bool(forKey: "suppressPermissionsOnLaunch") { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            guard let self else { return }
            if !self.allRequiredGranted {
                self.open()
            }
        }
    }

    func open() {
        refreshAll()
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        let host = NSHostingView(rootView: PermissionsWindowView(checker: self, onDone: { [weak self] in
            self?.window?.close()
        }))
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 520),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.title = "Jerox Permissions"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isMovableByWindowBackground = true
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(red: 0.032, green: 0.036, blue: 0.048, alpha: 1)
        w.contentView = host
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.center()
        window = w
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        if let del = AppDelegate.shared {
            let anyVisible = [del.settingsWindow, del.onboardingWindow, del.studioWindow].contains { $0?.isVisible == true }
            if !anyVisible { NSApp.setActivationPolicy(.accessory) }
        }
    }

    func requestAllMissing() {
        if !axGranted { requestAX() }
        if !micGranted { requestMic() }
        if !speechGranted { requestSpeech() }
        if !screenGranted { requestScreen() }
        if !cameraGranted { requestCamera() }
        if !calendarGranted { requestCalendar() }
        if !remindersGranted { requestReminders() }
    }

    func requestAX() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if !AXIsProcessTrustedWithOptions([key: true] as CFDictionary) {
            openPrivacyPane("Privacy_Accessibility")
        }
        refreshAll()
    }

    func requestMic() {
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                if !granted { self?.openPrivacyPane("Privacy_Microphone") }
                self?.refreshAll()
            }
        }
    }

    func requestSpeech() {
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                if status != .authorized { self?.openPrivacyPane("Privacy_SpeechRecognition") }
                self?.refreshAll()
            }
        }
    }

    func requestScreen() {
        if !CGRequestScreenCaptureAccess() {
            openPrivacyPane("Privacy_ScreenCapture")
        }
        refreshAll()
    }

    func requestCamera() {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] _ in
                DispatchQueue.main.async { self?.refreshAll() }
            }
        } else if status != .authorized {
            openPrivacyPane("Privacy_Camera")
        }
    }

    func requestCalendar() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status == .notDetermined {
            eventStore.requestFullAccessToEvents { [weak self] _, _ in
                DispatchQueue.main.async { self?.refreshAll() }
            }
        } else if status != .fullAccess {
            openPrivacyPane("Privacy_Calendars")
        }
    }

    func requestReminders() { AppDelegate.shared?.notch.reminders.requestAccess() }

    func openPrivacyPane(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct PermissionsWindowView: View {
    @Bindable var checker: PermissionsChecker
    var onDone: () -> Void
    private let timer = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            StudioAmbientBackground()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    CategoryBadge(symbol: "checkmark.shield.fill", color: checker.allRequiredGranted ? .green : JeroxInk.accent, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(checker.allRequiredGranted ? "All Permissions Ready" : "Permissions Needed")
                            .font(.system(size: 20, weight: .bold))
                        Text(checker.allRequiredGranted ? "Every Jerox tool and Notch feature is active." : "Allow the items below so paste-back, dictation, OCR & Mirror work.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.top, 20)

                ScrollView {
                    VStack(spacing: 8) {
                        permRow("Accessibility", "Paste-back, rephrase & browser media keys", "hand.raised.fill", .blue, checker.axGranted) { checker.requestAX() }
                        permRow("Microphone", "Dictation & Whisper speech recording", "mic.fill", .purple, checker.micGranted) { checker.requestMic() }
                        permRow("Speech Recognition", "Live Apple Speech dictation", "waveform", .indigo, checker.speechGranted) { checker.requestSpeech() }
                        permRow("Screen Recording", "Read screen text (OCR) & screenshots", "rectangle.dashed.badge.record", .cyan, checker.screenGranted) { checker.requestScreen() }
                        permRow("Camera", "Mirror & Face ID", "video.fill", .green, checker.cameraGranted) { checker.requestCamera() }
                        permRow("Calendar", "Notch schedule & meeting join links", "calendar", .orange, checker.calendarGranted) { checker.requestCalendar() }
                        permRow("Reminders", "Your Apple Reminders in the notch to-do list", "checklist", .pink, checker.remindersGranted) { checker.requestReminders() }
                    }
                }

                HStack {
                    if !checker.allRequiredGranted {
                        Button("Request All Missing") { checker.requestAllMissing() }
                            .buttonStyle(PrimaryGlassButtonStyle())
                    }
                    Button("Don't show on launch") {
                        UserDefaults.standard.set(true, forKey: "suppressPermissionsOnLaunch")
                        onDone()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    Spacer()
                    Button("Done") { onDone() }
                        .buttonStyle(.bordered)
                }
            }
            .padding(22)
        }
        .frame(width: 520, height: 520)
        .preferredColorScheme(.dark)
        .onAppear { checker.refreshAll() }
        .onReceive(timer) { _ in checker.refreshAll() }
    }

    private func permRow(_ title: String, _ detail: String, _ symbol: String, _ color: Color, _ ok: Bool, buttonTitle: String = "Allow", action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            CategoryBadge(symbol: symbol, color: ok ? .green : color, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if ok {
                Label("Ready", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.green)
            } else {
                Button(buttonTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(JeroxInk.accent)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .glassCard(radius: 12, padded: false)
    }
}

/// Embedded Permissions Panel for the Settings → Permissions tab.
struct EmbeddedPermissionsPanel: View {
    @Bindable var checker = PermissionsChecker.shared
    private let timer = Timer.publish(every: 1.4, on: .main, in: .common).autoconnect()
    @AppStorage("suppressPermissionsOnLaunch") private var suppressOnLaunch = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(checker.allRequiredGranted ? "Jerox has the access it needs." : "Some features still need your permission.")
                    .font(.system(size: 12.5))
                    .foregroundStyle(checker.allRequiredGranted ? .green : .orange)
                Spacer()
                if !checker.allRequiredGranted {
                    Button("Allow all…") { checker.requestAllMissing() }
                        .buttonStyle(PrimaryGlassButtonStyle(color: JeroxInk.emerald))
                }
            }
            .glassCard(radius: 12)

            VStack(spacing: 8) {
                row("Accessibility", "Paste, rephrase, media keys, Mac notifications and Face ID", "hand.raised.fill", JeroxInk.accent, checker.axGranted) { checker.requestAX() }
                row("Microphone", "Dictation", "mic.fill", JeroxInk.violet, checker.micGranted) { checker.requestMic() }
                row("Speech recognition", "Live text while you dictate", "waveform", .indigo, checker.speechGranted) { checker.requestSpeech() }
                row("Screen recording", "Read text on screen and take screenshots", "rectangle.dashed.badge.record", JeroxInk.cyan, checker.screenGranted) { checker.requestScreen() }
                row("Camera", "Mirror and Face ID", "video.fill", JeroxInk.emerald, checker.cameraGranted) { checker.requestCamera() }
                row("Calendar", "Events and meeting links in the notch", "calendar", JeroxInk.amber, checker.calendarGranted) { checker.requestCalendar() }
                row("Reminders", "Your Apple Reminders in the to-do list", "checklist", JeroxInk.magenta, checker.remindersGranted) { checker.requestReminders() }
            }

            Toggle("Do not show this when Jerox starts", isOn: $suppressOnLaunch)
                .font(.system(size: 12.5))
                .padding(.top, 4)
        }
        .onAppear { checker.refreshAll() }
        .onReceive(timer) { _ in checker.refreshAll() }
    }

    private func row(_ title: String, _ detail: String, _ symbol: String, _ color: Color, _ ok: Bool, buttonTitle: String = "Allow", action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            CategoryBadge(symbol: symbol, color: ok ? JeroxInk.emerald : color, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            if ok {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(JeroxInk.emerald)
            } else {
                Button(buttonTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(color)
                    .controlSize(.small)
            }
        }
        .padding(10)
        .glassCard(radius: 12, padded: false)
    }
}
