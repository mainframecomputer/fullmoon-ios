//
//  MessageView.swift
//  fullmoon
//
//  Created by Xavier on 16/12/2024.
//

import AIEffectsKit
import MarkdownUI
import SwiftUI

struct MessageView: View {
    @Environment(\.noctisDiagnostics) private var diagnostics
    @Environment(AppManager.self) private var appManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var textScale = 1.0

    let message: Message
    var isStreaming = false
    var generationPhase: AIPhase? = nil
    var onRegenerate: (() -> Void)? = nil
    var onRetry: (() -> Void)? = nil
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onBranch: (() -> Void)? = nil
    var usesChatGPTLayout = false

    @State private var showingReport = false
    @State private var voteSaveFailed = false
    @State private var copied = false
    @State private var showDeleteConfirmation = false
    @State private var responseVisible = false
    @State private var activity: NoctisResponseActivity?

    private var isUser: Bool {
        message.role == .user
    }

    private var reducesAnimations: Bool {
        reduceMotion || appManager.appearance.reduceAnimations
    }

    private var authorName: LocalizedStringResource {
        isUser ? "message.author.user" : "message.author.assistant"
    }

    var body: some View {
        let appearance = appManager.appearance

        HStack(alignment: .top, spacing: 10) {
            if isUser {
                Spacer(minLength: 32)
            } else if appearance.showAvatars && !usesChatGPTLayout {
                MessageAvatar(tint: appManager.appTintColor.getColor())
            }

            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                // Header (Author + Timestamp)
                if !usesChatGPTLayout || appearance.showTimestamps {
                    HStack(spacing: 6) {
                        Text(authorName)
                            .font(.caption.weight(.semibold))
                        if appearance.showTimestamps {
                            Text(message.timestamp, style: .time)
                                .font(.caption2)
                        }
                        if isStreaming && !isUser {
                            Image(systemName: "ellipsis")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(appManager.appTintColor.getColor())
                                .symbolEffect(.variableColor.iterative, options: .repeating,
                                              isActive: !reducesAnimations)
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, appearance.messageStyle == .bubbles ? 4 : 0)
                }

                // Message Body Bubble / Canvas
                messageBody
                    .padding(messagePadding)
                    .background {
                        MessageBubbleBackground(
                            isUser: isUser,
                            usesChatGPTLayout: usesChatGPTLayout,
                            appearance: appearance,
                            tint: appManager.appTintColor.getColor()
                        )
                    }
                    // Keep glyphs intact at the edges; the background already supplies rounded corners.
                    .contentShape(RoundedRectangle(cornerRadius: DesignTokens.cornerRadius, style: .continuous))
                    .contextMenu {
                        MessageContextMenu(
                            content: message.content,
                            isUser: isUser,
                            onCopy: copyContent,
                            onRegenerate: onRegenerate,
                            onRetry: onRetry,
                            onEdit: onEdit,
                            onBranch: onBranch,
                            onRequestDelete: onDelete.map { _ in { showDeleteConfirmation = true } }
                        )
                        if canRate {
                            Button { showingReport = true } label: {
                                Label { Text("title", tableName: "Feedback") } icon: { Image(systemName: "flag") }
                            }
                        }
                    }
                    .intelligenceGlow(
                        colors: appearance.intelligenceGlowPalette.colors,
                        lineWidth: appearance.intelligenceGlowLineWidth,
                        cornerRadius: appearance.intelligenceGlowCornerRadius,
                        activeWhen: !usesChatGPTLayout
                            && appearance.aiEffectsEnabled && appearance.intelligenceGlowEnabled
                            && !isUser && isStreaming && (generationPhase?.isActive ?? false)
                    )

                // Status banner if interrupted or errored
                if message.hasError {
                    MessageErrorRecoveryBar(retryAction: onRetry ?? onRegenerate)
                } else if message.isInterrupted && !isStreaming {
                    MessageInterruptedBanner(onRegenerate: onRegenerate)
                }

                // Assistant Action Bar (Discreet, appears after completion)
                if !isUser && !isStreaming && !message.hasError && !message.content.isEmpty {
                    MessageAssistantActions(
                        content: message.content,
                        copied: copied,
                        targetSize: actionTargetSize,
                        onCopy: copyContent,
                        onRegenerate: onRegenerate,
                        onReport: canRate ? { showingReport = true } : nil
                    )
                        .padding(.top, 2)
                        .padding(.leading, appearance.messageStyle == .bubbles ? 4 : 0)
                }
                if canRate {
                    HStack(spacing: 8) {
                        feedbackButton(positive: true)
                        feedbackButton(positive: false)
                    }
                }
            }

            if !isUser && !usesChatGPTLayout {
                Spacer(minLength: 24)
            }
        }
        .sheet(isPresented: $showingReport) {
            NoctisReportView(message: message, activity: activity)
        }
        .alert(Text("vote.error", tableName: "Feedback"), isPresented: $voteSaveFailed) {
            Button("OK") {}
        }
        .confirmationDialog(
            "message.delete.confirmation.title",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("common.button.delete", role: .destructive) {
                onDelete?()
            }
            Button("common.button.cancel", role: .cancel) {}
        } message: {
            Text("message.delete.confirmation.description")
        }
        .onChange(of: message.activityData, initial: true) { _, data in
            activity = NoctisResponseActivity.decode(data)
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Message Content

    @ViewBuilder
    private var messageBody: some View {
        let appearance = appManager.appearance

        VStack(alignment: .leading, spacing: 8) {
            if !isUser, let activity {
                NoctisActivityView(
                    activity: activity, isStreaming: isStreaming,
                    tint: appManager.appTintColor.getColor(), reduceMotion: reducesAnimations,
                    animate: appearance.thinkingIndicatorEnabled
                )
            }
            if isUser {
                Text(message.content)
                    .font(.system(size: appearance.fontSize * textScale))
                    .foregroundStyle(userTextColor)
                    .textSelection(.enabled)
                    .accessibilityLabel(accessibilityDescription)
            } else if isStreaming && message.content.isEmpty {
                if activity == nil {
                    HStack(spacing: 8) {
                        NoctisThinkingOrb(
                            tint: appManager.appTintColor.getColor(),
                            isAnimating: appearance.thinkingIndicatorEnabled,
                            reduceMotion: reducesAnimations
                        )
                        Text("chat.status.thinking").font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } else if isStreaming && appearance.aiEffectsEnabled
                        && appearance.aiTextRenderingMode == .animatedText
                        && appearance.streamEffect != .none && !reducesAnimations {
                AnimatedMessageText(text: message.content, style: appearance.streamTextStyle)
                    .font(.system(size: appearance.fontSize * textScale))
                    .textSelection(.enabled)
                    .accessibilityLabel(accessibilityDescription)
            } else {
                // MarkdownUI preserves unchanged blocks; keep the same renderer when streaming ends.
                MessageMarkdown(source: message.content)
                    .equatable()
                    .markdownTextStyle {
                        FontSize(appearance.fontSize * textScale)
                    }
                    .markdownBlockStyle(\.codeBlock) { configuration in
                        MessageCodeBlock(configuration: configuration)
                    }
                    .textSelection(.enabled)
                    .accessibilityLabel(accessibilityDescription)
                    .transaction { transaction in
                        transaction.animation = nil
                        transaction.disablesAnimations = true
                    }
                    .opacity(isStreaming || responseVisible || reducesAnimations ? 1 : 0)
                    .animation(reducesAnimations ? nil : .easeOut(duration: 0.18), value: responseVisible)
                    .onAppear { responseVisible = true }
                    .onDisappear { responseVisible = false }
            }
        }
    }

    private var messagePadding: CGFloat {
        if usesChatGPTLayout { return isUser ? 14 : 0 }
        return appManager.appearance.messageStyle == .bubbles ? 14 : 4
    }

    private var userTextColor: Color {
        .primary
    }

    // MARK: - Helpers

    private var actionTargetSize: CGFloat { usesChatGPTLayout ? 44 : 32 }

    private func copyContent() {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(message.content, forType: .string)
        #else
        UIPasteboard.general.string = message.content
        #endif
        appManager.playHaptic()
        withAnimation(.easeInOut(duration: 0.2)) {
            copied = true
        }
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    private var accessibilityDescription: String {
        let author = String(localized: authorName)
        if appManager.appearance.showTimestamps {
            let time = message.timestamp.formatted(date: .omitted, time: .shortened)
            return String(localized: "message.accessibility.with_time \(author) \(time) \(message.content)")
        }
        if isStreaming {
            return String(localized: "message.accessibility.streaming \(author) \(message.content)")
        } else if message.hasError {
            return String(localized: "message.accessibility.error \(author) \(message.content)")
        } else if message.isInterrupted {
            return String(localized: "message.accessibility.interrupted \(author) \(message.content)")
        } else {
            return String(localized: "message.accessibility.default \(author) \(message.content)")
        }
    }
}

private extension MessageView {
    var canRate: Bool {
        guard message.role == .assistant, !isStreaming, !message.isInterrupted, !message.hasError,
              !message.content.isEmpty else { return false }
        if message.activityData != nil { return activity?.phase == .completed }
        return true
    }

    func feedbackButton(positive: Bool) -> some View {
        let selected = message.positiveFeedback == positive
        let symbol = positive ? "hand.thumbsup" : "hand.thumbsdown"
        return Button {
            do {
                try message.toggleFeedback(positive: positive)
                if !selected { diagnostics?.event(positive ? .positive : .negative) }
                appManager.playHaptic()
                if !positive && !selected { showingReport = true }
            } catch {
                voteSaveFailed = true
            }
        } label: {
            Image(systemName: selected ? symbol + ".fill" : symbol)
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(positive ? "vote.up" : "vote.down", tableName: "Feedback"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct MessageMarkdown: View, Equatable {
    let source: String

    var body: some View {
        Markdown(source)
            .markdownImageProvider(.asset)
            .markdownInlineImageProvider(.asset)
    }
}

private struct AnimatedMessageText: View {
    let text: String
    let style: StreamTextStyle
    @State private var relay: AnimatedTextRelay?

    var body: some View {
        ZStack(alignment: .leading) {
            if let relay {
                StreamText(relay.stream, style: style)
                    .id(ObjectIdentifier(relay))
            } else {
                Text(verbatim: text)
            }
        }
        .onChange(of: text, initial: true) { previous, current in
            if let relay, current.utf8.starts(with: previous.utf8) {
                let suffix = current.utf8.dropFirst(previous.utf8.count)
                if !suffix.isEmpty, let delta = String(bytes: suffix, encoding: .utf8) {
                    relay.continuation.yield(delta)
                }
            } else {
                relay?.continuation.finish()
                let next = AnimatedTextRelay()
                next.continuation.yield(current)
                relay = next
            }
        }
        .onDisappear {
            relay?.continuation.finish()
            relay = nil
        }
    }
}

private final class AnimatedTextRelay {
    let (stream, continuation) = AsyncStream<String>.makeStream()
}
