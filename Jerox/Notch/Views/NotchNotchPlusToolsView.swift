import AppKit
import AVFoundation
import CoreGraphics
import Foundation
import Observation
import SwiftUI

// MARK: - Offline Ambient Soundscape Synthesizer (AVAudioEngine, zero bundled MP3s)

@Observable
final class AmbientSoundMixer {
    static let shared = AmbientSoundMixer()

    var rainLevel: Double = 0 { didSet { updateVolumes() } }
    var oceanLevel: Double = 0 { didSet { updateVolumes() } }
    var brownLevel: Double = 0 { didSet { updateVolumes() } }
    var sleepMinutes: Int = 0

    private var engine: AVAudioEngine?
    private var rainNode: AVAudioPlayerNode?
    private var oceanNode: AVAudioPlayerNode?
    private var brownNode: AVAudioPlayerNode?
    private var sleepTimer: Timer?

    private init() {}

    func togglePreset(_ name: String) {
        switch name {
        case "rain": rainLevel = rainLevel > 0 ? 0 : 0.45
        case "ocean": oceanLevel = oceanLevel > 0 ? 0 : 0.45
        case "brown": brownLevel = brownLevel > 0 ? 0 : 0.45
        default: break
        }
    }

    func stopAll() {
        rainLevel = 0; oceanLevel = 0; brownLevel = 0
        sleepTimer?.invalidate(); sleepTimer = nil
        sleepMinutes = 0
        engine?.stop()
    }

    func startSleepTimer(minutes: Int) {
        sleepTimer?.invalidate()
        sleepMinutes = minutes
        guard minutes > 0 else { return }
        sleepTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60), repeats: false) { [weak self] _ in
            self?.stopAll()
        }
    }

    private func ensureEngine() {
        guard engine == nil else { return }
        let eng = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!

        let r = AVAudioPlayerNode()
        let o = AVAudioPlayerNode()
        let b = AVAudioPlayerNode()
        eng.attach(r); eng.attach(o); eng.attach(b)
        eng.connect(r, to: eng.mainMixerNode, format: format)
        eng.connect(o, to: eng.mainMixerNode, format: format)
        eng.connect(b, to: eng.mainMixerNode, format: format)

        if let buf = makeNoiseBuffer(format: format, mode: 0) { r.scheduleBuffer(buf, at: nil, options: .loops) }
        if let buf = makeNoiseBuffer(format: format, mode: 1) { o.scheduleBuffer(buf, at: nil, options: .loops) }
        if let buf = makeNoiseBuffer(format: format, mode: 2) { b.scheduleBuffer(buf, at: nil, options: .loops) }

        engine = eng
        rainNode = r; oceanNode = o; brownNode = b
    }

    private func updateVolumes() {
        let anyOn = rainLevel > 0.01 || oceanLevel > 0.01 || brownLevel > 0.01
        if anyOn {
            ensureEngine()
            if let engine, !engine.isRunning { try? engine.start() }
            if let r = rainNode, !r.isPlaying { r.play() }
            if let o = oceanNode, !o.isPlaying { o.play() }
            if let b = brownNode, !b.isPlaying { b.play() }
        }
        rainNode?.volume = Float(rainLevel)
        oceanNode?.volume = Float(oceanLevel)
        brownNode?.volume = Float(brownLevel)
        if !anyOn { engine?.pause() }
    }

    private func makeNoiseBuffer(format: AVAudioFormat, mode: Int) -> AVAudioPCMBuffer? {
        let count = AVAudioFrameCount(44100 * 4)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count),
              let ch = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = count
        var last: Float = 0
        var lfo: Float = 0
        for i in 0..<Int(count) {
            let white = Float.random(in: -1...1)
            switch mode {
            case 0: // Rain (soft filtered white)
                last = last * 0.72 + white * 0.28
                ch[i] = last * 0.55
            case 1: // Ocean (slow breathing brown noise)
                lfo += 0.00018
                let wave = 0.45 + 0.55 * sin(lfo)
                last = (last + 0.03 * white) / 1.03
                ch[i] = last * 1.4 * wave
            default: // Brown focus hum
                last = (last + 0.02 * white) / 1.02
                ch[i] = last * 1.8
            }
        }
        return buf
    }
}

