import AppKit
import Foundation

final class AISessionMonitor {
    private let queue = DispatchQueue(label: "com.jxngrx.jerox.ai-sessions", qos: .utility)
    private var timer: Timer?
    private weak var state: NotchState?
    private var previousActiveIDs: Set<String> = []
    private var activeReplyProcess: Process?
    var onSessionFinished: ((AISession) -> Void)?

    func start(state: NotchState) {
        self.state = state
        refresh()
        timer?.invalidate()
        let t = Timer(timeInterval: 4.0, repeats: true) { [weak self] _ in
            if NotchModuleRegistry.isEnabled("ai") { self?.refresh() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let proc = activeReplyProcess, proc.isRunning {
            proc.terminate()
        }
        activeReplyProcess = nil
    }

    func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            let sessions = Self.scanAllSessions()
            let nowActive = Set(sessions.filter(\.isActive).map(\.id))
            let finished = self.previousActiveIDs.subtracting(nowActive)
            self.previousActiveIDs = nowActive

            let finishedSession = finished.compactMap { id in
                sessions.first { $0.id == id }
            }.first

            DispatchQueue.main.async { [weak self] in
                guard let self, let state = self.state else { return }
                if state.aiSessions != sessions { state.aiSessions = sessions }
                if state.selectedAISessionID == nil || !sessions.contains(where: { $0.id == state.selectedAISessionID }) {
                    state.selectedAISessionID = sessions.first?.id
                }
                if let done = finishedSession, NotchPreferences.aiAlertsEnabled {
                    self.onSessionFinished?(done)
                }
            }
        }
    }

    func sendReply(_ text: String, to session: AISession) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, session.provider.canReplyDirectly else { return }

        DispatchQueue.main.async { [weak self] in
            self?.state?.aiReplyingSessionID = session.id
        }

