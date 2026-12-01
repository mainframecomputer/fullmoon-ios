//
//  ChatView+ViewModel.swift
//  fullmoon
//
//  Created by Sébastien DAGUIN on 03/11/2026.
//

import AIEffectsKit
import SwiftUI
import SwiftData
import Noctis
import OSLog

extension ChatView {
    @Observable
    @MainActor final class ViewModel {
        var prompt = ""
        var reasoningEffort: ReasoningEffort {
            didSet { NoctisReasoningPreference.save(reasoningEffort, to: defaults) }
        }
        private(set) var isConnected = false
        private(set) var isLoading = false
        private(set) var isSending = false
        private(set) var isStopping = false
        var submissionError: String?
        private(set) var lastFailedPrompt: String?
        private(set) var lastFailedReasoning: NoctisReasoningRequest?
        private(set) var generatingMessageID: UUID?
        private(set) var generationPhase = AIPhase.idle
        private(set) var loadPhase = AIModelLoadPhase.loading
        private(set) var modelRuntime: ModelRuntime = .initial
        private(set) var modelFallbackReason: LocalizedStringResource?
        private(set) var loadDuration: TimeInterval?
        private(set) var firstTextDelay: TimeInterval?
        private(set) var charactersPerSecond: Double?

        private static let logger = Logger(subsystem: "com.sebastiendaguin.NoctisAi", category: "Inference")
        @ObservationIgnored private var noctisService: (any AIModelService)?
        @ObservationIgnored private let defaults: UserDefaults
        @ObservationIgnored private let makeService: @MainActor () throws -> any AIModelService
        @ObservationIgnored private var generationTask: Task<Void, Never>?
        @ObservationIgnored private var streamingMessage: Message?
        @ObservationIgnored private var pendingResponse = ""
        @ObservationIgnored private var pendingActivity: NoctisResponseActivity?
        @ObservationIgnored private var activityIsDirty = false
        @ObservationIgnored private var flushTask: Task<Void, Never>?
        @ObservationIgnored private var hasDisplayedResponse = false
        @ObservationIgnored private var responseStarted: ContinuousClock.Instant?
        @ObservationIgnored private var firstText: ContinuousClock.Instant?
        @ObservationIgnored private var characterCount = 0
        @ObservationIgnored private var drafts: [UUID: String] = [:]
        @ObservationIgnored private var currentTrackedThreadID: UUID?
        private let identitySession = NoctisIdentitySession()
        var needsNewSession = false

        init(defaults: UserDefaults = .standard, makeService: @escaping @MainActor () throws -> any AIModelService = {
            #if os(macOS)
            guard let search = try EmbeddedSearXNGService.bundled() else {
                throw EmbeddedSearXNGError.runtimeUnavailable
            }
            return MLXModelService(webSearchService: search)
            #elseif os(iOS)
            return IOSModelService(preference: .mlx, webSearchService: IOSWebSearchService.shared)
            #else
            return MLXModelService()
            #endif
        }) {
            self.defaults = defaults
            reasoningEffort = NoctisReasoningPreference.load(from: defaults)
            self.makeService = makeService
        }

        // MARK: - Model Loading

        @discardableResult
        func loadModel() async -> Bool {
            guard !isLoading else { return false }
            if isConnected { return true }
            isLoading = true
            submissionError = nil
            defer { isLoading = false }
            let service: any AIModelService
            do {
                service = try noctisService ?? makeService()
            } catch {
                submissionError = error.localizedDescription
                return false
            }
            noctisService = service
            let clock = ContinuousClock()
            var phaseStarted = clock.now
            var loadingSeconds = 0.0
            loadPhase = .loading
            let (phases, output) = AsyncStream<AIModelLoadPhase>.makeStream()
            let loading = Task {
                defer { output.finish() }
                try await service.load(progress: { output.yield($0) })
            }
            for await phase in phases where phase != loadPhase {
                let elapsed = Self.seconds(phaseStarted.duration(to: clock.now))
                if loadPhase == .loading { loadingSeconds += elapsed }
                Self.logger.info("Model phase \(String(describing: self.loadPhase), privacy: .public): \(elapsed) s")
                loadPhase = phase
                phaseStarted = clock.now
            }
            do {
                try await loading.value
                #if os(iOS)
                await updateModelRuntime(from: service)
                #endif
                try Task.checkCancellation()
                loadDuration = loadingSeconds
                isConnected = true
                return true
            } catch is CancellationError {
                return false
            } catch {
                submissionError = error.localizedDescription
                return false
            }
        }

        // MARK: - Send & Generation

