import Foundation
import Observation

/// Runs one shell command for the Utilities page. Lives outside the page, so the command and its Stop button
/// are still there after switching tabs.
@Observable
final class ShellRunner {
    static let shared = ShellRunner()

    var command = "date && uptime"
    private(set) var output = ""
    private(set) var status = ""
    private(set) var isRunning = false

    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var data = Data()
    @ObservationIgnored private var stopped = false
    private static let limit = 200_000

    /// Call on the main thread; output and status arrive there too.
    func run() {
        let text = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isRunning else { return }
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/zsh")
        p.arguments = ["-lc", text]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = pipe
        p.standardError = pipe
        output = ""; status = "Running"; data = Data(); stopped = false

        let reader = pipe.fileHandleForReading
        reader.readabilityHandler = { handle in
            let chunk = handle.availableData
            if chunk.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { self.append(chunk, from: p) }
        }
        p.terminationHandler = { p in
            // The last output may still be on its way.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.finish(p) }
        }
        do {
            try p.run()
            process = p
            isRunning = true
        } catch {
            reader.readabilityHandler = nil
            status = error.localizedDescription
        }
    }

    /// Ends the shell and everything it started: a Process leads its own process group.
    func stop() {
        guard let p = process, p.isRunning else { return }
        stopped = true
        status = "Stopping"
        let pid = p.processIdentifier
        if kill(-pid, SIGTERM) != 0 { p.terminate() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if p.isRunning { kill(-pid, SIGKILL) }
        }
    }

    private func append(_ chunk: Data, from p: Process) {
        guard p === process else { return }   // late output of an earlier command
        data.append(chunk)
        if data.count > Self.limit { data.removeFirst(data.count - Self.limit) }
        output = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines)
    }

    private func finish(_ p: Process) {
        guard p === process else { return }
        process = nil
        isRunning = false
        status = stopped ? "Stopped" : p.terminationStatus == 0 ? "Finished" : "Ended with code \(p.terminationStatus)"
    }

    #if JEROX_CHECK
    static func selfCheck() {
        func wait(_ seconds: Double, until done: () -> Bool) {
            let end = Date().addingTimeInterval(seconds)
            while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        }
        let s = ShellRunner()
        s.command = "echo one; exit 3"; s.run()
        wait(10) { !s.isRunning }
        req(s.output == "one" && s.status == "Ended with code 3", "shell output and exit code")

        s.command = "sleep 47 & echo child $!; wait"; s.run()
        wait(10) { s.output.hasPrefix("child ") }
        let child = pid_t(s.output.dropFirst(6)) ?? 0
        req(child > 0 && kill(child, 0) == 0, "child is running")
        s.stop()
        wait(5) { !s.isRunning }
        wait(2) { kill(child, 0) != 0 }
        req(kill(child, 0) != 0, "Stop ends what the shell started")
        req(s.status == "Stopped", "Stop says so")

        s.command = "echo next"; s.run()
        wait(10) { !s.isRunning }
        req(s.output == "next" && s.status == "Finished", "a stopped command does not disturb the next one")
    }
    #endif
}