        queue.async { [weak self] in
            guard let self else { return }
            let executable = Self.resolveExecutable(for: session.provider)
            guard let executable else {
                DispatchQueue.main.async {
                    self.state?.aiReplyingSessionID = nil
                    AppDelegate.shared?.showToast("\(session.provider.rawValue) CLI not found in PATH.")
                }
                return
            }

            let proc = Process()
            proc.executableURL = executable
            switch session.provider {
            case .claude:
                proc.arguments = ["--resume", session.sessionID, "-p", trimmed]
            case .codex:
                proc.arguments = ["exec", "resume", session.sessionID, trimmed]
            case .antigravity:
                proc.arguments = ["--resume", session.sessionID, "-p", trimmed]
            }
            if let cwd = session.cwd, FileManager.default.fileExists(atPath: cwd) {
                proc.currentDirectoryURL = URL(fileURLWithPath: cwd)
            }
            var env = ProcessInfo.processInfo.environment
            let extraPaths = "/opt/homebrew/bin:/usr/local/bin:\(NSHomeDirectory())/.local/bin"
            env["PATH"] = extraPaths + ":" + (env["PATH"] ?? "/usr/bin:/bin")
            proc.environment = env
            let errPipe = Pipe()
            proc.standardOutput = Pipe()
            proc.standardError = errPipe

            self.activeReplyProcess = proc
            var cliError = ""
            do {
                try proc.run()
                proc.waitUntilExit()
                if proc.terminationStatus != 0 {
                    let errData = (try? errPipe.fileHandleForReading.readToEnd()) ?? Data()
                    cliError = String(data: errData, encoding: .utf8)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "Exit \(proc.terminationStatus)"
                }
            } catch {
                cliError = error.localizedDescription
            }
            self.activeReplyProcess = nil

            let updated = Self.scanAllSessions()
            DispatchQueue.main.async { [weak self] in
                guard let self, let state = self.state else { return }
                state.aiReplyingSessionID = nil
                state.aiSessions = updated
                if !cliError.isEmpty {
                    AppDelegate.shared?.showToast("\(session.provider.rawValue): \(cliError.prefix(90))")
                } else if let match = updated.first(where: { $0.id == session.id }), NotchPreferences.aiAlertsEnabled {
                    self.onSessionFinished?(match)
                }
            }
        }
    }

    func openInFinder(_ session: AISession) {
        let appCandidates: [String]
        switch session.provider {
        case .antigravity:
            appCandidates = ["/Applications/Antigravity.app", "\(NSHomeDirectory())/Applications/Antigravity.app"]
        case .claude:
            appCandidates = ["/Applications/Claude.app", "\(NSHomeDirectory())/Applications/Claude.app"]
        case .codex:
            appCandidates = ["/Applications/Codex.app", "/Applications/ChatGPT.app", "\(NSHomeDirectory())/Applications/Codex.app"]
        }
        if let appPath = appCandidates.first(where: { FileManager.default.fileExists(atPath: $0) }) {
            let url = URL(fileURLWithPath: appPath)
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: url, configuration: config)
            return
        }
        if let cwd = session.cwd, FileManager.default.fileExists(atPath: cwd) {
            NSWorkspace.shared.open(URL(fileURLWithPath: cwd))
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([session.fileURL])
        }
    }

    // MARK: - Discovery & Fast Tail Parsing

    private static func resolveExecutable(for provider: AISessionProvider) -> URL? {
        let candidates: [String]
        switch provider {
        case .claude:
            candidates = [
                "\(NSHomeDirectory())/.local/bin/claude",
                "/opt/homebrew/bin/claude",
                "/usr/local/bin/claude"
            ]
        case .codex:
            candidates = [
                "/opt/homebrew/bin/codex",
                "/usr/local/bin/codex",
                "\(NSHomeDirectory())/.local/bin/codex"
            ]
        case .antigravity:
            candidates = [
                "\(NSHomeDirectory())/.local/bin/agy",
                "/opt/homebrew/bin/agy",
                "/usr/local/bin/agy"
            ]
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }.map(URL.init(fileURLWithPath:))
    }

    private struct CachedLog {
        let modified: Date
        let size: Int
        let session: AISession?
    }

    /// Only touched on `queue`.
    private static var logs: [URL: CachedLog] = [:]

    /// Reads a log again only when it changed, or when its session just stopped counting as active.
    private static func cached(_ file: URL, activeFor window: TimeInterval, parse: () -> AISession?) -> AISession? {
        guard let info = try? FileManager.default.attributesOfItem(atPath: file.path),
              let modified = info[.modificationDate] as? Date, let size = info[.size] as? Int else { return parse() }
        let active = Date().timeIntervalSince(modified) < window
        if let hit = logs[file], hit.modified == modified, hit.size == size, hit.session?.isActive != !active {
            return hit.session
        }
        let session = autoreleasepool(invoking: parse)
        if logs.count > 40 { logs.removeAll() } // a scan uses at most 15
        logs[file] = CachedLog(modified: modified, size: size, session: session)
        return session
    }

    private static func scanAllSessions() -> [AISession] {
        var collected: [AISession] = []
        collected.append(contentsOf: scanClaudeSessions(limit: 8))
        collected.append(contentsOf: scanCodexSessions(limit: 4))
        collected.append(contentsOf: scanAntigravitySessions(limit: 3))
        return Array(collected.sorted { $0.lastUpdated > $1.lastUpdated }.prefix(10))
    }

    private static func scanClaudeSessions(limit: Int) -> [AISession] {
        let root = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".claude/projects")
        let files = newestFiles(in: root, matchingExtension: "jsonl", maxDepth: 2, limit: limit)
        return files.compactMap { file in cached(file, activeFor: 45) { parseClaudeSession(fileURL: file) } }
    }

    private static func scanCodexSessions(limit: Int) -> [AISession] {
        let root = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".codex/sessions")
        let files = newestFiles(in: root, matchingExtension: "jsonl", maxDepth: 5, limit: limit)
        return files.compactMap { file in cached(file, activeFor: 45) { parseCodexSession(fileURL: file) } }
    }

    private static func scanAntigravitySessions(limit: Int) -> [AISession] {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".gemini/antigravity/brain")
        guard let dirs = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let candidates: [(dir: URL, transcript: URL, mod: Date)] = dirs.compactMap { dir in
            guard let vals = try? dir.resourceValues(forKeys: [.contentModificationDateKey, .isDirectoryKey]),
                  vals.isDirectory == true else { return nil }
            let transcript = dir.appendingPathComponent(".system_generated/logs/transcript.jsonl")
            let tMod = try? transcript.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            guard let mod = tMod ?? vals.contentModificationDate else { return nil }
            return (dir, transcript, mod)
        }.sorted { $0.mod > $1.mod }.prefix(limit).map { $0 }

        return candidates.compactMap { item in cached(item.transcript, activeFor: 60) {
            let id = item.dir.lastPathComponent
            let shortID = String(id.prefix(8))
            var messages: [AISessionMessage] = []
            var inputTokens = 0
            var outputTokens = 0
            var totalSteps = 0
            var lastRole: AISessionMessage.Role = .assistant

            if fm.fileExists(atPath: item.transcript.path) {
                let (lines, _) = readTailLines(from: item.transcript, maxBytes: 512_000)
                for line in lines where !line.isEmpty {
                    guard let data = line.data(using: .utf8),
                          let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                    let source = (obj["source"] as? String ?? "").uppercased()
                    let type = (obj["type"] as? String ?? "").uppercased()
                    if let inp = obj["input_tokens"] as? Int { inputTokens += inp }
                    if let out = obj["output_tokens"] as? Int { outputTokens += out }

                    if type == "USER_INPUT" || source == "USER" {
                        if let raw = obj["content"] as? String {
                            let cleaned = cleanAntigravityUserText(raw)
                            if !cleaned.isEmpty {
                                lastRole = .user
                                messages.append(AISessionMessage(
                                    id: "ag-u-\(messages.count)",
                                    role: .user,
                                    text: String(cleaned.prefix(320)),
                                    stepSummary: nil,
                                    stepCount: 0
                                ))
                            }
                        }
                    } else if type == "PLANNER_RESPONSE" {
                        totalSteps += 1
                        if let raw = obj["content"] as? String {
                            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !trimmed.isEmpty {
                                lastRole = .assistant
                                messages.append(AISessionMessage(
                                    id: "ag-a-\(messages.count)",
                                    role: .assistant,
                                    text: String(trimmed.prefix(320)),
                                    stepSummary: nil,
                                    stepCount: 0
                                ))
                            }
                        }
                    }
                }
            }

            let isActive = Date().timeIntervalSince(item.mod) < 60
            let title = messages.first(where: { $0.role == .user })?.text.components(separatedBy: "\n").first.map { String($0.prefix(34)) }
                ?? "Antigravity \(shortID)"
            let fallbackMsg = AISessionMessage(
                id: "ag-\(shortID)",
                role: .assistant,
                text: isActive ? "Active in Antigravity session \(shortID)." : "Last active \(item.mod.formatted(date: .omitted, time: .shortened)).",
                stepSummary: nil,
                stepCount: 0
            )
            return AISession(
                id: "antigravity:\(id)",
                sessionID: id,
                provider: .antigravity,
                title: title,
                projectName: "Antigravity",
                cwd: nil,
                fileURL: item.dir,
                lastUpdated: item.mod,
                isActive: isActive,
                isThinking: isActive && lastRole == .user,
                totalSteps: max(1, totalSteps),
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                messages: messages.isEmpty ? [fallbackMsg] : Array(messages.suffix(40)),
                statusLine: isActive ? (lastRole == .user ? "Thinking…" : "Active now") : "Idle"
            )
        } }
    }

    private static func cleanAntigravityUserText(_ raw: String) -> String {
        var text = raw
        if let start = text.range(of: "<USER_REQUEST>"),
           let end = text.range(of: "</USER_REQUEST>") {
            text = String(text[start.upperBound..<end.lowerBound])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func newestFiles(in root: URL, matchingExtension ext: String, maxDepth: Int, limit: Int) -> [URL] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: root.path) else { return [] }
        var candidates: [(URL, Date)] = []

        func walk(_ dir: URL, depth: Int) {
            guard depth <= maxDepth,
                  let entries = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
                      options: [.skipsHiddenFiles]
                  ) else { return }
            for url in entries {
                guard let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]) else { continue }
                if vals.isDirectory == true {
                    walk(url, depth: depth + 1)
                } else if url.pathExtension == ext, let mod = vals.contentModificationDate {
                    candidates.append((url, mod))
                }
            }
        }

        walk(root, depth: 1)
        return candidates.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }

    private static func readTailLines(from url: URL, maxBytes: Int = 512_000) -> ([String], Date) {
        let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date.distantPast
        guard let handle = try? FileHandle(forReadingFrom: url) else { return ([], mod) }
        defer { try? handle.close() }
        let fileSize = (try? handle.seekToEnd()) ?? 0
        let startOffset = fileSize > UInt64(maxBytes) ? fileSize - UInt64(maxBytes) : 0
        try? handle.seek(toOffset: startOffset)
        guard let data = try? handle.readToEnd(),
              let raw = String(data: data, encoding: .utf8) else { return ([], mod) }
        var lines = raw.components(separatedBy: "\n")
        if startOffset > 0 && !lines.isEmpty { lines.removeFirst() }
        return (lines, mod)
    }

    private static func parseClaudeSession(fileURL: URL) -> AISession? {
        let (lines, mod) = readTailLines(from: fileURL)
        guard !lines.isEmpty else { return nil }

        let sessionID = fileURL.deletingPathExtension().lastPathComponent
        var customTitle: String?
        var cwd: String?
        var totalSteps = 0
        var inputTokens = 0
        var outputTokens = 0
        var messages: [AISessionMessage] = []
        var pendingSteps = 0
        var lastToolName: String?

        for line in lines where !line.isEmpty {
            guard let data = line.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            let type = obj["type"] as? String ?? ""
            if let dir = obj["cwd"] as? String, !dir.isEmpty { cwd = dir }

            if type == "custom-title", let t = obj["customTitle"] as? String, !t.isEmpty {
                customTitle = t
            } else if type == "agent-name", customTitle == nil, let t = obj["agentName"] as? String, !t.isEmpty {
                customTitle = t
            } else if type == "user", let msg = obj["message"] as? [String: Any] {
                if let text = extractClaudeText(from: msg["content"]), !text.isEmpty {
                    messages.append(AISessionMessage(
                        id: "u-\(messages.count)-\(text.prefix(12))",
                        role: .user,
                        text: text,
                        stepSummary: nil,
                        stepCount: 0
                    ))
                    pendingSteps = 0
                    lastToolName = nil
                }
            } else if type == "assistant", let msg = obj["message"] as? [String: Any] {
                if let usage = msg["usage"] as? [String: Any] {
                    inputTokens += usage["input_tokens"] as? Int ?? 0
                    outputTokens += usage["output_tokens"] as? Int ?? 0
                }
                let content = msg["content"]
                if let blocks = content as? [[String: Any]] {
                    var assistantText = ""
                    for block in blocks {
                        let bType = block["type"] as? String ?? ""
                        if bType == "tool_use" {
                            totalSteps += 1
                            pendingSteps += 1
                            lastToolName = block["name"] as? String
                        } else if bType == "text", let t = block["text"] as? String, !t.isEmpty {
                            assistantText += (assistantText.isEmpty ? "" : "\n") + t
                        }
                    }
                    if !assistantText.isEmpty {
                        let summary = pendingSteps > 0 ? (lastToolName.map { "Used \($0)" } ?? "Completed steps") : nil
                        messages.append(AISessionMessage(
                            id: "a-\(messages.count)-\(assistantText.prefix(12))",
                            role: .assistant,
                            text: assistantText,
                            stepSummary: summary,
                            stepCount: pendingSteps
                        ))
                        pendingSteps = 0
                    }
                } else if let text = content as? String, !text.isEmpty {
                    messages.append(AISessionMessage(
                        id: "a-\(messages.count)-\(text.prefix(12))",
                        role: .assistant,
                        text: text,
                        stepSummary: nil,
                        stepCount: 0
                    ))
                }
            }
        }

        let projectName = cwd.map { URL(fileURLWithPath: $0).lastPathComponent }
            ?? fileURL.deletingLastPathComponent().lastPathComponent.replacingOccurrences(of: "-", with: " ").trimmingCharacters(in: .whitespaces)
        let title = customTitle
            ?? messages.first(where: { $0.role == .user })?.text.components(separatedBy: "\n").first.map { String($0.prefix(36)) }
            ?? projectName
        let isActive = Date().timeIntervalSince(mod) < 45
        let isThinking = isActive && (messages.last?.role == .user || pendingSteps > 0)

        return AISession(
            id: "claude:\(sessionID)",
            sessionID: sessionID,
            provider: .claude,
            title: title.isEmpty ? projectName : title,
            projectName: projectName.isEmpty ? "Claude" : projectName,
            cwd: cwd,
            fileURL: fileURL,
            lastUpdated: mod,
            isActive: isActive,
            isThinking: isThinking,
            totalSteps: totalSteps,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            messages: Array(messages.suffix(40)),
            statusLine: isThinking ? "Thinking…" : (isActive ? "Active" : "Ready")
        )
    }

    private static func parseCodexSession(fileURL: URL) -> AISession? {
        let (lines, mod) = readTailLines(from: fileURL)
        guard !lines.isEmpty else { return nil }

        var sessionID = fileURL.deletingPathExtension().lastPathComponent
        var cwd: String?
        var inputTokens = 0
        var outputTokens = 0
        var totalSteps = 0
        var messages: [AISessionMessage] = []

        for line in lines where !line.isEmpty {
            guard let data = line.data(using: .utf8),
                  let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
            let type = obj["type"] as? String ?? ""
            let payload = obj["payload"] as? [String: Any] ?? [:]

            if type == "session_meta" {
                if let id = payload["id"] as? String, !id.isEmpty { sessionID = id }
                if let dir = payload["cwd"] as? String, !dir.isEmpty { cwd = dir }
            } else if type == "token_usage_record" {
                inputTokens += payload["input_tokens"] as? Int ?? 0
                outputTokens += payload["output_tokens"] as? Int ?? 0
            } else if type == "response_item", let role = payload["role"] as? String {
                let text = extractCodexText(from: payload["content"])
                if !text.isEmpty {
                    let mappedRole: AISessionMessage.Role = role == "user" ? .user : .assistant
                    if mappedRole == .assistant { totalSteps += 1 }
                    messages.append(AISessionMessage(
                        id: "c-\(messages.count)-\(text.prefix(10))",
                        role: mappedRole,
                        text: String(text.prefix(320)),
                        stepSummary: nil,
                        stepCount: 0
                    ))
                }
            }
        }

        let projectName = cwd.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "Codex"
        let title = messages.first(where: { $0.role == .user })?.text.components(separatedBy: "\n").first.map { String($0.prefix(36)) } ?? projectName
        let isActive = Date().timeIntervalSince(mod) < 45

        return AISession(
            id: "codex:\(sessionID)",
            sessionID: sessionID,
            provider: .codex,
            title: title,
            projectName: projectName,
            cwd: cwd,
            fileURL: fileURL,
            lastUpdated: mod,
            isActive: isActive,
            isThinking: isActive && messages.last?.role == .user,
            totalSteps: totalSteps,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            messages: Array(messages.suffix(40)),
            statusLine: isActive ? "Active" : "Ready"
        )
    }

    private static func extractClaudeText(from content: Any?) -> String? {
        if let str = content as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : String(trimmed.prefix(240))
        }
        if let blocks = content as? [[String: Any]] {
            let joined = blocks.compactMap { block -> String? in
                guard (block["type"] as? String) == "text" else { return nil }
                return block["text"] as? String
            }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return joined.isEmpty ? nil : String(joined.prefix(240))
        }
        return nil
    }

    private static func extractCodexText(from content: Any?) -> String {
        if let str = content as? String {
            return str.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let blocks = content as? [[String: Any]] {
            return blocks.compactMap { $0["text"] as? String }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }
}
