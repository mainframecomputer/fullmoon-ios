// Created by Sébastien DAGUIN

import SwiftUI

struct NoctisPrivacyPolicyView: View {
    private static let policy = Bundle.main.url(forResource: "PrivacyPolicy", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let policy = Self.policy {
                    Text(verbatim: policy)
                } else {
                    Text("review.policy.unavailable")
                }
                Text(verbatim: NoctisSupport.email)
                if let url = NoctisSupport.mailURL(subject: "Noctis Chat") {
                    Link("review.support.contact", destination: url)
                }
            }
            .textSelection(.enabled)
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
        }
        .navigationTitle("review.policy.title")
    }
}
