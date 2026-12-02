// Created by Sébastien DAGUIN

import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import MessageUI
#endif

struct NoctisReportView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    let message: Message
    let activity: NoctisResponseActivity?
    @State private var draft = FeedbackDraft()
    @State private var opening = false
    @State private var handedOff = false
    @State private var status: LocalizedStringKey?
    #if os(iOS)
    @State private var composer: ReportEmail?
    #endif

    var body: some View {
        NavigationStack {
            Form {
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
                    Text(verbatim: NoctisSupport.email).textSelection(.enabled)
                    if let body = reportBody {
                        DisclosureGroup {
                            Text(verbatim: body).textSelection(.enabled)
                            Button {
                                #if os(macOS)
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(body, forType: .string)
                                #else
                                UIPasteboard.general.setItems(
                                    [[UTType.plainText.identifier: body]],
                                    options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(120)]
                                )
                                #endif
                                status = "copied"
                            } label: { Text("copy", tableName: "Feedback") }
                        } label: { Text("preview", tableName: "Feedback") }
                    }
                    Button(action: compose) { Text("compose", tableName: "Feedback") }
                        .disabled(draft.reason == nil || opening || handedOff)
                    if let status { Text(status, tableName: "Feedback") }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(Text("title", tableName: "Feedback"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.button.close") { dismiss() }
                }
            }
        }
        #if os(iOS)
        .sheet(item: $composer) { email in
            ReportMailComposer(email: email) { result in
                composer = nil
                switch result {
                case .sent:
                    handedOff = true
                    status = "handedOff"
                case .saved: status = "saved"
                case .cancelled: status = nil
                default: status = "unavailable"
                }
            }
        }
        #endif
        .noctisAppLock()
    }

    private func field(_ key: LocalizedStringKey, value: Binding<String>, limit: Int) -> some View {
        VStack(alignment: .leading) {
            Text(key, tableName: "Feedback").font(.subheadline)
            let limited = Binding(get: { value.wrappedValue }, set: { value.wrappedValue = String($0.prefix(limit)) })
            TextField(text: limited, axis: .vertical) { Text(key, tableName: "Feedback") }
                .lineLimit(2...6)
        }
    }

    private func setSharing(_ enabled: Bool) {
        let question = enabled ? message.thread?.messages.first {
            $0.role == .user && $0.id == activity?.questionID
        } : nil
        draft.setSharing(enabled, question: question?.content, answer: enabled ? message.content : "")
    }

    private var reportBody: String? {
        var details = [Bundle.main.preferredLocalizations.first].compactMap { $0 }
        if let version = activity?.appVersion { details.append("Noctis Chat " + version) }
        if let build = activity?.buildNumber { details.append("Build " + build) }
        if let model = activity?.modelIdentifier { details.append(model) }
        let allowed = ["web_search", "web_open", "readFile", "listFiles", "searchCode"]
        let tools = Set(activity?.tools.map(\.name) ?? []).intersection(allowed).sorted()
        if !tools.isEmpty { details.append(tools.joined(separator: ", ")) }
        return draft.body(technicalDetails: details)
    }

    private func compose() {
        guard !opening, let body = reportBody else { return }
        let subject = String(localized: "subject", table: "Feedback") + " " + draft.reference.uuidString
        #if os(iOS)
        if MFMailComposeViewController.canSendMail() {
            composer = ReportEmail(subject: subject, body: body)
            return
        }
        #endif
        guard let url = NoctisSupport.mailURL(subject: subject, body: body) else { status = "unavailable"; return }
        opening = true
        openURL(url) { accepted in
            opening = false
            status = accepted ? "opened" : "unavailable"
        }
    }
}

#if os(iOS)
private struct ReportEmail: Identifiable {
    let id = UUID()
    let subject: String
    let body: String
}

private struct ReportMailComposer: UIViewControllerRepresentable {
    let email: ReportEmail
    let finished: (MFMailComposeResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(finished: finished) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([NoctisSupport.email])
        controller.setSubject(email.subject)
        controller.setMessageBody(email.body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let finished: (MFMailComposeResult) -> Void

        init(finished: @escaping (MFMailComposeResult) -> Void) { self.finished = finished }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult,
                                   error: Error?) {
            finished(error == nil ? result : .failed)
        }
    }
}
#endif

#if DEBUG
struct NoctisFeedbackPreview: View {
    @State private var showsReport = true
    @State private var reply = Message(role: .assistant, content: "Synthetic answer for interface testing.")

    var body: some View {
        MessageView(message: reply)
            .sheet(isPresented: $showsReport) { NoctisReportView(message: reply, activity: nil) }
    }
}

#Preview("Report · Accessibility") {
    NoctisFeedbackPreview()
        .environment(AppManager())
        .environment(NoctisLockController())
        .dynamicTypeSize(.accessibility2)
}
#endif
