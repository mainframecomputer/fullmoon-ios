// Created by Sébastien DAGUIN

import SwiftUI

struct NoctisWebConsentView: View {
    let request: NoctisWebConsent.Request
    let consent: NoctisWebConsent

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(verbatim: request.text).textSelection(.enabled)
                } footer: {
                    if request.kind == .search {
                        #if os(iOS)
                        Text("review.web.search.ios_detail")
                        #else
                        Text("review.web.search.detail")
                        #endif
                    } else {
                        Text("review.web.links.detail")
                    }
                }
                Section {
                    Button("review.web.allow") { consent.resolve(request.id, allow: true) }
                    Button("common.cancel", role: .cancel) { consent.resolve(request.id, allow: false) }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("review.web.title")
        }
        .interactiveDismissDisabled()
    }
}
