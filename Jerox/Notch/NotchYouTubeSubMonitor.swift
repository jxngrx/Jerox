import Foundation

/// Parsed representation of a user-provided YouTube channel identifier.
enum YouTubeChannelRef: Equatable, Sendable {
    case channelID(String)
    case handle(String)
    case customPath(String)

    static func parse(_ raw: String) -> YouTubeChannelRef? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Direct channel ID (e.g. UCxxxxxxxxxxxxxxxxxxxxxx)
        if Self.isChannelID(trimmed) {
            return .channelID(trimmed)
        }

        // Direct @handle
        if trimmed.hasPrefix("@") {
            let clean = "@" + trimmed.dropFirst().split(whereSeparator: { $0 == "/" || $0 == "?" || $0 == "#" || $0.isWhitespace }).first.map(String.init).orEmpty
            return clean.count > 1 ? .handle(clean) : nil
        }

        // Full URL (or schemeless youtube.com URL)
        let lower = trimmed.lowercased()
        if lower.contains("youtube.com/") || lower.contains("youtu.be/") || lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            let candidate = lower.hasPrefix("http://") || lower.hasPrefix("https://") ? trimmed : "https://\(trimmed)"
            if let url = URL(string: candidate) {
                let parts = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
                if let first = parts.first {
                    if first.hasPrefix("@"), first.count > 1 {
                        return .handle(first)
                    }
                    if first.lowercased() == "channel", parts.count >= 2, !parts[1].isEmpty {
                        return .channelID(parts[1])
                    }
                    if (first.lowercased() == "c" || first.lowercased() == "user"), parts.count >= 2, !parts[1].isEmpty {
                        return .customPath("/\(first)/\(parts[1])")
                    }
                    if Self.isChannelID(first) {
                        return .channelID(first)
                    }
                    return .customPath("/\(first)")
                }
            }
            return nil
        }

        // Bare handle / name without @
        let token = trimmed.split(whereSeparator: { $0 == "/" || $0 == "?" || $0 == "#" || $0.isWhitespace }).first.map(String.init).orEmpty
        guard !token.isEmpty else { return nil }
        return .handle("@\(token)")
    }

    var displayLabel: String {
        switch self {
        case .channelID(let id): id
        case .handle(let handle): handle
        case .customPath(let path): path.split(separator: "/").last.map(String.init) ?? path
        }
    }

    var pageURL: URL? {
        switch self {
        case .channelID(let id):
            let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
            return URL(string: "https://www.youtube.com/channel/\(encoded)")
        case .handle(let handle):
            let encoded = handle.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? handle
            return URL(string: "https://www.youtube.com/\(encoded)")
        case .customPath(let path):
            let clean = path.hasPrefix("/") ? path : "/\(path)"
            let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? clean
            return URL(string: "https://www.youtube.com\(encoded)")
        }
    }

    func apiURL(apiKey: String) -> URL? {
        var components = URLComponents(string: "https://www.googleapis.com/youtube/v3/channels")
        var items = [
            URLQueryItem(name: "part", value: "snippet,statistics"),
            URLQueryItem(name: "key", value: apiKey)
        ]
        switch self {
        case .channelID(let id):
            items.append(URLQueryItem(name: "id", value: id))
        case .handle(let handle):
            items.append(URLQueryItem(name: "forHandle", value: handle))
        case .customPath:
            return nil
        }
        components?.queryItems = items
        return components?.url
    }

    private static func isChannelID(_ value: String) -> Bool {
        guard value.hasPrefix("UC"), value.count == 24 else { return false }
        return value.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}

/// Pure-Foundation parsers for YouTube Data API JSON and public channel page HTML.
enum YouTubeSubParser {
    struct ParsedStats: Equatable, Sendable {
        let name: String
        let subscriberText: String
    }

    static func parseAPIJSON(_ data: Data) -> ParsedStats? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["items"] as? [[String: Any]],
              let first = items.first else { return nil }

