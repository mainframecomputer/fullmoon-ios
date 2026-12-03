// Created by Sébastien DAGUIN

import Foundation
import Observation

enum FeedbackReason: String, CaseIterable, Sendable {
    case incorrect, incomplete, invented, sources, misunderstood, instructions
    case repetitive, offensive, dangerous, discriminatory, privacy, other

    var title: String {
        NSLocalizedString("reason." + rawValue, tableName: "Feedback", comment: "Report category")
    }
}

struct FeedbackDraft {
    static let commentLimit = 1_000
    static let excerptLimit = 2_000

    let reference = UUID()
    var reason: FeedbackReason?
    var comment = ""
    private(set) var includesContent = false
    var question = ""
    var answer = ""

    mutating func setSharing(_ enabled: Bool, question: String?, answer: String) {
        includesContent = enabled
        self.question = enabled ? String((question ?? "").unicodeScalars.prefix(Self.excerptLimit)) : ""
        self.answer = enabled ? String(answer.unicodeScalars.prefix(Self.excerptLimit)) : ""
    }

    func report(metadata: FeedbackMetadata) -> FeedbackReport? {
        guard let reason else { return nil }
        return FeedbackReport(
            id: reference.uuidString.lowercased(), reason: reason,
            comment: Self.trimmed(comment, limit: Self.commentLimit),
            includesConversationContent: includesContent,
            userPrompt: includesContent ? Self.trimmed(question, limit: Self.excerptLimit) : nil,
            assistantResponse: includesContent ? Self.trimmed(answer, limit: Self.excerptLimit) : nil,
            metadata: metadata
        )
    }

    private static func trimmed(_ text: String, limit: Int) -> String? {
        let value = String(text.unicodeScalars.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

struct FeedbackMetadata: Equatable, Sendable {
    var locale: String
    var appVersion: String?
    var buildNumber: String?
    var modelIdentifier: String?
    var usedTools: [String] = []
}

struct FeedbackReport: Equatable, Sendable {
    let id: String
    let reason: FeedbackReason
    let comment: String?
    let includesConversationContent: Bool
    let userPrompt: String?
    let assistantResponse: String?
    let metadata: FeedbackMetadata
}

enum FeedbackDelivery: Sendable { case created, previouslyReceived }

protocol FeedbackRepository: Sendable {
    func submit(_ report: FeedbackReport) async throws -> FeedbackDelivery
}

@MainActor @Observable
final class FeedbackSubmission {
    enum State: Equatable {
        case idle, editing, submitting, success(String, FeedbackDelivery), failure
    }

    private(set) var state = State.idle
    func begin() { if state == .idle { state = .editing } }

    func submit(_ report: FeedbackReport, using repository: any FeedbackRepository) async {
        guard state == .editing || state == .failure else { return }
        state = .submitting
        do {
            try Task.checkCancellation()
            let delivery = try await repository.submit(report)
            try Task.checkCancellation()
            state = .success(report.id, delivery)
        } catch {
            state = Task.isCancelled ? .editing : .failure
        }
    }
}

enum NoctisSupport {
    static let email = "sebdgn@sebastiendaguin.com"

    static func mailURL(subject: String) -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [URLQueryItem(name: "subject", value: subject)]
        return components.url
    }
}
