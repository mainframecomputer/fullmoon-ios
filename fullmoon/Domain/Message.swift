//
//  Message.swift
//  fullmoon
//
//  Created by Sébastien DAGUIN on 03/11/2026.
//

import Foundation
import SwiftData

enum Role: String, Codable {
    case assistant
    case user
    case system
}

@Model
class Message {
    @Attribute(.unique) var id: UUID
    var role: Role
    var content: String
    var timestamp: Date
    var generatingTime: TimeInterval?
    var isInterrupted: Bool = false
    var hasError: Bool = false
    var activityData: Data?
    var positiveFeedback: Bool?

    func toggleFeedback(positive: Bool) throws {
        let previous = positiveFeedback
        positiveFeedback = previous == positive ? nil : positive
        do {
            try modelContext?.save()
        } catch {
            positiveFeedback = previous
            throw error
        }
    }
    
    @Relationship(inverse: \Thread.messages) var thread: Thread?
    
    init(
        role: Role,
        content: String,
        thread: Thread? = nil,
        generatingTime: TimeInterval? = nil,
        isInterrupted: Bool = false,
        hasError: Bool = false
    ) {
        self.id = UUID()
        self.role = role
        self.content = content
        self.timestamp = Date()
        self.thread = thread
        self.generatingTime = generatingTime
        self.isInterrupted = isInterrupted
        self.hasError = hasError
    }
}
