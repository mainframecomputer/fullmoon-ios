#if os(iOS)
import SwiftUI

@MainActor
struct NoctisChatHeader: View {
    let title: String
    let onSidebar: () -> Void
    let onNewConversation: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            NoctisToolbarButton(
                symbol: "line.3.horizontal",
                label: NoctisStrings.text("history.open"),
                action: onSidebar
            )
            .accessibilityIdentifier("noctis.sidebar")

            Text(title.isEmpty ? "Noctis" : title)
                .font(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            NoctisToolbarButton(
                symbol: "square.and.pencil",
                label: NoctisStrings.text("conversation.new"),
                action: onNewConversation
            )
            .accessibilityIdentifier("noctis.newConversation")

        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}
#endif
