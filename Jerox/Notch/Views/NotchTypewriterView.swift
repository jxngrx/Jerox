import AppKit
import SwiftUI

struct TypewriterSheet: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var title: String
    var body: String
}

/// Reference-inspired Typewriter quick notes view:
/// multi-sheet switcher, 3 paper/ink dots, character counter, subtle key-click sound toggle,
/// glowing spotlight beam tracking the cursor, and sliding frosted metallic carriage bar.
struct NotchTypewriterView: View {
    var onFocusTextField: () -> Void

    private static let storeKey = "jeroxTypewriterSheetsV1"
    private static let maxChars = 3000

    @State private var sheets: [TypewriterSheet] = Self.loadSheets()
    @State private var activeID: UUID = Self.loadSheets().first?.id ?? UUID()
    @State private var themeIndex: Int = 2 // 0 white, 1 cream, 2 obsidian
    @State private var soundOn: Bool = true
    @FocusState private var editorFocused: Bool

    private let accent = Color(red: 0.36, green: 0.48, blue: 1.0)

    private var activeIndex: Int {
        sheets.firstIndex(where: { $0.id == activeID }) ?? 0
    }

    private var activeText: String {
        get { sheets.indices.contains(activeIndex) ? sheets[activeIndex].body : "" }
        nonmutating set {
            guard sheets.indices.contains(activeIndex) else { return }
            let clamped = String(newValue.prefix(Self.maxChars))
            if clamped != sheets[activeIndex].body {
                let grew = clamped.count > sheets[activeIndex].body.count
                sheets[activeIndex].body = clamped
                Self.saveSheets(sheets)
                if grew && soundOn { playKeyClick(isReturn: clamped.last == "\n") }
            }
        }
    }

    private var textBinding: Binding<String> {
        Binding(
            get: { sheets.indices.contains(activeIndex) ? sheets[activeIndex].body : "" },
            set: { newValue in
                guard sheets.indices.contains(activeIndex) else { return }
                let old = sheets[activeIndex].body
                let clamped = String(newValue.prefix(Self.maxChars))
                guard clamped != old else { return }
                sheets[activeIndex].body = clamped
                Self.saveSheets(sheets)
                if clamped.count > old.count && soundOn {
                    playKeyClick(isReturn: clamped.last == "\n")
                }
            }
        )
    }

    /// Approximate horizontal carriage progress (0...1) from the length of the current line.
    private var carriageProgress: CGFloat {
        let lastLine = activeText.split(separator: "\n", omittingEmptySubsequences: false).last.map(String.init) ?? ""
        return min(1.0, max(0.0, CGFloat(lastLine.count) / 62.0))
    }

    private var paperBG: Color {
        switch themeIndex {
        case 0: Color(red: 0.96, green: 0.96, blue: 0.95)
        case 1: Color(red: 0.95, green: 0.90, blue: 0.78)
        default: Color(red: 0.055, green: 0.06, blue: 0.08)
        }
    }

    private var inkColor: Color {
        themeIndex == 2 ? .white.opacity(0.92) : Color.black.opacity(0.88)
    }

    private var mutedInk: Color {
        themeIndex == 2 ? .white.opacity(0.45) : Color.black.opacity(0.45)
    }

    var body: some View {
        VStack(spacing: 8) {
            // Top bar: Sheets menu + theme dots + counter + audio/copy/clear
            HStack(spacing: 10) {
                Menu {
                    ForEach(sheets) { sheet in
                        Button {
                            activeID = sheet.id
                        } label: {
                            HStack {
                                Text(sheet.title)
                                if sheet.id == activeID { Image(systemName: "checkmark") }
                            }
                        }
                    }
                    Divider()
                    Button("New Sheet") { addSheet() }
                    if sheets.count > 1 {
                        Button("Delete Current", role: .destructive) { deleteActiveSheet() }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 10, weight: .semibold))
                        Text("Sheets")
                            .font(.system(size: 11, weight: .semibold))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(accent)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                // Paper theme dots (white, cream, obsidian)
                HStack(spacing: 6) {
                    themeDot(0, fill: Color(white: 0.95))
                    themeDot(1, fill: Color(red: 0.93, green: 0.85, blue: 0.66))
                    themeDot(2, fill: Color(red: 0.14, green: 0.15, blue: 0.19))
                }

                Spacer()

                Text("\(activeText.count) / 3,000")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced).monospacedDigit())
                    .foregroundStyle(accent)

                Button { soundOn.toggle() } label: {
                    Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(soundOn ? 0.82 : 0.35))
                }
                .buttonStyle(.plain)
                .help("Toggle typewriter sound")

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(activeText, forType: .string)
                    AppDelegate.shared?.showToast("Note copied", isError: false)
                    NotchSharePicker.performHaptic()
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
                .help("Copy note")

