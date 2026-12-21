// File: Core/Models/PersonalRecord.swift
// PR = 同一種目で最大重量。exerciseId で種目を識別。

import Foundation
import SwiftData

@Model
final class PersonalRecord {
    var id: UUID
    var exerciseId: UUID
    var weight: Double
    var volume: Double
    var achievedAt: Date

    init(
        id: UUID = UUID(),
        exerciseId: UUID,
        weight: Double,
        volume: Double,
        achievedAt: Date = Date()
    ) {
        self.id = id
        self.exerciseId = exerciseId
        self.weight = weight
        self.volume = volume
        self.achievedAt = achievedAt
    }
}