// MARK: - Unified Notch+ Extras View (Ambient, Calculator, Teleprompter, Session/Week/Windows)

struct NotchNotchPlusToolsView: View {
    var onFocusTextField: () -> Void

    enum SubTool: String, CaseIterable, Identifiable {
        case ambient = "Ambient"
        case calc = "Calc"
        case prompter = "Prompter"
        case shell = "Shell"
        case session = "Session"
        var id: String { rawValue }
    }

    @State private var active: SubTool = .ambient
    @Bindable private var mixer = AmbientSoundMixer.shared

    // Calculator
    @State private var calcExpr = ""
    @State private var calcResult = "0"

    // Teleprompter
    @State private var script = "Hey everyone, welcome back! Today we are showcasing Jerox — the native MacBook Notch workspace."
    @State private var promptPlaying = false
    @State private var promptSpeed: Double = 24
    @State private var promptFontSize: Double = 16
    @State private var promptMirror = false
    @State private var promptOffset: CGFloat = 0
    @State private var promptTimer: Timer?
    @FocusState private var promptFocused: Bool

    // Shell runner
    @State private var shellCmd = "date && uptime"
    @State private var shellOutput = ""
    @State private var shellRunning = false
    @State private var shellProcess: Process?

    // Session (Pandan-style) + Week Number + Open Windows (DockDoor-style)
    @State private var sessionStart = Date()
    @State private var openWindows: [(app: String, title: String, pid: pid_t)] = []

