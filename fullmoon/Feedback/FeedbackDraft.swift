// Created by Sébastien DAGUIN

import Foundation

enum FeedbackReason: String, CaseIterable {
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
    let createdAt = Date()
    var reason: FeedbackReason?
    var comment = ""
    private(set) var includesContent = false
    var question = ""
    var answer = ""

    mutating func setSharing(_ enabled: Bool, question: String?, answer: String) {
        includesContent = enabled
        self.question = enabled ? String((question ?? "").prefix(Self.excerptLimit)) : ""
        self.answer = enabled ? String(answer.prefix(Self.excerptLimit)) : ""
    }

    func body(technicalDetails: [String]) -> String? {
        guard let reason else { return nil }
        var lines = ["Noctis Chat · v1", "Ref. " + reference.uuidString, createdAt.ISO8601Format(), reason.title]
        lines += technicalDetails
        func append(_ key: String, _ text: String, limit: Int) {
            let value = String(text.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { return }
            lines += ["", NSLocalizedString(key, tableName: "Feedback", comment: "Email field"), value]
        }
        append("comment", comment, limit: Self.commentLimit)
        if includesContent {
            append("question", question, limit: Self.excerptLimit)
            append("answer", answer, limit: Self.excerptLimit)
        }
        return lines.joined(separator: "\n")
    }
}

enum NoctisSupport {
    static let email = "sebdgn@sebastiendaguin.com"

    static func mailURL(subject: String, body: String = "") -> URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = email
        components.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return components.url
    }
}
