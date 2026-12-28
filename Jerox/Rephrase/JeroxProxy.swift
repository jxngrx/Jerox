import Foundation

enum JeroxProxyRequestType: String {
    case rewrite
    case askImage = "ask_image"
}

enum AIExecutionTarget: Equatable {
    case local
    case userKey(service: String)
    case proxy(baseURL: String)
    case none
}

struct JeroxProxyQuota: Equatable {
    var day: String
    var used: Int
    var limit: Int
    var remaining: Int
    var resetAt: String

    var statusText: String {
        "(\(remaining) of \(limit) left today)"
    }

    static func parse(headers: [AnyHashable: Any], body: Data?, fallbackDay: String = utcDayString()) -> JeroxProxyQuota? {
        func header(_ name: String) -> String? {
            for (k, v) in headers {
                if String(describing: k).caseInsensitiveCompare(name) == .orderedSame {
                    return String(describing: v)
                }
            }
            return nil
        }

        if let usedS = header("X-Jerox-Quota-Used"),
           let limitS = header("X-Jerox-Quota-Limit"),
           let remS = header("X-Jerox-Quota-Remaining"),
           let used = Int(usedS),
           let limit = Int(limitS),
           let remaining = Int(remS) {
            let resetAt = header("X-Jerox-Quota-Reset") ?? ""
            return JeroxProxyQuota(day: fallbackDay, used: used, limit: limit, remaining: max(0, remaining), resetAt: resetAt)
        }

        guard let body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let q = json["quota"] as? [String: Any],
              let used = q["used"] as? Int,
              let limit = q["limit"] as? Int,
              let remaining = q["remaining"] as? Int else {
            return nil
        }
        return JeroxProxyQuota(
            day: (q["day"] as? String) ?? fallbackDay,
            used: used,
            limit: limit,
            remaining: max(0, remaining),
            resetAt: (q["resetAt"] as? String) ?? ""
        )
    }

    static func utcDayString(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}

enum JeroxProxy {
    static let enabledKey = "jeroxProxyEnabled"
    static let urlKey = "jeroxProxyURL"
    static let installIDAccount = "jeroxProxyInstallID"
    static let consentText = "When enabled, text you rewrite or ask about leaves your Mac."

    private static let quotaDayKey = "jeroxProxyQuotaDay"
    private static let quotaUsedKey = "jeroxProxyQuotaUsed"
    private static let quotaLimitKey = "jeroxProxyQuotaLimit"
    private static let quotaRemainingKey = "jeroxProxyQuotaRemaining"
    private static let quotaResetKey = "jeroxProxyQuotaReset"

    /// Strict priority order:
    /// 1) On-device model when available
    /// 2) User's own API key when set
    /// 3) Jerox proxy when opt-in is enabled and a valid URL is configured
    /// "On this Mac" never falls back to an online service, even when its model is missing.
    static func resolveTarget(
        preferredService: String,
        hasLocalModel: Bool,
        userAPIKey: String,
        proxyEnabled: Bool,
        proxyURL: String
    ) -> AIExecutionTarget {
        if hasLocalModel {
            return .local
        }
        if preferredService == AIService.local.rawValue { return .none }
        if !cleanAPIKey(userAPIKey).isEmpty { return .userKey(service: preferredService) }
        if proxyEnabled, let normalized = normalizedBaseURL(proxyURL) {
            return .proxy(baseURL: normalized)
        }
        return .none
    }

    static func normalizedBaseURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              let host = url.host,
              // Plain http only for a server on this Mac: the text would be readable on the way.
              scheme == "https" || (scheme == "http" && ["localhost", "127.0.0.1"].contains(host)) else {
            return nil
        }
        return trimmed
    }

    static func chatEndpoint(baseURL: String) -> URL? {
        guard let base = normalizedBaseURL(baseURL) else { return nil }
        return URL(string: "\(base)/v1/chat")
    }

    static func installID() -> String {
        let existing = APIKey.read(installIDAccount)
        if existing.count == 36, UUID(uuidString: existing) != nil {
            return existing.lowercased()
        }
        let generated = UUID().uuidString.lowercased()
        APIKey.write(installIDAccount, generated)
        return generated
    }

