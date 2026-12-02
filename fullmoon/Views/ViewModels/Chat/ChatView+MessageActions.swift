//
//  ChatView+MessageActions.swift
//  fullmoon
//
//  Created by Sébastien DAGUIN
//

import Noctis
import SwiftData
import SwiftUI

extension ChatView.ViewModel {
    struct GenerationRequest: Sendable {
        let questionID: UUID
        let prompt: String
        let reasoning: NoctisReasoningRequest
        let submittedAt: ContinuousClock.Instant
        let startedAt = Date()

        var initialActivity: NoctisResponseActivity {
            var activity = NoctisResponseActivity(startedAt: startedAt, reasoningRequest: reasoning)
            activity.questionID = questionID
            activity.appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            activity.buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            return activity
        }
    }

    // MARK: - In-Place Regeneration & Retrying

    /// Regenerate an assistant message in place within the current conversation
    func regenerate(_ message: Message, in thread: Thread, context: ModelContext, preservingReasoning: Bool = false) {
        guard !isSending, isConnected else { return }
        let submittedAt = ContinuousClock.now
        let sorted = thread.sortedMessages
        guard let index = sorted.firstIndex(where: { $0.id == message.id }) else { return }

        let userMessage: Message
        let historyMessages: ArraySlice<Message>

        if message.role == .assistant {
            guard let userIndex = sorted[..<index].lastIndex(where: { $0.role == .user }) else { return }
            userMessage = sorted[userIndex]
            historyMessages = sorted[..<userIndex]
        } else {
            userMessage = message
            historyMessages = sorted[..<index]
        }

        let targetResponse: Message
        if message.role == .assistant {
            targetResponse = message
        } else if index + 1 < sorted.count, sorted[index + 1].role == .assistant {
            targetResponse = sorted[index + 1]
        } else {
            targetResponse = Message(role: .assistant, content: "")
            context.insert(targetResponse)
            thread.messages.append(targetResponse)
        }
        let previousReasoning = preservingReasoning
            ? NoctisResponseActivity.decode(targetResponse.activityData)?.reasoningRequest : nil
        let reasoning = previousReasoning
            ?? NoctisReasoningRequest(selection: reasoningEffort, prompt: userMessage.content)
        prepareForRegeneration(targetResponse)
        let request = GenerationRequest(questionID: userMessage.id, prompt: userMessage.content,
                                        reasoning: reasoning, submittedAt: submittedAt)
        targetResponse.activityData = request.initialActivity.encoded()

        do {
            try context.save()
        } catch {
            submissionError = error.localizedDescription
            return
        }

        needsNewSession = true
        submissionError = nil
        startGeneration(request: request, thread: thread, response: targetResponse, context: context) {
            historyMessages.map(\.chatMessage)
        }
    }

    private func prepareForRegeneration(_ response: Message) {
        response.positiveFeedback = nil
        response.content = ""
        response.isInterrupted = false
        response.hasError = false
        response.generatingTime = nil
        response.timestamp = Date()
    }

    /// Create a branch in a separate conversation from a given message
    func createBranch(from message: Message, in thread: Thread, context: ModelContext, select: (Thread) -> Void) {
        guard !isSending, isConnected,
              let index = thread.sortedMessages.firstIndex(where: { $0.id == message.id }),
              let userIndex = thread.sortedMessages[..<index].lastIndex(where: { $0.role == .user }) else { return }
        let messages = thread.sortedMessages
        let branch = Thread()
        branch.title = String(
            localized: "chat.branch.title \(String(messages[userIndex].content.prefix(60)))"
        )
        context.insert(branch)
        for original in messages[..<userIndex] {
            let copy = Message(role: original.role, content: original.content)
            copy.activityData = original.activityData
            context.insert(copy)
            branch.messages.append(copy)
        }
        let draft = prompt
        prompt = messages[userIndex].content
        needsNewSession = true
        send(to: branch, in: context, select: select)
        prompt = draft
    }

    // MARK: - Edit & Delete Messages

    /// Puts the user message content back into the prompt and cleans up the subsequent exchange for re-submission
    func editUserMessage(_ message: Message, in thread: Thread, context: ModelContext) {
        guard message.role == .user else { return }
        if isSending { stop() }
        prompt = message.content

        let sorted = thread.sortedMessages
        if let userIndex = sorted.firstIndex(where: { $0.id == message.id }) {
            // Remove following assistant message if present
            if userIndex + 1 < sorted.count && sorted[userIndex + 1].role == .assistant {
                let assistantMsg = sorted[userIndex + 1]
                if let aIndex = thread.messages.firstIndex(where: { $0.id == assistantMsg.id }) {
                    thread.messages.remove(at: aIndex)
                }
                context.delete(assistantMsg)
            }
            if let uIndex = thread.messages.firstIndex(where: { $0.id == message.id }) {
                thread.messages.remove(at: uIndex)
            }
            context.delete(message)
        }
        needsNewSession = true
        do {
            try context.save()
        } catch {
            submissionError = error.localizedDescription
        }
    }

    /// Deletes a single message
    func deleteMessage(_ message: Message, in thread: Thread, context: ModelContext) {
        if generatingMessageID == message.id {
            stop()
        }
        if let index = thread.messages.firstIndex(where: { $0.id == message.id }) {
            thread.messages.remove(at: index)
        }
        context.delete(message)
        needsNewSession = true
        do {
            try context.save()
        } catch {
            submissionError = error.localizedDescription
        }
    }
}

extension Message {
    var chatMessage: AIChatMessage {
        let chatRole: AIChatMessage.Role = switch role {
        case .user: .user
        case .assistant: .assistant
        case .system: .system
        }
        return AIChatMessage(role: chatRole, content: content)
    }
}
