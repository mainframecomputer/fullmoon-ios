// Created by Sébastien DAGUIN

import Foundation
import Observation

/// Each window owns its pending request. Approval applies only to the displayed operation.
@MainActor @Observable
final class NoctisWebConsent {
    enum Kind { case search, links }

    struct Request: Identifiable {
        let id = UUID()
        let kind: Kind
        let text: String
    }

    private(set) var pending: Request?
    @ObservationIgnored private var decision: CheckedContinuation<Void, Error>?

    func request(_ kind: Kind, text: String) async throws {
        try Task.checkCancellation()
        guard pending == nil else { throw CancellationError() }
        let request = Request(kind: kind, text: text)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                guard !Task.isCancelled else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                decision = continuation
                pending = request
            }
        } onCancel: {
            Task { @MainActor in self.resolve(request.id, allow: false) }
        }
        try Task.checkCancellation()
    }

    func resolve(_ id: UUID, allow: Bool) {
        guard pending?.id == id else { return }
        let continuation = decision
        pending = nil
        decision = nil
        if allow { continuation?.resume() } else { continuation?.resume(throwing: CancellationError()) }
    }

    // The pinned Noctis dispatcher can open HTTPS links detected in the current prompt,
    // or links returned by a search in the same turn. Preview the former before generation.
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    func authorizeLinks(in prompt: String) async throws {
        guard prompt.utf8.count <= 65_536 else { return } // Noctis excludes longer prompts from URL discovery.
        guard let detector = Self.detector else { throw CancellationError() }
        let range = NSRange(prompt.startIndex..., in: prompt)
        let links = detector.matches(in: prompt, range: range).prefix(32).compactMap { match -> String? in
            guard let url = match.url, url.scheme?.lowercased() == "https" else { return nil }
            return url.absoluteString
        }
        if !links.isEmpty { try await request(.links, text: links.joined(separator: "\n")) }
    }
}
