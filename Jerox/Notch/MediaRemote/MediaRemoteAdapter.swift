import Foundation

final class MediaRemoteAdapter: NowPlayingProvider {
    var onSnapshot: ((NowPlayingSnapshot) -> Void)?
    var onStatusChange: ((MediaRemoteAdapterStatus) -> Void)?

    private let queue = DispatchQueue(label: "com.jxngrx.jerox.mediaremote-adapter", qos: .utility)
    private let bundle: Bundle
    private let decoder = JSONDecoder()

    private var process: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var stderrPipe: Pipe?
    private var stdoutBuffer = Data()
    private var stderrBuffer = Data()
    private var cachedArtworkData: Data?
    private var cachedArtworkMIME: String?
    private var cachedArtworkID: String?

    private var isRunning = false
    private var restartWorkItem: DispatchWorkItem?
    private var restartAttempts = 0
    private var startedAt: Date?
    private var generation: UInt64 = 0

    private static let maxRestartAttempts = 5
    private static let healthyUptimeSeconds: TimeInterval = 15.0

    init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    deinit {
        let proc = process
        let stdinHandle = stdinPipe?.fileHandleForWriting
        try? stdinHandle?.close()
        if let proc, proc.isRunning {
            proc.terminate()
        }
    }

    func start() {
        queue.async { [weak self] in
            guard let self, !self.isRunning else { return }
            self.isRunning = true
            self.restartAttempts = 0
            self.launchStream()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.isRunning = false
            self.generation &+= 1
            self.restartWorkItem?.cancel()
            self.restartWorkItem = nil
            self.teardownProcess()
            self.emitStatus(.stopped)
        }
    }

    func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.process?.isRunning == true {
                self.writeCommand("refresh")
            } else if self.isRunning {
                self.launchStream()
            }
        }
    }

    func send(_ command: NowPlayingCommand) {
        queue.async { [weak self] in
            self?.writeCommand("send \(command.rawValue)")
        }
    }

    func seek(to seconds: Double) {
        let clamped = max(0, seconds)
        queue.async { [weak self] in
            self?.writeCommand(String(format: "seek %.3f", clamped))
        }
    }

    private func launchStream() {
        guard isRunning else { return }
        teardownProcess()

        let resources: MediaRemoteAdapterResources
        switch MediaRemoteAdapterResources.locate(in: bundle) {
        case .success(let found):
            resources = found
        case .failure(let error):
            emitStatus(.unavailable(error.localizedDescription))
            return
        }

        generation &+= 1
        let currentGeneration = generation
        emitStatus(.starting)

        let proc = Process()
        proc.executableURL = MediaRemoteAdapterResources.perlExecutableURL
        proc.arguments = [resources.scriptURL.path, resources.frameworkURL.path, "stream"]

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        stdoutBuffer.removeAll(keepingCapacity: false)
        stderrBuffer.removeAll(keepingCapacity: false)

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.queue.async { [weak self] in
                guard let self, self.generation == currentGeneration else { return }
                self.handleStdoutChunk(chunk)
            }
        }

        errPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.queue.async { [weak self] in
                guard let self, self.generation == currentGeneration else { return }
                if self.stderrBuffer.count < 4096 {
                    self.stderrBuffer.append(chunk)
                }
            }
        }

        proc.terminationHandler = { [weak self] terminated in
            self?.queue.async { [weak self] in
                guard let self, self.generation == currentGeneration else { return }
                self.handleTermination(status: terminated.terminationStatus, reason: terminated.terminationReason)
            }
        }

        do {
            try proc.run()
            process = proc
            stdinPipe = inPipe
            stdoutPipe = outPipe
            stderrPipe = errPipe
            startedAt = Date()
        } catch {
            emitStatus(.unavailable("Failed to start /usr/bin/perl: \(error.localizedDescription)"))
            scheduleRestartIfNeeded()
        }
    }

    private func handleStdoutChunk(_ chunk: Data) {
        stdoutBuffer.append(chunk)
        while let newlineIndex = stdoutBuffer.firstIndex(of: 0x0A) {
            let lineData = stdoutBuffer[stdoutBuffer.startIndex..<newlineIndex]
            stdoutBuffer.removeSubrange(stdoutBuffer.startIndex...newlineIndex)
            guard !lineData.isEmpty else { continue }
            processJSONLine(Data(lineData))
        }
    }

    private func processJSONLine(_ data: Data) {
        guard let payload = try? decoder.decode(MediaRemoteWirePayload.self, from: data) else {
            return
        }
        if let errorMessage = payload.error, !errorMessage.isEmpty {
            emitStatus(.unavailable(errorMessage))
            return
        }

        let snapshot = payload.toSnapshot(
            previousArtwork: cachedArtworkData,
            previousMIME: cachedArtworkMIME,
            previousID: cachedArtworkID
        )

        if snapshot.artworkData != nil {
            cachedArtworkData = snapshot.artworkData
            cachedArtworkMIME = snapshot.artworkMIMEType
            cachedArtworkID = snapshot.artworkIdentifier
        } else if snapshot.artworkCleared || !snapshot.hasTrack {
            cachedArtworkData = nil
            cachedArtworkMIME = nil
            cachedArtworkID = nil
        }

        emitStatus(.streaming)
        onSnapshot?(snapshot)
    }

    private func writeCommand(_ line: String) {
        guard let handle = stdinPipe?.fileHandleForWriting, process?.isRunning == true else { return }
        guard let data = (line + "\n").data(using: .utf8) else { return }
        do {
            try handle.write(contentsOf: data)
        } catch {
            // Process likely exiting; terminationHandler will manage restart.
        }
    }

    private func handleTermination(status: Int32, reason: Process.TerminationReason) {
        let uptime = startedAt.map { Date().timeIntervalSince($0) } ?? 0
        if uptime >= Self.healthyUptimeSeconds {
            restartAttempts = 0
        }

        let stderrText = String(data: stderrBuffer, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        teardownProcess()

        guard isRunning else {
            emitStatus(.stopped)
            return
        }

        if !stderrText.isEmpty {
            emitStatus(.unavailable(stderrText))
        } else {
            let reasonLabel = reason == .uncaughtSignal ? "signal" : "exit"
            emitStatus(.unavailable("MediaRemote helper stopped (\(reasonLabel) \(status))."))
        }
        scheduleRestartIfNeeded()
    }

    private func scheduleRestartIfNeeded() {
        guard isRunning, restartAttempts < Self.maxRestartAttempts else { return }
        let attempt = restartAttempts
        restartAttempts += 1
        let delay = TimeInterval(1 << min(attempt, 4)) // 1s, 2s, 4s, 8s, 16s

        restartWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.isRunning else { return }
            self.launchStream()
        }
        restartWorkItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func teardownProcess() {
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        stderrPipe?.fileHandleForReading.readabilityHandler = nil

        if let handle = stdinPipe?.fileHandleForWriting {
            try? handle.close()
        }

        if let proc = process, proc.isRunning {
            proc.terminate()
        }

        process = nil
        stdinPipe = nil
        stdoutPipe = nil
        stderrPipe = nil
        startedAt = nil
    }

    private func emitStatus(_ status: MediaRemoteAdapterStatus) {
        onStatusChange?(status)
    }
}