    static func buildBody(
        type: JeroxProxyRequestType,
        instructionOrQuestion: String,
        text: String
    ) -> Data? {
        let payload: [String: Any]
        switch type {
        case .rewrite:
            payload = [
                "type": "rewrite",
                "instruction": instructionOrQuestion,
                "text": text,
                "stream": false,
            ]
        case .askImage:
            payload = [
                "type": "ask_image",
                "question": instructionOrQuestion,
                "text": text,
                "stream": false,
            ]
        }
        return try? JSONSerialization.data(withJSONObject: payload)
    }

    static func errorMessage(status: Int, data: Data) -> String {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        let errorObj = json?["error"] as? [String: Any]
        let code = errorObj?["code"] as? String
        let serverMessage = errorObj?["message"] as? String

        if status == 429 {
            switch code {
            case "user_limit_reached":
                return serverMessage ?? "You reached today's free Jerox AI limit. Try again tomorrow or add your own API key in Settings."
            case "ip_limit_reached":
                return serverMessage ?? "Daily limit reached for this network. Try again tomorrow or add your own API key in Settings."
            case "global_limit_reached":
                return serverMessage ?? "Jerox AI daily service limit has been reached. Try again after UTC midnight or add your own API key in Settings."
            default:
                return serverMessage ?? "Daily Jerox AI limit reached. Try again tomorrow or add your own API key in Settings."
            }
        }
        if status == 413 {
            return serverMessage ?? "Text is too long for the Jerox AI proxy."
        }
        if status == 504 {
            return "Jerox AI took too long to respond. Try again."
        }
        if status == 502 {
            return "Jerox AI is temporarily unavailable. Try again or add your own API key in Settings."
        }
        return serverMessage ?? "Jerox AI request failed (\(status))."
    }

    static func saveQuota(_ quota: JeroxProxyQuota, defaults: UserDefaults = .standard) {
        defaults.set(quota.day, forKey: quotaDayKey)
        defaults.set(quota.used, forKey: quotaUsedKey)
        defaults.set(quota.limit, forKey: quotaLimitKey)
        defaults.set(quota.remaining, forKey: quotaRemainingKey)
        defaults.set(quota.resetAt, forKey: quotaResetKey)
    }

    static func loadTodayQuota(defaults: UserDefaults = .standard, now: Date = Date()) -> JeroxProxyQuota? {
        let today = JeroxProxyQuota.utcDayString(now)
        guard defaults.string(forKey: quotaDayKey) == today else { return nil }
        let limit = defaults.integer(forKey: quotaLimitKey)
        guard limit > 0 else { return nil }
        return JeroxProxyQuota(
            day: today,
            used: defaults.integer(forKey: quotaUsedKey),
            limit: limit,
            remaining: max(0, defaults.integer(forKey: quotaRemainingKey)),
            resetAt: defaults.string(forKey: quotaResetKey) ?? ""
        )
    }

