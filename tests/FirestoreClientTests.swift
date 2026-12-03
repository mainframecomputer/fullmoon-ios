// Created by Sébastien DAGUIN
// Integration fixture for the Firestore Apple SDK and the local demo emulator.

import FirebaseCore
import FirebaseFirestore
import Foundation

@main
enum FirestoreClientTests {
    static func main() async throws {
        let options = FirebaseOptions(googleAppID: "1:123456789:ios:1234567890abcdef", gcmSenderID: "123456789")
        options.projectID = "demo-noctis-feedback"
        options.apiKey = "A" + String(repeating: "0", count: 38)
        FirebaseApp.configure(name: "NoctisEmulator", options: options)
        let firestore = Firestore.firestore(app: FirebaseApp.app(name: "NoctisEmulator")!)
        let settings = firestore.settings
        settings.cacheSettings = MemoryCacheSettings()
        settings.host = "127.0.0.1:18641"
        settings.isSSLEnabled = false
        firestore.settings = settings
        let repository = FirestoreFeedbackRepository(database: firestore)
        var draft = FeedbackDraft()
        draft.reason = .incomplete
        let report = draft.report(metadata: FeedbackMetadata(locale: "fr"))!
        let first = try await repository.submit(report)
        let retry = try await repository.submit(report)
        precondition(first == .created && retry == .previouslyReceived)
        let base = "http://127.0.0.1:18641/v1/projects/demo-noctis-feedback/databases/(default)/documents"
        let url = URL(string: base + "/feedback_receipts/" + report.id)!
        let (data, response) = try await URLSession.shared.data(from: url)
        precondition((response as? HTTPURLResponse)?.statusCode == 200)
        let document = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        precondition(Set((document["fields"] as! [String: Any]).keys) == ["createdAt", "expiresAt"])
        try await repository.setEmulatorNetwork(enabled: false)
        var offlineDraft = FeedbackDraft()
        offlineDraft.reason = .other
        let offlineReport = offlineDraft.report(metadata: FeedbackMetadata(locale: "en"))!
        do {
            _ = try await repository.submit(offlineReport)
            preconditionFailure("An offline report cannot receive a server acknowledgement")
        } catch { }
        try await repository.setEmulatorNetwork(enabled: true)
        try await Task.sleep(for: .seconds(3))
        let missing = URL(string: base + "/feedback_receipts/" + offlineReport.id)!
        let (_, offlineResponse) = try await URLSession.shared.data(from: missing)
        precondition((offlineResponse as? HTTPURLResponse)?.statusCode == 404)
        print("Firestore Apple SDK passed: server receipt, idempotent retry and no silent submission after reconnection.")
    }
}


private extension FirestoreFeedbackRepository {
    func setEmulatorNetwork(enabled: Bool) async throws {
        let local = Firestore.firestore(app: FirebaseApp.app(name: "NoctisEmulator")!)
        if enabled {
            try await local.enableNetwork()
        } else {
            try await local.disableNetwork()
        }
    }
}
