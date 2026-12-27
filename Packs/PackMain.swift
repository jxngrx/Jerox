import AppKit
import SwiftUI

// Compiled into every pack that has a page. Each pack adds its own `PackRoot`.

@Observable
final class PackState {
    @ObservationIgnored var host: PackHost?
    var tool: ToolID = .imageConvert { didSet { if tool != oldValue { host?.toolChanged(tool.rawValue) } } }
    var files: [URL] = []
    var text = ""
}

final class PackMain: NSObject, PackEntry {
    private let state = PackState()

    func makeView(host: PackHost) -> NSView {
        state.host = host
        AppDelegate.shared = AppDelegate(host: host)
        let view = NSHostingView(rootView: PackRoot(state: state))
        view.sizingOptions = [] // the app decides the size
        return view
    }

    func show(tool: String, files: [URL], text: String) {
        if let id = ToolID(rawValue: tool), id != state.tool { state.tool = id }
        if !files.isEmpty { state.files = files }
        if !text.isEmpty { state.text = text }
    }
}

/// Shared source files call the app through `AppDelegate.shared`; inside a pack this passes the call on.
final class AppDelegate {
    static var shared: AppDelegate?
    let host: PackHost
    init(host: PackHost) { self.host = host }

    func publish(_ text: String) { host.publish(text) }
    func pinImage(_ image: NSImage, title: String) { host.pinImage(image, title: title) }
    func readScreen() { host.readScreen() }
    func showToast(_ message: String, isError: Bool = true) { host.showToast(message, isError: isError) }
}