        let snippet = first["snippet"] as? [String: Any]
        let stats = first["statistics"] as? [String: Any]
        let title = (snippet?["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "YouTube"

        if let hidden = stats?["hiddenSubscriberCount"] as? Bool, hidden {
            return ParsedStats(name: title, subscriberText: "Hidden")
        }
        if let rawCount = stats?["subscriberCount"] as? String,
           let value = Int64(rawCount) {
            return ParsedStats(name: title, subscriberText: formatCount(value))
        }
        return nil
    }

    static func parseHTML(_ html: String, fallbackName: String) -> ParsedStats? {
        let countPatterns = [
            #""subscriberCountText"\s*:\s*\{[^}]*?"simpleText"\s*:\s*"([^"]+)"#,
            #""subscriberCountText"\s*:\s*\{\s*"runs"\s*:\s*\[\s*\{\s*"text"\s*:\s*"([^"]+)"#,
            #""content"\s*:\s*"([0-9][0-9.,\s]*[KMBkmb]?)\s+subscribers?""#,
            #"\b([0-9][0-9.,]*\s*[KMBkmb]?)\s+subscribers?\b"#
        ]

        var rawCount: String?
        for pattern in countPatterns {
            if let match = firstCapture(in: html, pattern: pattern, options: [.caseInsensitive]) {
                let cleaned = cleanSubscriberText(match)
                if !cleaned.isEmpty {
                    rawCount = cleaned
                    break
                }
            }
        }
        guard let subscriberText = rawCount else { return nil }

        let titlePatterns = [
            #"<meta\s+property="og:title"\s+content="([^"]+)""#,
            #"<meta\s+itemprop="name"\s+content="([^"]+)""#,
            #"<title>(.*?)\s*-\s*YouTube</title>"#
        ]

        var resolvedName = fallbackName
        for pattern in titlePatterns {
            if let match = firstCapture(in: html, pattern: pattern, options: [.caseInsensitive]) {
                let decoded = decodeHTMLEntities(match).trimmingCharacters(in: .whitespacesAndNewlines)
                if !decoded.isEmpty && decoded.lowercased() != "youtube" {
                    resolvedName = decoded
                    break
                }
            }
        }

        return ParsedStats(name: resolvedName, subscriberText: subscriberText)
    }

    static func cleanSubscriberText(_ raw: String) -> String {
        decodeHTMLEntities(raw)
            .replacingOccurrences(of: #"\s*subscribers?$"#, with: "", options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatCount(_ count: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = Locale(identifier: "en_US")
        return formatter.string(from: NSNumber(value: count)) ?? "\(count)"
    }

    private static func firstCapture(in text: String, pattern: String, options: NSRegularExpression.Options = []) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges >= 2,
              let captureRange = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[captureRange])
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\\u0026", with: "&")
    }
}

#if !JEROX_CHECK
/// Fetches a configured YouTube channel's subscriber count every 60 seconds.
final class NotchYouTubeSubMonitor {
    static let refreshInterval: TimeInterval = 60

    private weak var state: NotchState?
    private var timer: Timer?
    private var activeTask: Task<Void, Never>?
    private var lastChannel: String = ""
    private var lastAPIKey: String = ""
    private var generation: Int = 0

    func start(state: NotchState) {
        self.state = state
        syncPreferences()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        activeTask?.cancel()
        activeTask = nil
    }

