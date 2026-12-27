import AppKit
import CryptoKit
import SwiftUI

/// Features that are downloaded when wanted instead of shipping inside the app.
struct Pack: Identifiable {
    let id: String // a ToolCategory raw value, "finance", or an engine
    let name: String
    let detail: String
    let symbol: String
    let color: Color

    static let all: [Pack] = ToolCategory.allCases.filter { $0 != .home && $0 != .files }.map {
        Pack(id: $0.rawValue, name: $0.shortTitle, detail: "\(ToolCatalog.tools(in: $0).count) tools · \($0.subtitle)", symbol: $0.symbol, color: $0.color)
    } + [
        Pack(id: "finance", name: "Finance", detail: "Stock and crypto prices in the notch", symbol: "chart.line.uptrend.xyaxis", color: .green),
        Pack(id: "whisper", name: "Offline speech", detail: "Runs downloaded speech models", symbol: "waveform", color: .purple),
        Pack(id: "llama", name: "Offline rewriting", detail: "Runs downloaded writing models", symbol: "text.badge.star", color: .indigo),
    ]
}

/// What the server offers. The signature covers this file, and this file holds the hash of every pack.
struct PackCatalog: Codable {
    struct Download: Codable, Equatable {
        var file: String
        var bytes: Int
        var sha256: String
    }
    var interface: Int
    var packs: [String: [String: Download]] // pack id, then processor

    static func read(_ data: Data, signature: Data, key: String) throws -> PackCatalog {
        guard let raw = Data(base64Encoded: key), let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              publicKey.isValidSignature(signature, for: data) else { throw ToolError("The feature list is not signed by Jerox.") }
        return try JSONDecoder().decode(PackCatalog.self, from: data)
    }

    func download(_ id: String) throws -> Download {
        guard interface == packInterface else { throw ToolError("Update Jerox to get this feature.") }
        #if arch(arm64)
        let found = packs[id]?["arm64"]
        #else
        let found = packs[id]?["x86_64"]
        #endif
        guard let found, !found.file.contains("/") else { throw ToolError("This feature is not available for your Mac yet.") }
        return found
    }
}

/// Downloads, checks, loads and removes packs. Main-thread state for the UI.
@Observable
final class PackStore {
    static let shared = PackStore()

    private(set) var installed: Set<String> = []
    private(set) var working: Set<String> = []
    private(set) var errors: [String: String] = [:]
    private(set) var catalog: PackCatalog?
    /// Updated or removed while running: macOS cannot unload code, so the change completes at the next launch.
    private(set) var needsRelaunch: Set<String> = []
    @ObservationIgnored private var loaded: Set<String> = []

    private static let folder = ClipboardHistory.supportURL.appendingPathComponent("Features", isDirectory: true)
    private static func bundleURL(_ id: String) -> URL { folder.appendingPathComponent("\(id).bundle", isDirectory: true) }

    #if DEBUG || JEROX_HARNESS
    /// `make packs` output of this checkout.
    private static let server = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("build/packs", isDirectory: true)
    #else
    private static let server = URL(string: "https://github.com/jxngrx/Jerox/releases/latest/download/")!
    #endif

    init() {
        installed = Set(Pack.all.map(\.id).filter { Self.info($0)?["JeroxPackInterface"] as? Int == packInterface })
    }

    private static func info(_ id: String, at url: URL? = nil) -> [String: Any]? {
        NSDictionary(contentsOf: (url ?? bundleURL(id)).appendingPathComponent("Contents/Info.plist")) as? [String: Any]
    }

    func isInstalled(_ id: String) -> Bool { installed.contains(id) }

    func hasUpdate(_ id: String) -> Bool {
        guard isInstalled(id), !needsRelaunch.contains(id), let offer = try? catalog?.download(id) else { return false }
        return offer.sha256 != UserDefaults.standard.string(forKey: "packHash.\(id)")
    }

    // MARK: Download

    func refreshCatalog() {
        Task {
            let fresh = try? await Self.fetchCatalog()
            await MainActor.run { if let fresh { self.catalog = fresh } }
        }
    }

