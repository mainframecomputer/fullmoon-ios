// Created by Sébastien DAGUIN

import Foundation
import Noctis
import SwiftData

@MainActor
final class NoctisIdentitySession {
    private var threadID: UUID?
    private var personalContext = ""

    func prepare(
        _ service: any AIModelService, for thread: UUID, in context: ModelContext,
        forceReset: Bool, history: () -> [AIChatMessage]
    ) async throws {
        let personal = try NoctisUserIdentity.promptContext(in: context)
        guard forceReset || threadID != thread || personalContext != personal else { return }
        let messages = history()
        let contextualHistory = personal.isEmpty ? messages : [.init(role: .system, content: personal)] + messages
        try await service.resetConversation(history: contextualHistory)
        // Retain the exact context sent, even if the profile changes during the await.
        personalContext = personal
        threadID = thread
    }
}
