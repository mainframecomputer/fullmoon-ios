// Created by Sébastien DAGUIN

import Foundation
import Noctis

extension ChatView.ViewModel {
    var hasMeaningfulPrompt: Bool { prompt.contains { !$0.isWhitespace } }
    var isInputEnabled: Bool { isConnected && !isLoading }

    var connectionMessage: LocalizedStringResource {
        guard isLoading else { return "chat.connection.status.disconnected" }
        switch loadPhase {
        case .downloading: return "chat.connection.status.downloading"
        case .loading: return "chat.connection.status.loading"
        case .ready: return "chat.connection.status.ready"
        }
    }

    func chatTitle(for thread: Thread?) -> String {
        thread?.title ?? thread?.messages.min { $0.timestamp < $1.timestamp }.map { String($0.content.prefix(70)) }
            ?? String(localized: "chats.default_title")
    }

    #if os(iOS)
    static func fallbackReason(for availability: IOSFoundationModelsAvailability) -> LocalizedStringResource? {
        switch availability {
        case .available: nil
        case .requiresIOS26: "model.fallback.requires_ios26"
        case .frameworkUnavailable: "model.fallback.framework_unavailable"
        case .appleIntelligenceNotEnabled: "model.fallback.apple_intelligence_disabled"
        case .deviceNotEligible: "model.fallback.device_ineligible"
        case .modelNotReady: "model.fallback.model_not_ready"
        case .unknown: "model.fallback.unknown"
        }
    }
    #endif
}
