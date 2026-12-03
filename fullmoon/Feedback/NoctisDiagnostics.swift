// Created by Sébastien DAGUIN

import SwiftUI

enum FeedbackEvent: String {
    case positive = "feedback_positive"
    case negative = "feedback_negative"
    case opened = "feedback_form_opened"
    case submitted = "feedback_submitted"
    case failed = "feedback_submission_failed"
    case cancelled = "feedback_cancelled"
}

@MainActor @Observable
final class NoctisDiagnostics {
    enum Option: String { case usage, crashes, performance }
    private let defaults: UserDefaults
    private let apply: (Option, Bool) -> Void
    private let recordFailure: () -> Void
    private let record: (FeedbackEvent) -> Void
    private(set) var enabled: Set<Option>

    init(defaults: UserDefaults = .standard, apply: @escaping (Option, Bool) -> Void,
         recordFailure: @escaping () -> Void = {}, record: @escaping (FeedbackEvent) -> Void) {
        self.defaults = defaults
        self.apply = apply
        self.recordFailure = recordFailure
        self.record = record
        enabled = Set([Option.usage, .crashes, .performance].filter { defaults.bool(forKey: "privacy." + $0.rawValue) })
    }

    func set(_ option: Option, enabled value: Bool) {
        if value { enabled.insert(option) } else { enabled.remove(option) }
        defaults.set(value, forKey: "privacy." + option.rawValue)
        apply(option, value)
    }

    func event(_ event: FeedbackEvent) {
        if event == .failed && enabled.contains(.crashes) { recordFailure() }
        if enabled.contains(.usage) { record(event) }
    }
}

extension EnvironmentValues {
    @Entry var feedbackRepository: (any FeedbackRepository)?
    @Entry var noctisDiagnostics: NoctisDiagnostics?
}