    func install(_ id: String) {
        guard working.insert(id).inserted else { return }
        errors[id] = nil
        Task {
            var failure: String?
            do {
                let catalog = try await Self.fetchCatalog()
                await MainActor.run { self.catalog = catalog }
                try await Self.fetch(id, catalog.download(id))
            } catch let error as ToolError {
                failure = error.message
            } catch {
                failure = "Could not download. \(error.localizedDescription)"
            }
            await MainActor.run { [failure] in
                self.working.remove(id)
                self.errors[id] = failure
                guard failure == nil else { return }
                if self.loaded.contains(id) { self.needsRelaunch.insert(id) }
                self.installed.insert(id)
            }
        }
    }

    func remove(_ id: String) {
        do {
            try FileManager.default.removeItem(at: Self.bundleURL(id))
        } catch {
            errors[id] = "Could not remove. \(error.localizedDescription)"
            return
        }
        UserDefaults.standard.removeObject(forKey: "packHash.\(id)")
        installed.remove(id)
        errors[id] = nil
    }

    /// Engines used to ship inside the app: fetch the ones a downloaded model needs.
    func restoreEngines() {
        let engine = UserDefaults.standard.string(forKey: "speechEngine")
        if SpeechCatalog.models.contains(where: { $0.id == engine && $0.isDownloaded }), !isInstalled("whisper") { install("whisper") }
        if SpeechCatalog.activeRephrase != nil, !isInstalled("llama") { install("llama") }
    }

    private static func fetchCatalog() async throws -> PackCatalog {
        let data = try await get("packs.json")
        #if DEBUG || JEROX_HARNESS
        return try JSONDecoder().decode(PackCatalog.self, from: data) // our own folder, unsigned
        #else
        let signature = try await get("packs.json.sig")
        let text = String(decoding: signature, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return try PackCatalog.read(data, signature: Data(base64Encoded: text) ?? Data(),
                                    key: Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? "")
        #endif
    }

    private static func get(_ file: String) async throws -> Data {
        var request = URLRequest(url: server.appendingPathComponent(file))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await URLSession.shared.data(for: request)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw ToolError("The server has no features yet (\(status)).") }
        return data
    }

    private static func fetch(_ id: String, _ offer: PackCatalog.Download) async throws {
        let data = try await get(offer.file)
        guard data.count == offer.bytes, SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == offer.sha256 else {
            throw ToolError("The download did not match. Try again.")
        }
        let files = FileManager.default
        let work = folder.appendingPathComponent(".\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        let zip = work.appendingPathComponent("pack.zip")
        try data.write(to: zip)
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, work.path]
        try unzip.run()
        unzip.waitUntilExit()
        let fresh = work.appendingPathComponent("\(id).bundle", isDirectory: true)
        guard unzip.terminationStatus == 0, info(id, at: fresh)?["JeroxPackInterface"] as? Int == packInterface else {
            throw ToolError("The download could not be opened.")
        }
        if files.fileExists(atPath: bundleURL(id).path) { try files.removeItem(at: bundleURL(id)) }
        try files.moveItem(at: fresh, to: bundleURL(id))
        UserDefaults.standard.set(offer.sha256, forKey: "packHash.\(id)")
    }

    // MARK: Load

    /// Loads the pack into the running app. In a release, macOS refuses code that our team did not sign.
    fileprivate func open(_ id: String) -> PackEntry? {
        guard let bundle = Bundle(url: Self.bundleURL(id)), bundle.load() else { return nil }
        loaded.insert(id)
        return (bundle.principalClass as? NSObject.Type)?.init() as? PackEntry
    }

    /// A C function from an engine pack. Safe from any thread.
    static func function<T>(_ name: String, in id: String, as type: T.Type) -> T? {
        guard let handle = dlopen(bundleURL(id).appendingPathComponent("Contents/MacOS/\(id)").path, RTLD_NOW | RTLD_LOCAL),
              let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }

