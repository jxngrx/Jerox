import Foundation

/// Offline rephrase with a downloaded Qwen GGUF, through the downloaded engine (Packs/llama/JeroxLlama.c).
/// One serial queue guards all state (hence @unchecked Sendable); the model loads on first use and is freed after a few idle minutes.
final class LlamaEngine: @unchecked Sendable {
    static let shared = LlamaEngine()
    private let queue = DispatchQueue(label: "com.jxngrx.jerox.llama", qos: .userInitiated)
    private var functions: Functions?
    private var llm: OpaquePointer?
    private var loadedPath: String?
    private var idleUnload: DispatchWorkItem?
    private let idleSeconds = 300.0

    func rewrite(instruction: String, text: String, model file: URL) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    continuation.resume(returning: try self.run(instruction: instruction, text: text, path: file.path))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Free the model before the process exits: ggml's Metal backend asserts at exit while a context is alive.
    func shutdown() {
        queue.sync { releaseModel() }
    }

    func unload(_ file: URL) {
        queue.async { if self.loadedPath == file.path { self.releaseModel() } }
    }

    private func releaseModel() {
        idleUnload?.cancel()
        idleUnload = nil
        if let llm { functions?.free(llm) }
        llm = nil
        loadedPath = nil
    }

    private func run(instruction: String, text: String, path: String) throws -> String {
        if functions == nil { functions = Functions() }
        guard let functions else { throw AIError(message: "The offline engine did not load. Get it again in Settings → Features.") }
        var error = [CChar](repeating: 0, count: 256)
        if loadedPath != path {
            releaseModel()
            llm = functions.load(path, &error, error.count)
            guard llm != nil else { throw AIError(message: String(cString: error)) }
            loadedPath = path
        }
        defer { scheduleUnload() }
        guard let llm, let reply = functions.rewrite(llm, instruction, text, &error, error.count) else {
            throw AIError(message: String(cString: error))
        }
        defer { free(reply) }
        return String(cString: reply).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct Functions {
        typealias Load = @convention(c) (UnsafePointer<CChar>, UnsafeMutablePointer<CChar>, Int) -> OpaquePointer?
        typealias Rewrite = @convention(c) (OpaquePointer, UnsafePointer<CChar>, UnsafePointer<CChar>, UnsafeMutablePointer<CChar>, Int) -> UnsafeMutablePointer<CChar>?
        typealias Free = @convention(c) (OpaquePointer) -> Void
        let load: Load, rewrite: Rewrite, free: Free

        init?() {
            guard let load = PackStore.function("jerox_llm_load", in: "llama", as: Load.self),
                  let rewrite = PackStore.function("jerox_llm_rewrite", in: "llama", as: Rewrite.self),
                  let free = PackStore.function("jerox_llm_free", in: "llama", as: Free.self) else { return nil }
            (self.load, self.rewrite, self.free) = (load, rewrite, free)
        }
    }

    private func scheduleUnload() {
        idleUnload?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.releaseModel() }
        idleUnload = work
        queue.asyncAfter(deadline: .now() + idleSeconds, execute: work)
    }
}