                Button {
                    guard sheets.indices.contains(activeIndex) else { return }
                    sheets[activeIndex].body = ""
                    Self.saveSheets(sheets)
                    NotchSharePicker.performHaptic()
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.white.opacity(0.45))
                }
                .buttonStyle(.plain)
                .help("Clear note")
            }
            .padding(.horizontal, 4)

            // Typing surface with spotlight beam & sliding metallic carriage bar
            GeometryReader { geo in
                let railW = max(80, geo.size.width - 76)
                let carriageX = 38 + railW * carriageProgress

                ZStack(alignment: .bottom) {
                    paperBG

                    // Soft spotlight cone shining upward from the carriage head
                    if themeIndex == 2 {
                        Path { p in
                            p.move(to: CGPoint(x: carriageX - 18, y: geo.size.height - 20))
                            p.addLine(to: CGPoint(x: carriageX - 110, y: 0))
                            p.addLine(to: CGPoint(x: carriageX + 110, y: 0))
                            p.addLine(to: CGPoint(x: carriageX + 18, y: geo.size.height - 20))
                            p.closeSubpath()
                        }
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.18), Color.white.opacity(0.03), .clear],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .allowsHitTesting(false)
                        .animation(.spring(response: 0.22, dampingFraction: 0.82), value: carriageProgress)
                    }

                    // Monospace quick-note editor
                    ZStack(alignment: .topLeading) {
                        if activeText.isEmpty {
                            Text("Start typing a quick note…")
                                .font(.system(size: 12.5, design: .monospaced))
                                .foregroundStyle(mutedInk)
                                .padding(.horizontal, 18)
                                .padding(.top, 14)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: textBinding)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundStyle(inkColor)
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .padding(.horizontal, 14)
                            .padding(.top, 10)
                            .padding(.bottom, 34)
                            .focused($editorFocused)
                            .onTapGesture {
                                onFocusTextField()
                                editorFocused = true
                            }
                    }

                    // Horizontal rail + sliding frosted metallic carriage pill with T-hammer
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(themeIndex == 2 ? Color.white.opacity(0.14) : Color.black.opacity(0.14))
                            .frame(height: 2)
                            .padding(.horizontal, 16)

                        VStack(spacing: 0) {
                            // Tiny T-hammer indicator
                            VStack(spacing: 0) {
                                Rectangle().fill(themeIndex == 2 ? .white.opacity(0.55) : .black.opacity(0.55)).frame(width: 10, height: 2)
                                Rectangle().fill(themeIndex == 2 ? .white.opacity(0.45) : .black.opacity(0.45)).frame(width: 2, height: 9)
                            }
                            // Frosted metallic carriage pill with 4 tiny indicator dots
                            HStack(spacing: 4) {
                                Circle().fill(Color.orange.opacity(0.9)).frame(width: 3.5, height: 3.5)
                                Circle().fill(Color.yellow.opacity(0.8)).frame(width: 3.5, height: 3.5)
                                Circle().fill(Color.white.opacity(0.65)).frame(width: 3.5, height: 3.5)
                                Circle().fill(accent.opacity(0.9)).frame(width: 3.5, height: 3.5)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(
                                LinearGradient(
                                    colors: [Color(white: 0.72), Color(white: 0.44)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                in: Capsule()
                            )
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.45), lineWidth: 0.6))
                            .shadow(color: Color.white.opacity(themeIndex == 2 ? 0.25 : 0), radius: 8, y: -2)
                        }
                        .position(x: carriageX, y: 12)
                        .animation(.spring(response: 0.20, dampingFraction: 0.80), value: carriageProgress)
                    }
                    .frame(height: 30)
                    .allowsHitTesting(false)
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
            }
        }
        .onAppear {
            if !sheets.contains(where: { $0.id == activeID }) {
                activeID = sheets.first?.id ?? UUID()
            }
        }
    }

    private func themeDot(_ idx: Int, fill: Color) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.16)) { themeIndex = idx }
        } label: {
            Circle()
                .fill(fill)
                .frame(width: 11, height: 11)
                .overlay(Circle().strokeBorder(themeIndex == idx ? accent : Color.white.opacity(0.25), lineWidth: themeIndex == idx ? 1.8 : 0.6))
        }
        .buttonStyle(.plain)
    }

    private func addSheet() {
        let next = TypewriterSheet(title: "Sheet \(sheets.count + 1)", body: "")
        sheets.append(next)
        activeID = next.id
        Self.saveSheets(sheets)
    }

    private func deleteActiveSheet() {
        guard sheets.count > 1 else { return }
        sheets.removeAll { $0.id == activeID }
        activeID = sheets.first!.id
        Self.saveSheets(sheets)
    }

    private func playKeyClick(isReturn: Bool) {
        let name = isReturn ? "Pop" : "Tink"
        if let snd = NSSound(named: NSSound.Name(name)) {
            snd.volume = isReturn ? 0.16 : 0.06
            snd.play()
        }
    }

    private static func loadSheets() -> [TypewriterSheet] {
        if let data = UserDefaults.standard.data(forKey: storeKey),
           let decoded = try? JSONDecoder().decode([TypewriterSheet].self, from: data),
           !decoded.isEmpty {
            return decoded
        }
        return [TypewriterSheet(title: "Quick Note", body: "")]
    }

    private static func saveSheets(_ items: [TypewriterSheet]) {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }
}
