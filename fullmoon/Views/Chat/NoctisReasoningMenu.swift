// Created by Sébastien DAGUIN

import Noctis
import SwiftUI

struct NoctisReasoningMenu: View {
    @Binding var selection: ReasoningEffort
    var isEnabled = true

    var body: some View {
        Menu {
            Picker("chat.reasoning.title", selection: $selection) {
                ForEach(ReasoningEffort.allCases, id: \.rawValue) { effort in
                    Label {
                        Text(effort.menuTitle)
                    } icon: {
                        Image(systemName: effort.menuSymbol)
                    }
                    .tag(effort)
                }
            }
            Divider()
            Text(selection.menuDescription)
        } label: {
            ViewThatFits(in: .horizontal) {
                Label {
                    Text(selection.menuTitle)
                } icon: {
                    Image(systemName: selection.menuSymbol)
                }
                Image(systemName: selection.menuSymbol)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 10)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel("chat.reasoning.title")
        .accessibilityValue(Text(selection.menuTitle))
        .accessibilityHint(Text(selection.menuDescription))
        .accessibilityIdentifier("noctis.composer.reasoning")
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
        .help(Text(selection.menuDescription))
        #endif
    }
}

private extension ReasoningEffort {
    var menuTitle: LocalizedStringResource {
        switch self {
        case .automatic: "chat.reasoning.mode.auto"
        case .fast: "chat.reasoning.mode.fast"
        case .balanced: "chat.reasoning.mode.balanced"
        case .deep: "chat.reasoning.mode.deep"
        }
    }

    var menuSymbol: String {
        switch self {
        case .automatic: "sparkles"
        case .fast: "bolt"
        case .balanced: "brain"
        case .deep: "brain.head.profile"
        }
    }

    var menuDescription: LocalizedStringResource {
        #if os(iOS)
        switch self {
        case .automatic: "chat.reasoning.description.auto"
        case .fast: "chat.reasoning.description.fast.ios"
        case .balanced: "chat.reasoning.description.balanced.ios"
        case .deep: "chat.reasoning.description.deep.ios"
        }
        #else
        switch self {
        case .automatic: "chat.reasoning.description.auto"
        case .fast: "chat.reasoning.description.fast.mac"
        case .balanced: "chat.reasoning.description.balanced.mac"
        case .deep: "chat.reasoning.description.deep.mac"
        }
        #endif
    }
}