    var body: some View {
        VStack(spacing: 10) {
            Picker("", selection: $active) {
                ForEach(SubTool.allCases) { t in Text(t.rawValue).tag(t) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 400)

            Group {
                switch active {
                case .ambient: ambientView
                case .calc: calcView
                case .prompter: prompterView
                case .shell: shellView
                case .session: sessionView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onDisappear { stopPrompter() }
        .onChange(of: active) { _, next in
            if next == .session { loadOpenWindows() }
            if next != .prompter { stopPrompter() }
        }
    }

    // MARK: - Ambient Mixer

    private var ambientView: some View {
        HStack(spacing: 14) {
            soundSlider("Rain", icon: "cloud.rain.fill", tint: .cyan, value: $mixer.rainLevel)
            soundSlider("Ocean", icon: "water.waves", tint: .blue, value: $mixer.oceanLevel)
            soundSlider("Focus", icon: "waveform", tint: .orange, value: $mixer.brownLevel)
            VStack(spacing: 6) {
                Text("Sleep")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                HStack(spacing: 4) {
                    ForEach([15, 30, 60], id: \.self) { m in
                        Button("\(m)m") { mixer.startSleepTimer(minutes: m) }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(mixer.sleepMinutes == m ? .black : .white.opacity(0.8))
                            .padding(.horizontal, 7).padding(.vertical, 4)
                            .background(mixer.sleepMinutes == m ? Color.cyan : Color.white.opacity(0.09), in: Capsule())
                    }
                }
                Button("Stop All") { mixer.stopAll() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.red.opacity(0.85))
            }
            .padding(10)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func soundSlider(_ title: String, icon: String, tint: Color, value: Binding<Double>) -> some View {
        VStack(spacing: 6) {
            Button {
                value.wrappedValue = value.wrappedValue > 0.01 ? 0 : 0.45
                NotchSharePicker.performHaptic()
            } label: {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(value.wrappedValue > 0.01 ? tint : .white.opacity(0.4))
                    .frame(width: 34, height: 34)
                    .background((value.wrappedValue > 0.01 ? tint : Color.white).opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
            Slider(value: value, in: 0...1).frame(width: 84)
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Calculator

    private var calcView: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("e.g. (240 * 1.18) / 12", text: $calcExpr)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onTapGesture { onFocusTextField() }
                    .onChange(of: calcExpr) { _, _ in evaluate() }
                    .onSubmit { evaluate() }

                Text("= \(calcResult)")
                    .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.cyan)
                    .frame(minWidth: 96, alignment: .trailing)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(calcResult, forType: .string)
                    AppDelegate.shared?.showToast("Copied \(calcResult)", isError: false)
                } label: {
                    Image(systemName: "doc.on.doc").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.75))
            }

            HStack(spacing: 6) {
                ForEach(["7", "8", "9", "/", "4", "5", "6", "*", "1", "2", "3", "-", "0", ".", "+"], id: \.self) { k in
                    Button(k) { calcExpr.append(k) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 28, height: 26)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Button("C") { calcExpr = ""; calcResult = "0" }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.red)
                    .frame(width: 28, height: 26)
                    .background(Color.red.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
        }
        .padding(.horizontal, 8)
    }

    private func evaluate() {
        let cleaned = calcExpr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { calcResult = "0"; return }
        let safe = cleaned.filter { "0123456789+-*/(). ".contains($0) }
        guard !safe.isEmpty else { return }
        let expr = NSExpression(format: safe)
        if let num = expr.expressionValue(with: nil, context: nil) as? NSNumber {
            let v = num.doubleValue
            calcResult = v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int64(v)) : String(format: "%.4g", v)
        }
    }

    // MARK: - Teleprompter

    private var prompterView: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    promptPlaying.toggle()
                    if promptPlaying { startPrompter() } else { stopPrompter() }
                } label: {
                    Label(promptPlaying ? "Pause" : "Scroll", systemImage: promptPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Color.cyan, in: Capsule())
                }
                .buttonStyle(.plain)
                Button("Reset") { promptOffset = 0 }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.white.opacity(0.65))
                Slider(value: $promptSpeed, in: 10...60).frame(width: 90)
                Text("\(Int(promptSpeed)) pt/s")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
                Button(promptMirror ? "Mirror ON" : "Mirror") { promptMirror.toggle() }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(promptMirror ? .cyan : .white.opacity(0.6))
                Button("-") { promptFontSize = max(12, promptFontSize - 2) }.buttonStyle(.plain).font(.system(size: 11, weight: .bold))
                Text("\(Int(promptFontSize))").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                Button("+") { promptFontSize = min(26, promptFontSize + 2) }.buttonStyle(.plain).font(.system(size: 11, weight: .bold))
                Spacer()
            }

            ZStack {
                if promptPlaying {
                    GeometryReader { _ in
                        Text(script)
                            .font(.system(size: promptFontSize, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.94))
                            .multilineTextAlignment(.center)
                            .scaleEffect(x: promptMirror ? -1 : 1, y: 1)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 20)
                            .offset(y: 40 - promptOffset)
                    }
                    .clipped()
                } else {
                    TextEditor(text: $script)
                        .font(.system(size: 12))
                        .scrollContentBackground(.hidden)
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(6)
                        .focused($promptFocused)
                        .onTapGesture {
                            onFocusTextField()
                            promptFocused = true
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private func startPrompter() {
        stopPrompter()
        promptPlaying = true
        promptTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { _ in
            promptOffset += CGFloat(promptSpeed / 30.0)
        }
    }

    private func stopPrompter() {
        promptTimer?.invalidate()
        promptTimer = nil
        promptPlaying = false
    }

    // MARK: - Quick Shell Runner

    private var shellView: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text("$")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.cyan)
                TextField("command...", text: $shellCmd)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .onTapGesture { onFocusTextField() }
                    .onSubmit { runShell() }
                if shellRunning {
                    Button("Stop") {
                        shellProcess?.terminate()
                        shellProcess = nil
                        shellRunning = false
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.red.opacity(0.85), in: Capsule())
                } else {
                    Button("Run") { runShell() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.cyan, in: Capsule())
                }
                Button("Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(shellOutput, forType: .string)
                }
                .buttonStyle(.plain)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.65))
            }
            ScrollView(.vertical, showsIndicators: false) {
                Text(shellOutput.isEmpty ? "Run a quick shell command below the notch." : shellOutput)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(shellOutput.isEmpty ? .white.opacity(0.4) : .white.opacity(0.88))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private func runShell() {
        let cmd = shellCmd.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty, !shellRunning else { return }
        shellRunning = true
        shellOutput = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            let pipe = Pipe()
            p.executableURL = URL(fileURLWithPath: "/bin/zsh")
            p.arguments = ["-lc", cmd]
            p.standardOutput = pipe
            p.standardError = pipe
            do {
                DispatchQueue.main.async { shellProcess = p }
                try p.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                let out = String(data: data, encoding: .utf8) ?? ""
                DispatchQueue.main.async {
                    shellProcess = nil
                    shellOutput = out.trimmingCharacters(in: .newlines)
                    shellRunning = false
                }
            } catch {
                DispatchQueue.main.async {
                    shellProcess = nil
                    shellOutput = error.localizedDescription
                    shellRunning = false
                }
            }
        }
    }

