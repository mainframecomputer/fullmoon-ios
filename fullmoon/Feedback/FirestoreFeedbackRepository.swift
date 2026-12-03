// Created by Sébastien DAGUIN

import FirebaseCore
import FirebaseFirestore
#if os(iOS)
import FirebasePerformance
#endif
import Foundation
import os

actor FirestoreFeedbackRepository: FeedbackRepository {
    private var database: Firestore?

    init(database: Firestore? = nil) { self.database = database }

    func submit(_ report: FeedbackReport) async throws -> FeedbackDelivery {
        let store = try configuredDatabase()
        #if os(iOS)
        let trace = NoctisFirebase.submissionTrace()
        defer { trace?.stop() }
        #endif
        let receipt = store.collection("feedback_receipts").document(report.id)
        let document = store.collection("feedback_reports").document(report.id)
        let gate = store.collection("feedback_limits").document("intake")
        let options = TransactionOptions()
        options.maxAttempts = 1
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<FeedbackDelivery, Error>) in
                store.runTransaction(with: options, block: { transaction, errorPointer in
                    do {
                        guard !cancelled.withLock({ $0 }) else { throw CancellationError() }
                        if try transaction.getDocument(receipt).exists { return true }
                        guard !cancelled.withLock({ $0 }) else { throw CancellationError() }
                        let expiry = Timestamp(date: Date.now.addingTimeInterval(90 * 86_400))
                        let stamp = FieldValue.serverTimestamp()
                        var data: [String: Any] = [
                            "id": report.id, "schemaVersion": 1, "reason": report.reason.rawValue,
                            "includesConversationContent": report.includesConversationContent,
                            "status": "pending", "createdAt": stamp, "expiresAt": expiry,
                            "usedTools": report.metadata.usedTools, "locale": report.metadata.locale
                        ]
                        data["comment"] = report.comment
                        data["userPrompt"] = report.userPrompt
                        data["assistantResponse"] = report.assistantResponse
                        data["modelIdentifier"] = report.metadata.modelIdentifier
                        data["appVersion"] = report.metadata.appVersion
                        data["buildNumber"] = report.metadata.buildNumber
                        transaction.setData(data, forDocument: document)
                        transaction.setData(["createdAt": stamp, "expiresAt": expiry], forDocument: receipt)
                        transaction.setData(["updatedAt": stamp, "lastID": report.id], forDocument: gate)
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                    return false
                }, completion: { result, error in
                    if let error { continuation.resume(throwing: error) } else if let exists = result as? Bool {
                        continuation.resume(returning: exists ? .previouslyReceived : .created)
                    } else { continuation.resume(throwing: URLError(.badServerResponse)) }
                })
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    private func configuredDatabase() throws -> Firestore {
        if let database { return database }
        guard FirebaseApp.app() != nil else { throw URLError(.resourceUnavailable) }
        let store = Firestore.firestore()
        let settings = store.settings
        settings.cacheSettings = MemoryCacheSettings()
        store.settings = settings
        database = store
        return store
    }
}
