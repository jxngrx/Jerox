import AppKit

// The whole contract between Jerox and a downloaded feature pack. Compiled into both, matched by the
// Objective-C names, so the two sides never need the same Swift build.
// Raise `packInterface` when a change here breaks packs that are already installed.
let packInterface = 1

/// The pack's principal class.
@objc(JeroxPackEntry) protocol PackEntry: NSObjectProtocol {
    func makeView(host: PackHost) -> NSView
    /// Tool to show, plus files or text to load. Empty means nothing new.
    func show(tool: String, files: [URL], text: String)
}

/// What a pack may ask of the app.
@objc(JeroxPackHost) protocol PackHost: NSObjectProtocol {
    func toolChanged(_ tool: String)
    func focusTextField()
    func publish(_ text: String)
    func pinImage(_ image: NSImage, title: String)
    func readScreen()
    func haptic()
    func showToast(_ message: String, isError: Bool)
    /// Uses the AI service chosen in Settings; the key stays in the app. Replies on the main thread with the text or an error.
    func rewrite(_ text: String, instruction: String, done: @escaping (String?, String?) -> Void)
    /// Name of the offline speech model in use, or nil.
    func speechModel() -> String?
    /// 16 kHz mono floats in; `[["start": Double, "end": Double, "text": String]]` out on the main thread, nil on failure.
    func transcribe(_ samples: Data, done: @escaping ([[String: Any]]?) -> Void)
}