    // MARK: - Active Session (Pandan), Week Number & Open Windows (DockDoor-lite)

    private var sessionView: some View {
        TimelineView(.periodic(from: .now, by: 60)) { ctx in
            let activeMins = max(1, Int(ctx.date.timeIntervalSince(sessionStart) / 60))
            let week = Calendar.current.component(.weekOfYear, from: ctx.date)
            HStack(spacing: 12) {
                VStack(spacing: 4) {
                    Image(systemName: "clock.badge.checkmark.fill").font(.system(size: 16)).foregroundStyle(.green)
                    Text("\(activeMins)m").font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                    Text("Active Session").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                }
                .frame(width: 100, height: 84)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(spacing: 4) {
                    Image(systemName: "calendar").font(.system(size: 16)).foregroundStyle(.orange)
                    Text("W\(week)").font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                    Text("Week Number").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
                }
                .frame(width: 100, height: 84)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text("Open Windows").font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Button {
                            JeroxWindowSwitcher.shared.toggle()
                        } label: {
                            Label("Switcher", systemImage: "macwindow.on.rectangle")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(.cyan)
                        }
                        .buttonStyle(.plain)
                        Button { loadOpenWindows() } label: { Image(systemName: "arrow.clockwise").font(.system(size: 9.5)) }.buttonStyle(.plain)
                    }
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(Array(openWindows.prefix(6).enumerated()), id: \.offset) { _, w in
                                Button {
                                    NSRunningApplication(processIdentifier: w.pid)?.activate(options: [.activateAllWindows])
                                } label: {
                                    HStack(spacing: 5) {
                                        if let icon = NSRunningApplication(processIdentifier: w.pid)?.icon {
                                            Image(nsImage: icon).resizable().frame(width: 12, height: 12)
                                        }
                                        Text("\(w.app)\(w.title.isEmpty ? "" : " — \(w.title)")")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.white.opacity(0.84))
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: 84, alignment: .leading)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func loadOpenWindows() {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var found: [(String, String, pid_t)] = []
        var seen = Set<String>()
        for w in list {
            guard (w[kCGWindowLayer as String] as? Int ?? 0) == 0,
                  let owner = w[kCGWindowOwnerName as String] as? String,
                  let pid = w[kCGWindowOwnerPID as String] as? pid_t,
                  owner != "Window Server", owner != "Jerox" else { continue }
            let title = (w[kCGWindowName as String] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let key = "\(owner)|\(title)"
            if seen.insert(key).inserted {
                found.append((owner, title, pid))
            }
        }
        openWindows = found
    }
}