    #if DEBUG
    static func selfCheck() {
        let key = Curve25519.Signing.PrivateKey(), data = Data(#"{"interface":1,"packs":{}}"#.utf8)
        let publicKey = key.publicKey.rawRepresentation.base64EncodedString()
        let signature = try! key.signature(for: data)
        assert((try? PackCatalog.read(data, signature: signature, key: publicKey)) != nil)
        assert((try? PackCatalog.read(data + Data(" ".utf8), signature: signature, key: publicKey)) == nil, "changed list")
        assert((try? PackCatalog.read(data, signature: Data(), key: publicKey)) == nil, "no signature")
        let evil = PackCatalog(interface: packInterface, packs: ["pdf": ["arm64": .init(file: "../x", bytes: 1, sha256: ""), "x86_64": .init(file: "../x", bytes: 1, sha256: "")]])
        assert((try? evil.download("pdf")) == nil, "path")
        assert((try? PackCatalog(interface: packInterface + 1, packs: [:]).download("pdf")) == nil, "newer interface")
    }
    #endif
}

/// A pack's page, or the offer to download it.
struct PackPage: View {
    let id: String
    var tool = ""
    var files: [URL] = []
    var text = ""
    var onTool: (String) -> Void = { _ in }
    /// The pack has taken the files and text.
    var onTaken: () -> Void = {}
    var onFocusTextField: () -> Void = {}

    var body: some View {
        if PackStore.shared.isInstalled(id) {
            PackView(page: self).id(id)
        } else if let pack = Pack.all.first(where: { $0.id == id }) {
            PackOffer(pack: pack)
        }
    }
}

private struct PackOffer: View {
    let pack: Pack
    private var store: PackStore { .shared }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: pack.symbol).font(.system(size: 24)).foregroundStyle(pack.color)
            Text(pack.name).font(.system(size: 15, weight: .semibold))
            Text(store.errors[pack.id] ?? pack.detail)
                .font(.system(size: 12))
                .foregroundStyle(store.errors[pack.id] == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(JeroxInk.danger))
                .multilineTextAlignment(.center)
            PackButton(id: pack.id)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { store.refreshCatalog() }
    }
}

/// Download, update or remove, whichever applies.
struct PackButton: View {
    let id: String
    private var store: PackStore { .shared }

    private var size: String {
        guard let bytes = try? store.catalog?.download(id).bytes else { return "" }
        return " · " + ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var body: some View {
        if store.working.contains(id) {
            ProgressView().controlSize(.small)
        } else if !store.isInstalled(id) {
            Button("Download\(size)") { store.install(id) }.controlSize(.small)
        } else if store.hasUpdate(id) {
            Button("Update\(size)") { store.install(id) }.controlSize(.small)
        } else {
            Button("Remove") { store.remove(id) }.controlSize(.small)
        }
    }
}

private struct PackView: NSViewRepresentable {
    let page: PackPage

    func makeCoordinator() -> Host { Host(page) }

    func makeNSView(context: Context) -> NSView {
        context.coordinator.entry?.makeView(host: context.coordinator)
            ?? NSHostingView(rootView: Text("This feature did not load. Remove it in Settings, then download it again.").foregroundStyle(.secondary))
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.page = page
        context.coordinator.entry?.show(tool: page.tool, files: page.files, text: page.text)
        if !page.files.isEmpty || !page.text.isEmpty { DispatchQueue.main.async(execute: page.onTaken) }
    }

    final class Host: NSObject, PackHost {
        var page: PackPage
        let entry: PackEntry?

        init(_ page: PackPage) {
            self.page = page
            entry = PackStore.shared.open(page.id)
        }

        func toolChanged(_ tool: String) { if tool != page.tool { page.onTool(tool) } }
        func focusTextField() { page.onFocusTextField() }
        func publish(_ text: String) { AppDelegate.shared?.publish(text) }
        func pinImage(_ image: NSImage, title: String) { AppDelegate.shared?.pinImage(image, title: title) }
        func readScreen() { AppDelegate.shared?.readScreen() }
        func haptic() { NotchSharePicker.performHaptic() }
        func showToast(_ message: String, isError: Bool) { AppDelegate.shared?.showToast(message, isError: isError) }
        func rewrite(_ text: String, instruction: String, done: @escaping (String?, String?) -> Void) {
            Task { @MainActor in
                do { done(try await requestAI(instruction: instruction, text: text), nil) } catch { done(nil, error.localizedDescription) }
            }
        }

        func speechModel() -> String? { SpeechCatalog.active?.name }

        func transcribe(_ samples: Data, done: @escaping ([[String: Any]]?) -> Void) {
            guard let model = SpeechCatalog.active else { return done(nil) }
            let floats = samples.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
            WhisperEngine.shared.transcribeSegments(floats, model: model) { segments in
                done(segments?.map { ["start": $0.start, "end": $0.end, "text": $0.text] })
            }
        }
    }
}