    func syncPreferences(forceRefresh: Bool = false) {
        let enabled = NotchPreferences.nookShowYouTubeSubs
        let channel = NotchPreferences.nookYouTubeChannel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = NotchPreferences.nookYouTubeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard enabled, !channel.isEmpty else {
            stop()
            lastChannel = channel
            lastAPIKey = apiKey
            updateState { snap in
                snap.channelName = ""
                snap.subscriberText = ""
                snap.lastUpdated = nil
                snap.errorMessage = nil
                snap.isLoading = false
            }
            return
        }

        let configChanged = (channel != lastChannel || apiKey != lastAPIKey)
        lastChannel = channel
        lastAPIKey = apiKey

        if timer == nil {
            let t = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
                self?.refreshNow()
            }
            RunLoop.main.add(t, forMode: .common)
            timer = t
            refreshNow(resetDisplay: configChanged)
        } else if configChanged || forceRefresh {
            refreshNow(resetDisplay: configChanged)
        }
    }

    func refreshNow(resetDisplay: Bool = false) {
        guard NotchPreferences.nookShowYouTubeSubs else { return }
        let rawChannel = NotchPreferences.nookYouTubeChannel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = NotchPreferences.nookYouTubeAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)

        guard let ref = YouTubeChannelRef.parse(rawChannel) else {
            updateState { snap in
                snap.channelName = ""
                snap.subscriberText = ""
                snap.errorMessage = rawChannel.isEmpty ? nil : "Invalid channel"
                snap.isLoading = false
            }
            return
        }

        activeTask?.cancel()
        generation += 1
        let expectedGen = generation

        updateState { snap in
            if resetDisplay {
                snap.channelName = ref.displayLabel
                snap.subscriberText = ""
                snap.lastUpdated = nil
            } else if snap.channelName.isEmpty {
                snap.channelName = ref.displayLabel
            }
            snap.errorMessage = nil
            snap.isLoading = true
        }

        activeTask = Task { [weak self] in
            let result = await Self.fetch(ref: ref, apiKey: apiKey)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.generation == expectedGen else { return }
                self.state?.youtubeSubs.isLoading = false
                switch result {
                case .success(let parsed):
                    self.state?.youtubeSubs.channelName = parsed.name
                    self.state?.youtubeSubs.subscriberText = parsed.subscriberText
                    self.state?.youtubeSubs.lastUpdated = Date()
                    self.state?.youtubeSubs.errorMessage = nil
                case .failure(let error):
                    self.state?.youtubeSubs.errorMessage = error.localizedDescription
                }
            }
        }
    }

    private enum FetchError: LocalizedError {
        case badURL
        case httpStatus(Int)
        case parseFailed

        var errorDescription: String? {
            switch self {
            case .badURL: "Bad channel URL"
            case .httpStatus(let code): "HTTP \(code)"
            case .parseFailed: "Count not found"
            }
        }
    }

    private static func fetch(ref: YouTubeChannelRef, apiKey: String) async -> Result<YouTubeSubParser.ParsedStats, FetchError> {
        let session = URLSession.shared

        // 1. Optional YouTube Data API v3 for exact unrounded counts.
        if !apiKey.isEmpty, let apiURL = ref.apiURL(apiKey: apiKey) {
            var request = URLRequest(url: apiURL)
            request.timeoutInterval = 12
            if let (data, response) = try? await session.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
               let parsed = YouTubeSubParser.parseAPIJSON(data) {
                return .success(parsed)
            }
        }

        // 2. Fallback: public YouTube channel page (no API key needed).
        guard let pageURL = ref.pageURL else { return .failure(.badURL) }
        var request = URLRequest(url: pageURL)
        request.timeoutInterval = 15
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.setValue("CONSENT=YES+cb; SOCS=CAI", forHTTPHeaderField: "Cookie")

        do {
            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return .failure(.httpStatus(http.statusCode))
            }
            guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1),
                  let parsed = YouTubeSubParser.parseHTML(html, fallbackName: ref.displayLabel) else {
                return .failure(.parseFailed)
            }
            return .success(parsed)
        } catch {
            return .failure(.parseFailed)
        }
    }

    private func updateState(_ mutate: @escaping (inout YouTubeSubSnapshot) -> Void) {
        if Thread.isMainThread {
            if var snap = state?.youtubeSubs {
                mutate(&snap)
                state?.youtubeSubs = snap
            }
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, var snap = self.state?.youtubeSubs else { return }
                mutate(&snap)
                self.state?.youtubeSubs = snap
            }
        }
    }
}
#endif
