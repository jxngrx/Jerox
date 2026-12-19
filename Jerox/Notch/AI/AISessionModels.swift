import Foundation
import SwiftUI

enum AISessionProvider: String, CaseIterable, Identifiable, Sendable {
    case claude = "Claude"
    case codex = "Codex"
    case antigravity = "Antigravity"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .claude: "sparkle"
        case .codex: "terminal.fill"
        case .antigravity: "aqi.medium"
        }
    }

    var accent: Color {
        switch self {
        case .claude: Color(red: 0.92, green: 0.50, blue: 0.32)
        case .codex: Color(red: 0.30, green: 0.78, blue: 0.62)
        case .antigravity: Color(red: 0.38, green: 0.66, blue: 1.0)
        }
    }

    var canReplyDirectly: Bool {
        switch self {
        case .claude, .codex: true
        case .antigravity: false
        }
    }
}

struct AISessionMessage: Identifiable, Equatable, Sendable {
    let id: String
    let role: Role
    let text: String
    let stepSummary: String?
    let stepCount: Int

    enum Role: String, Sendable {
        case user
        case assistant
    }
}

struct AISession: Identifiable, Equatable, Sendable {
    let id: String
    let sessionID: String
    let provider: AISessionProvider
    let title: String
    let projectName: String
    let cwd: String?
    let fileURL: URL
    let lastUpdated: Date
    let isActive: Bool
    let isThinking: Bool
    let totalSteps: Int
    let inputTokens: Int
    let outputTokens: Int
    let messages: [AISessionMessage]
    let statusLine: String
}