        func send(to selectedThread: Thread?, in context: ModelContext, select: (Thread) -> Void) {
            guard isConnected, !isLoading, !isSending, hasMeaningfulPrompt else { return }
            let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            let thread = selectedThread ?? Thread()
            let history = thread.sortedMessages.map {
                let role: AIChatMessage.Role
                switch $0.role {
                case .user: role = .user
                case .assistant: role = .assistant
                case .system: role = .system
                }
                return AIChatMessage(role: role, content: $0.content)
            }
            let userMessage = Message(role: .user, content: text)
            let response = Message(role: .assistant, content: "")
            if selectedThread == nil { context.insert(thread) }
            context.insert(userMessage)
            context.insert(response)
            thread.messages.append(userMessage)
            thread.messages.append(response)
            do {
                try context.save()
            } catch {
                context.delete(userMessage)
                context.delete(response)
                if selectedThread == nil { context.delete(thread) }
                submissionError = error.localizedDescription
                return
            }

            select(thread)
            currentTrackedThreadID = thread.id
            drafts.removeValue(forKey: thread.id)
            lastFailedPrompt = text
            prompt = ""
            submissionError = nil

            startGeneration(
                text: text,
                thread: thread,
                history: history,
                response: response,
                context: context,
                reasoning: NoctisReasoningRequest(selection: reasoningEffort, prompt: text)
            )
        }

        func startGeneration(
            text: String,
            thread: Thread,
            history: [AIChatMessage],
            response: Message,
            context: ModelContext,
            reasoning: NoctisReasoningRequest
        ) {
            isSending = true
            generationPhase = .thinking
            streamingMessage = response
            generatingMessageID = response.id
            pendingResponse = ""
            hasDisplayedResponse = false
            let started = Date()
            let responseID = response.id
            lastFailedPrompt = text
            lastFailedReasoning = reasoning
            beginActivity(for: response, at: started, reasoning: reasoning)

            let threadID = thread.id
            generationTask = Task {
                let clock = ContinuousClock()
                defer { finishGeneration(response: response, thread: thread, context: context, started: started) }

                do {
                    try Task.checkCancellation()
                    try context.save()
                    guard let service = noctisService else { return }
                    if try needsNewSession || identitySession.changed(thread: threadID, in: context) {
                        try await identitySession.reset(service, history: history, in: context)
                        needsNewSession = false
                    }
                    try Task.checkCancellation()
                    identitySession.confirm(thread: threadID)
                    responseStarted = clock.now
                    try await service.withResponseEvents(
                        prompt: text, reasoningEffort: reasoning.resolved
                    ) { [weak self] stream in
                        for try await event in stream {
                            try Task.checkCancellation()
                            try await self?.appendResponseEvent(event, messageID: responseID)
                        }
                    }
                    try Task.checkCancellation()
                    // Clear failed prompt backup upon successful completion
                    self.lastFailedPrompt = nil
                    self.lastFailedReasoning = nil
                } catch is CancellationError {
                    needsNewSession = true
                    generationPhase = .done
                    if let message = self.streamingMessage, !message.isDeleted {
                        message.isInterrupted = true
                    }
                } catch {
                    needsNewSession = true
                    generationPhase = .error(error.localizedDescription)
                    submissionError = error.localizedDescription
                    if let message = self.streamingMessage, !message.isDeleted {
                        message.hasError = true
                    }
                }
            }
        }

        private func beginActivity(for response: Message, at started: Date, reasoning: NoctisReasoningRequest) {
            firstTextDelay = nil
            charactersPerSecond = nil
            responseStarted = nil
            firstText = nil
            characterCount = 0
            pendingActivity = NoctisResponseActivity(startedAt: started, reasoningRequest: reasoning)
            activityIsDirty = false
            response.activityData = pendingActivity?.encoded()
        }

        private func appendResponseEvent(_ event: AIResponseEvent, messageID: UUID) throws {
            guard let message = streamingMessage, message.id == messageID, !message.isDeleted,
                  message.modelContext != nil, let thread = message.thread, !thread.isDeleted else {
                throw CancellationError()
            }
            pendingActivity?.observe(event)
            activityIsDirty = true
            generationPhase = pendingActivity?.phase == .responding ? .streaming : .thinking
            if case .textDelta(let chunk) = event { try appendResponse(chunk) }
            scheduleFlush()
        }

        private func appendResponse(_ chunk: String) throws {
            guard let message = streamingMessage, !message.isDeleted,
                  message.modelContext != nil, let thread = message.thread, !thread.isDeleted else {
                throw CancellationError()
            }
            guard !chunk.isEmpty else { return }
            if firstText == nil { firstText = ContinuousClock.now }
            characterCount += chunk.count
            pendingResponse += chunk
            if !hasDisplayedResponse {
                hasDisplayedResponse = true
                flushPendingResponse()
            }
        }

