// Created by Sébastien DAGUIN

import SwiftUI

struct NoctisReportView: View {
    @Environment(NoctisCloudSync.self) private var cloud
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.feedbackRepository) private var repository
    @Environment(\.noctisDiagnostics) private var diagnostics
    let message: Message
    let activity: NoctisResponseActivity?
    @State private var draft = FeedbackDraft()
    @State private var submission = FeedbackSubmission()
    @State private var task: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                if typeSize.isAccessibilitySize {
                    Text("title", tableName: "Feedback")
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                if case let .success(reference, delivery) = submission.state {
                    Section {
                        Label { Text("received", tableName: "Feedback") } icon: {
                            Image(systemName: "checkmark.circle")
                        }
                        if delivery == .previouslyReceived { Text("alreadyReceived", tableName: "Feedback") }
                        Text("reference", tableName: "Feedback").font(.headline)
                        Text(verbatim: reference).textSelection(.enabled)
                        Text("deletion", tableName: "Feedback")
                        Text(verbatim: NoctisSupport.email).textSelection(.enabled)
                    }
                } else {
                    editing
                        .disabled(submission.state == .submitting)
                    Section {
                        if submission.state == .submitting {
                            ProgressView { Text("sending", tableName: "Feedback") }
                            Text("sending.detail", tableName: "Feedback").font(.footnote)
                            Text(verbatim: draft.reference.uuidString.lowercased()).textSelection(.enabled)
                        } else {
                            Button(action: submit) { Text("send", tableName: "Feedback") }
                                .disabled(draft.reason == nil || cloud.isGenerating)
                        }
                        if submission.state == .failure {
                            Text("failure", tableName: "Feedback").foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(typeSize.isAccessibilitySize ? Text(verbatim: "") : Text("title", tableName: "Feedback"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if case .success = submission.state {
                        Button("common.button.close") { dismiss() }
                    } else {
                        Button("common.button.cancel") {
                            task?.cancel()
                            dismiss()
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(submission.state == .submitting)
        .onAppear {
            if submission.state == .idle {
                submission.begin()
                diagnostics?.event(.opened)
            }
        }
        .onDisappear {
            task?.cancel()
            if case .success = submission.state { return }
            diagnostics?.event(.cancelled)
        }
        .noctisAppLock()
    }

    @ViewBuilder private var editing: some View {
        Section {
            Text("description", tableName: "Feedback")
            Picker(selection: $draft.reason) {
                Text("choose", tableName: "Feedback").tag(nil as FeedbackReason?)
                ForEach(FeedbackReason.allCases, id: \.self) { reason in
                    Text(verbatim: reason.title).tag(Optional(reason))
                }
            } label: { Text("category", tableName: "Feedback") }
            field("comment", value: $draft.comment, limit: FeedbackDraft.commentLimit)
        }

        Section {
            Toggle(isOn: Binding(get: { draft.includesContent }, set: setSharing)) {
                Text("include", tableName: "Feedback")
            }
            if draft.includesContent {
                Text("redact", tableName: "Feedback").font(.footnote)
                field("question", value: $draft.question, limit: FeedbackDraft.excerptLimit)
                field("answer", value: $draft.answer, limit: FeedbackDraft.excerptLimit)
            }
        }

        Section {
            Text("destination", tableName: "Feedback")
            if let report = draft.report(metadata: metadata) {
                DisclosureGroup {
                    Text(verbatim: report.reason.title)
                    if let comment = report.comment { detail("comment", comment) }
                    if let question = report.userPrompt { detail("question", question) }
                    if let answer = report.assistantResponse { detail("answer", answer) }
                    if let model = report.metadata.modelIdentifier { detail("model", model) }
                    if let version = report.metadata.appVersion { detail("version", version) }
                    if let build = report.metadata.buildNumber { detail("build", build) }
                    detail("language", report.metadata.locale)
                    if !report.metadata.usedTools.isEmpty {
                        detail("tools", report.metadata.usedTools.joined(separator: ", "))
                    }
                } label: { Text("preview", tableName: "Feedback") }
            }
        }
    }

    private func field(_ key: LocalizedStringKey, value: Binding<String>, limit: Int) -> some View {
        VStack(alignment: .leading) {
            Text(key, tableName: "Feedback").font(.subheadline)
            let limited = Binding(get: { value.wrappedValue }, set: {
                value.wrappedValue = String($0.unicodeScalars.prefix(limit))
            })
            TextField("", text: limited, axis: .vertical)
                .accessibilityLabel(Text(key, tableName: "Feedback"))
                .lineLimit(2...6)
        }
    }

    private func setSharing(_ enabled: Bool) {
        let question = enabled ? message.thread?.messages.first {
            $0.role == .user && $0.id == activity?.questionID
        } : nil
        draft.setSharing(enabled, question: question?.content, answer: enabled ? message.content : "")
    }

    private var metadata: FeedbackMetadata {
        let known = ["web_search", "web_open", "readFile", "listFiles", "searchCode"]
        return FeedbackMetadata(
            locale: Bundle.main.preferredLocalizations.first == "fr" ? "fr" : "en",
            appVersion: activity?.appVersion, buildNumber: activity?.buildNumber,
            modelIdentifier: activity?.modelIdentifier,
            usedTools: Set(activity?.tools.map(\.name) ?? []).intersection(known).sorted()
        )
    }

    private func detail(_ key: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading) {
            Text(key, tableName: "Feedback").font(.caption).foregroundStyle(.secondary)
            Text(verbatim: value).textSelection(.enabled)
        }
    }

    private func submit() {
        guard task == nil, !cloud.isGenerating, let report = draft.report(metadata: metadata) else { return }
        task = Task {
            defer { task = nil }
            await submission.submit(report, using: repository ?? UnavailableFeedbackRepository())
            guard !Task.isCancelled else { return }
            if case .success = submission.state {
                diagnostics?.event(.submitted)
            } else {
                diagnostics?.event(.failed)
            }
        }
    }
}

private struct UnavailableFeedbackRepository: FeedbackRepository {
    func submit(_ report: FeedbackReport) async throws -> FeedbackDelivery {
        throw URLError(.resourceUnavailable)
    }
}

#if DEBUG
struct NoctisFeedbackPreview: View {
    @State private var showsReport = true
    @State private var reply = Message(role: .assistant, content: "Synthetic answer for interface testing.")

    var body: some View {
        MessageView(message: reply)
            .sheet(isPresented: $showsReport) {
                NoctisReportView(message: reply, activity: nil)
                    .environment(\.feedbackRepository, PreviewRepository())
            }
    }

    private struct PreviewRepository: FeedbackRepository {
        func submit(_ report: FeedbackReport) async throws -> FeedbackDelivery { .created }
    }
}

#Preview("Report · Accessibility") {
    NoctisFeedbackPreview()
        .environment(AppManager())
        .environment(NoctisLockController())
        .environment(NoctisCloudSync())
        .dynamicTypeSize(.accessibility2)
}
#endif
