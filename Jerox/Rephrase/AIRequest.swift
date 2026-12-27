import Foundation

func requestAI(
    instruction: String,
    text: String,
    proxyType: JeroxProxyRequestType = .rewrite
) async throws -> String {
    let preferred = UserDefaults.standard.string(forKey: "aiProvider") ?? AIService.openrouter.rawValue
    let key = preferred == AIService.local.rawValue ? "" : APIKey.read(preferred)
    let proxyEnabled = UserDefaults.standard.bool(forKey: JeroxProxy.enabledKey)
    let proxyURL = UserDefaults.standard.string(forKey: JeroxProxy.urlKey) ?? ""

    let target = JeroxProxy.resolveTarget(
        preferredService: preferred,
        hasLocalModel: SpeechCatalog.activeRephrase != nil,
        userAPIKey: key,
        proxyEnabled: proxyEnabled,
        proxyURL: proxyURL
    )

    let directInstruction = (proxyType == .askImage)
        ? "Answer clearly and concisely based only on the circled screen text. Start directly with the answer."
        : instruction
    let directText = (proxyType == .askImage)
        ? "Question: \(instruction)\n\nCircled text:\n\(text)"
        : text

    switch target {
    case .local:
        guard let model = SpeechCatalog.activeRephrase else {
            throw AIError(message: "Download an offline model in Settings → Models.")
        }
        guard PackStore.shared.isInstalled("llama") else {
            await MainActor.run { PackStore.shared.install("llama") }
            throw AIError(message: "Getting the offline engine. Try again in a moment.")
        }
        guard directText.count <= 8_000 else { throw AIError(message: "Text is too long for the offline model.") }
        return try await LlamaEngine.shared.rewrite(instruction: directInstruction, text: directText, model: model.file)
    case .proxy(let baseURL):
        return try await JeroxProxy.send(
            baseURL: baseURL,
            type: proxyType,
            instructionOrQuestion: instruction,
            text: text
        )
    case .none:
        if preferred == AIService.local.rawValue {
            throw AIError(message: "Download an offline model in Settings → Models.")
        }
        let title = AIService(rawValue: preferred)?.title ?? "AI"
        throw AIError(message: "Add a \(title) key or enable Jerox AI Proxy in Settings → Models.")
    case .userKey(let service):
        let title = AIService(rawValue: service)?.title ?? "AI"
        guard directText.count <= 20_000 else { throw AIError(message: "Text is too long.") }
        guard let call = aiCall(service: service, model: savedAIModel(service: service), key: key, instruction: directInstruction, text: directText),
              let url = URL(string: call.url) else {
            throw AIError(message: "Could not build the request.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        for (field, value) in call.headers { request.setValue(value, forHTTPHeaderField: field) }
        request.httpBody = call.body
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw AIError(message: aiErrorMessage(data: data, status: status, service: service)) }
        guard let reply = aiReply(service: service, data: data) else {
            throw AIError(message: "\(title) returned nothing.")
        }
        return reply
    }
}
