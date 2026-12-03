// Created by Sébastien DAGUIN

import Noctis

struct ConsentedWebSearch: WebSearchService {
    let provider: any WebSearchService
    let consent: NoctisWebConsent

    var supportsTimeRange: Bool { provider.supportsTimeRange }

    func search(query: String) async throws -> [SearchResult] {
        try await search(query: query, timeRange: nil)
    }

    func search(query: String, timeRange: WebSearchTimeRange?) async throws -> [SearchResult] {
        try await consent.request(.search, text: query)
        try Task.checkCancellation()
        return try await provider.search(query: query, timeRange: timeRange)
    }
}
