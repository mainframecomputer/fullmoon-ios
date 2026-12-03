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
        @ObservationIgnored private let generationModelID: String?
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

        let webConsent: NoctisWebConsent

        init(defaults: UserDefaults = .standard, makeService: (@MainActor () throws -> any AIModelService)? = nil) {
            let consent = NoctisWebConsent()
            self.webConsent = consent
            self.defaults = defaults
            generationModelID = makeService == nil ? NoctisConfiguration.modelID : nil
            reasoningEffort = NoctisReasoningPreference.load(from: defaults)
            self.makeService = makeService ?? {
                #if os(macOS)
                guard let search = try EmbeddedSearXNGService.bundled() else {
                    throw EmbeddedSearXNGError.runtimeUnavailable
                }
                return MLXModelService(webSearchService: ConsentedWebSearch(provider: search, consent: consent))
                #elseif os(iOS)
                let search = ConsentedWebSearch(provider: IOSWebSearchService.shared, consent: consent)
                // The MLX session retains app safety instructions and optional profile context on every turn.
                return MLXModelService(webSearchService: search, modelID: IOSModelConfiguration.mlxModelID)
                #else
                return MLXModelService()
                #endif
            }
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
            let submittedAt = ContinuousClock.now
            let text = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            let thread = selectedThread ?? Thread()
            let userMessage = Message(role: .user, content: text)
            let request = GenerationRequest(
                questionID: userMessage.id, prompt: text,
                reasoning: NoctisReasoningRequest(selection: reasoningEffort, prompt: text), submittedAt: submittedAt
            )
            let response = Message(role: .assistant, content: "")
            response.activityData = request.initialActivity.encoded()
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
            prompt = ""
            submissionError = nil

            startGeneration(request: request, thread: thread, response: response, context: context) {
                thread.sortedMessages.lazy.filter { $0.id != userMessage.id && $0.id != response.id }.map(\.chatMessage)
            }
        }

        func startGeneration(
            request: GenerationRequest,
            thread: Thread,
            response: Message,
            context: ModelContext,
            history: @escaping @MainActor () -> [AIChatMessage]
        ) {
            let responseID = response.id
            beginResponse(for: response, request: request)

            let threadID = thread.id
            generationTask = Task {
                defer {
                    finishGeneration(response: response, thread: thread, context: context, started: request.startedAt)
                }

                do {
                    try Task.checkCancellation()
                    guard let service = noctisService else { return }
                    try await webConsent.authorizeLinks(in: request.prompt)
                    let forceReset = needsNewSession
                    needsNewSession = false
                    try await identitySession.prepare(service, for: threadID, in: context,
                                                      forceReset: forceReset, history: history)
                    try Task.checkCancellation()
                    try await service.withResponseEvents(
                        prompt: request.prompt, reasoningEffort: request.reasoning.resolved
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

        private func appendResponseEvent(_ event: AIResponseEvent, messageID: UUID) throws {
            guard let message = streamingMessage, message.id == messageID, !message.isDeleted,
                  message.modelContext != nil, let thread = message.thread, !thread.isDeleted else {
                throw CancellationError()
            }
            let previousPhase = pendingActivity?.phase
            let reasoningWasTruncated = pendingActivity?.reasoningTruncated == true
            pendingActivity?.observe(event)
            // Text flushes already update the message; avoid invalidating the activity panel again.
            switch event {
            case .textDelta: activityIsDirty = activityIsDirty || pendingActivity?.phase != previousPhase
            case .reasoningDelta where reasoningWasTruncated:
                activityIsDirty = activityIsDirty || pendingActivity?.phase != previousPhase
            default: activityIsDirty = true
            }
            let phase: AIPhase = pendingActivity?.phase == .responding ? .streaming : .thinking
            if generationPhase != phase { generationPhase = phase }
            if case .textDelta(let chunk) = event { appendResponse(chunk) }
            if !pendingResponse.isEmpty || activityIsDirty { scheduleFlush() }
        }
        private func appendResponse(_ chunk: String) {
            guard !chunk.isEmpty else { return }
            if firstText == nil {
                let now = ContinuousClock.now
                firstText = now
                firstTextDelay = responseStarted.map { Self.seconds($0.duration(to: now)) }
            }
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
            if !pendingResponse.isEmpty { message.content += pendingResponse }
            if activityIsDirty { message.activityData = pendingActivity?.encoded() }
        }
        private static func seconds(_ duration: Duration) -> Double {
            Double(duration.components.seconds) + Double(duration.components.attoseconds) / 1e18
        }
    }
}

extension ChatView.ViewModel {
    private func beginResponse(for response: Message, request: GenerationRequest) {
        isSending = true
        generationPhase = .thinking
        streamingMessage = response
        generatingMessageID = response.id
        pendingResponse = ""
        hasDisplayedResponse = false
        lastFailedPrompt = request.prompt
        lastFailedReasoning = request.reasoning
        firstTextDelay = nil
        charactersPerSecond = nil
        responseStarted = request.submittedAt
        firstText = nil
        characterCount = 0
        pendingActivity = request.initialActivity
        pendingActivity?.modelIdentifier = generationModelID
        activityIsDirty = false
    }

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