    static func send(
        baseURL: String,
        type: JeroxProxyRequestType,
        instructionOrQuestion: String,
        text: String
    ) async throws -> String {
        guard let url = chatEndpoint(baseURL: baseURL) else {
            throw AIError(message: "Enter a valid Jerox AI Proxy URL in Settings → Models.")
        }
        guard text.count <= 20_000 else {
            throw AIError(message: "Text is too long.")
        }
        guard let body = buildBody(type: type, instructionOrQuestion: instructionOrQuestion, text: text) else {
            throw AIError(message: "Could not build the Jerox AI request.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(installID(), forHTTPHeaderField: "X-Jerox-Install-ID")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0

        if let http, let quota = JeroxProxyQuota.parse(headers: http.allHeaderFields, body: data) {
            saveQuota(quota)
        }

        guard status == 200 else {
            throw AIError(message: errorMessage(status: status, data: data))
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = json["reply"] as? String else {
            throw AIError(message: "Jerox AI returned nothing.")
        }
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw AIError(message: "Jerox AI returned nothing.")
        }
        return cleaned
    }
}

enum JeroxProxyCheck {
    static func run() {
        // 1. Resolution order: local > user key > proxy > none
        req(
            JeroxProxy.resolveTarget(
                preferredService: "openrouter",
                hasLocalModel: true,
                userAPIKey: "placeholder-key",
                proxyEnabled: true,
                proxyURL: "https://proxy.example.invalid"
            ) == .local,
            "local model takes priority over key and proxy"
        )
        req(
            JeroxProxy.resolveTarget(
                preferredService: "openai",
                hasLocalModel: false,
                userAPIKey: "placeholder-key",
                proxyEnabled: true,
                proxyURL: "https://proxy.example.invalid"
            ) == .userKey(service: "openai"),
            "user key takes priority over proxy"
        )
        req(
            JeroxProxy.resolveTarget(
                preferredService: "openrouter",
                hasLocalModel: false,
                userAPIKey: "  \n ",
                proxyEnabled: true,
                proxyURL: "https://proxy.example.invalid/"
            ) == .proxy(baseURL: "https://proxy.example.invalid"),
            "proxy used when opted in without local model or key"
        )
        req(
            JeroxProxy.resolveTarget(
                preferredService: "openrouter",
                hasLocalModel: false,
                userAPIKey: "",
                proxyEnabled: false,
                proxyURL: "https://proxy.example.invalid"
            ) == .none,
            "proxy disabled by default"
        )

        req(
            JeroxProxy.resolveTarget(
                preferredService: "local",
                hasLocalModel: false,
                userAPIKey: "placeholder-key",
                proxyEnabled: true,
                proxyURL: "https://proxy.example.invalid"
            ) == .none,
            "on this Mac never goes online"
        )

        // 2. Endpoint normalization
        req(JeroxProxy.normalizedBaseURL("http://proxy.example.invalid") == nil, "no plain http")
        req(JeroxProxy.normalizedBaseURL("http://localhost:8787") != nil, "local test server")
        req(
            JeroxProxy.chatEndpoint(baseURL: "https://proxy.example.invalid///")?.absoluteString
                == "https://proxy.example.invalid/v1/chat",
            "chat endpoint trims trailing slashes"
        )
        req(JeroxProxy.normalizedBaseURL("ftp://bad.invalid") == nil, "reject non-http scheme")

        // 3. Payload builder
        let rewriteBody = JeroxProxy.buildBody(type: .rewrite, instructionOrQuestion: "Fix", text: "Hi")!
        let rewriteObj = try! JSONSerialization.jsonObject(with: rewriteBody) as! [String: Any]
        req(rewriteObj["type"] as? String == "rewrite", "rewrite type set")
        req(rewriteObj["stream"] as? Bool == false, "stream defaults to false")

        let askBody = JeroxProxy.buildBody(type: .askImage, instructionOrQuestion: "What?", text: "OCR")!
        let askObj = try! JSONSerialization.jsonObject(with: askBody) as! [String: Any]
        req(askObj["type"] as? String == "ask_image", "ask_image type set")
        req(askObj["question"] as? String == "What?", "ask_image question set")

        // 4. Quota header parsing
        let quota = JeroxProxyQuota.parse(
            headers: [
                "X-Jerox-Quota-Used": "3",
                "X-Jerox-Quota-Limit": "25",
                "X-Jerox-Quota-Remaining": "22",
                "X-Jerox-Quota-Reset": "2026-12-26T00:00:00.000Z",
            ],
            body: nil
        )
        req(quota?.used == 3 && quota?.limit == 25 && quota?.remaining == 22, "quota headers parse")
        req(quota?.statusText == "(22 of 25 left today)", "quota status text")

        // 5. Limit error formatting
        let limitJSON = Data(#"{"error":{"code":"user_limit_reached","message":"Limit hit"}}"#.utf8)
        req(JeroxProxy.errorMessage(status: 429, data: limitJSON) == "Limit hit", "429 message preserved")
        req(
            JeroxProxy.errorMessage(status: 502, data: Data()).contains("temporarily unavailable"),
            "502 friendly message"
        )
    }
}