        private func scheduleFlush() {
            if flushTask == nil {
                flushTask = Task { [weak self] in
                    do { try await Task.sleep(for: .milliseconds(100)) }
                    catch { return }
                    self?.flushPendingResponse()
                    self?.flushTask = nil
                }
            }
        }

        private func flushPendingResponse() {
            guard !pendingResponse.isEmpty || activityIsDirty else { return }
            defer {
                pendingResponse = ""
                activityIsDirty = false
            }
            guard let message = streamingMessage, !message.isDeleted,
                  message.modelContext != nil, let thread = message.thread, !thread.isDeleted else { return }
            message.content += pendingResponse
            if activityIsDirty { message.activityData = pendingActivity?.encoded() }
        }

        private static func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }

    }
}

extension ChatView.ViewModel {
    func stop() {
        guard isSending, !isStopping else { return }
        isStopping = true
        // Scoped event consumption waits for engine cleanup after task cancellation.
        generationTask?.cancel()
    }

    #if os(iOS)
    private func updateModelRuntime(from service: any AIModelService) async {
        guard let localService = service as? IOSModelService,
              let selection = await localService.selection else { return }
        switch selection.provider {
        case .foundationModels: modelRuntime = .foundationModels
        case .mlx: modelRuntime = .mlx
        }
        modelFallbackReason = nil
        guard selection.preference == .automatic, selection.provider == .mlx else { return }
        modelFallbackReason = Self.fallbackReason(for: selection.foundationModelsAvailability)
    }

    private static func fallbackReason(for availability: IOSFoundationModelsAvailability) -> LocalizedStringResource? {
        switch availability {
        case .available: nil
        case .requiresIOS26: "model.fallback.requires_ios26"
        case .frameworkUnavailable: "model.fallback.framework_unavailable"
        case .appleIntelligenceNotEnabled: "model.fallback.apple_intelligence_disabled"
        case .deviceNotEligible: "model.fallback.device_ineligible"
        case .modelNotReady: "model.fallback.model_not_ready"
        case .unknown: "model.fallback.unknown"
        }
    }
    #endif

    // MARK: - Draft Management

    func updateThreadSelection(_ newThread: Thread?) {
        if let currentID = currentTrackedThreadID {
            if prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                drafts.removeValue(forKey: currentID)
            } else {
                drafts[currentID] = prompt
            }
        }
        currentTrackedThreadID = newThread?.id
        if let newID = newThread?.id {
            prompt = drafts[newID] ?? ""
        } else {
            let emptyThreadDraftKey = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
            prompt = drafts[emptyThreadDraftKey] ?? ""
        }
    }

    func restoreLastFailedPrompt() {
        guard let failed = lastFailedPrompt, !failed.isEmpty else { return }
        prompt = failed
        if let lastFailedReasoning { reasoningEffort = lastFailedReasoning.requested }
        lastFailedPrompt = nil
        lastFailedReasoning = nil
        submissionError = nil
    }

    private func finishGeneration(response: Message, thread: Thread, context: ModelContext, started: Date) {
        let clock = ContinuousClock()
        flushTask?.cancel()
        flushTask = nil
        flushPendingResponse()
        if let responseStarted {
            let elapsed = Self.seconds(responseStarted.duration(to: clock.now))
            firstTextDelay = firstText.map { Self.seconds(responseStarted.duration(to: $0)) }
            if let firstText {
                let generationSeconds = Self.seconds(firstText.duration(to: clock.now))
                charactersPerSecond = generationSeconds > 0 ? Double(characterCount) / generationSeconds : nil
            }
            Self.logger.info("""
                Response: first text \(self.firstTextDelay ?? -1) s, total \(elapsed) s, \
                \(self.characterCount) characters, \(self.charactersPerSecond ?? 0) characters/s
                """)
        }
        if !response.isDeleted, !thread.isDeleted, response.modelContext != nil {
            if response.content.isEmpty && !response.isInterrupted {
                response.hasError = true
                response.content = String(localized: "chat.error.response_generation_failed")
            }
            response.generatingTime = Date().timeIntervalSince(started)
            let outcome: NoctisResponseActivity.Phase = response.hasError ? .failed
                : (response.isInterrupted ? .interrupted : .completed)
            pendingActivity?.finish(outcome)
            response.activityData = pendingActivity?.encoded()
            do {
                try context.save()
            } catch {
                submissionError = error.localizedDescription
            }
        }
        if case .error = generationPhase {} else { generationPhase = .done }
        streamingMessage = nil
        pendingActivity = nil
        activityIsDirty = false
        generatingMessageID = nil
        isSending = false
        isStopping = false
        generationTask = nil
    }
}
