// Created by Sébastien DAGUIN

import Foundation
import Noctis

/// A turn keeps its chosen effort across tool calls and retries, even if the preference changes.
struct NoctisReasoningRequest: Codable, Equatable, Sendable {
    let requested: ReasoningEffort
    let resolved: ReasoningEffort

    init(selection: ReasoningEffort, prompt: String) {
        requested = selection
        resolved = selection.resolved(for: prompt)
    }
}

enum NoctisReasoningPreference {
    static let key = "noctis.reasoningEffort"

    static func load(from defaults: UserDefaults) -> ReasoningEffort {
        defaults.string(forKey: key).flatMap(ReasoningEffort.init(rawValue:)) ?? .automatic
    }

    static func save(_ effort: ReasoningEffort, to defaults: UserDefaults) {
        defaults.set(effort.rawValue, forKey: key)
    }
}
