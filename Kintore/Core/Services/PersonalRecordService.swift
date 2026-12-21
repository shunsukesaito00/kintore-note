// File: Core/Services/PersonalRecordService.swift
// PR = 最大重量。セット完了時に更新判定・保存。

import Foundation
import SwiftData

final class PersonalRecordService {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    /// 達成日が [start, end) に入る PR 件数（期間内にベストが更新された種目数の目安）。
    func countAchievedBetween(start: Date, end: Date) throws -> Int {
        let all = try modelContext.fetch(FetchDescriptor<PersonalRecord>())
        return all.filter { $0.achievedAt >= start && $0.achievedAt < end }.count
    }

    /// 登録されている PR レコード総数（種目ごとに最大1件）。
    func countAllRecords() throws -> Int {
        try modelContext.fetchCount(FetchDescriptor<PersonalRecord>())
    }

    /// 直近の PR 更新履歴（達成日降順）
    func fetchRecentPRs(limit: Int = 20) throws -> [PersonalRecord] {
        var descriptor = FetchDescriptor<PersonalRecord>(sortBy: [SortDescriptor(\.achievedAt, order: .reverse)])
        descriptor.fetchLimit = limit
        return try modelContext.fetch(descriptor)
    }

    /// 現在の種目 PR（あれば 1 件）
    func fetchPersonalRecord(exerciseId: UUID) throws -> PersonalRecord? {
        var descriptor = FetchDescriptor<PersonalRecord>(
            predicate: #Predicate<PersonalRecord> { $0.exerciseId == exerciseId }
        )
        descriptor.fetchLimit = 1
        return try modelContext.fetch(descriptor).first
    }

    /// この重量で PR 更新が必要か
    func shouldUpdatePR(exerciseId: UUID, weight: Double?) -> Bool {
        let currentWeight = weight ?? 0
        guard currentWeight > 0 else { return false }
        let existing = try? fetchPersonalRecord(exerciseId: exerciseId)
        if let ex = existing { return currentWeight > ex.weight }
        return true
    }

    /// 完了済み記録から種目の自己ベストを再計算する。記録がなければ PR を削除する。
    func recalculate(exerciseId: UUID) throws {
        let repo = WorkoutRepository(modelContext: modelContext)
        let history = try repo.fetchHistoryForExercise(exerciseId: exerciseId, limit: 10_000, from: nil, to: nil)
        var bestWeight: Double?
        var bestDate: Date?
        for (workoutExercise, session) in history {
            for set in workoutExercise.sets where set.completedAt != nil {
                guard let weight = set.weight, weight > 0 else { continue }
                let achievedAt = set.completedAt ?? session.endedAt ?? session.startedAt
                if bestWeight == nil || weight > (bestWeight ?? 0) || (weight == bestWeight && achievedAt > (bestDate ?? .distantPast)) {
                    bestWeight = weight
                    bestDate = achievedAt
                }
            }
        }

        if let existing = try fetchPersonalRecord(exerciseId: exerciseId) {
            if let bestWeight, let bestDate {
                existing.weight = bestWeight
                existing.volume = bestWeight
                existing.achievedAt = bestDate
            } else {
                modelContext.delete(existing)
            }
        } else if let bestWeight, let bestDate {
            modelContext.insert(PersonalRecord(exerciseId: exerciseId, weight: bestWeight, volume: bestWeight, achievedAt: bestDate))
        }
        try modelContext.save()
    }

    /// PR を 1 件更新または新規作成。PR が更新された場合 true を返す。
    @discardableResult
    func updateIfNeeded(exerciseId: UUID, weight: Double, achievedAt: Date = Date()) throws -> Bool {
        guard weight > 0 else { return false }

        var descriptor = FetchDescriptor<PersonalRecord>(
            predicate: #Predicate<PersonalRecord> { $0.exerciseId == exerciseId }
        )
        descriptor.fetchLimit = 1
        let existing = try modelContext.fetch(descriptor).first

        if let ex = existing {
            if weight < ex.weight { return false }
            if weight == ex.weight && achievedAt <= ex.achievedAt { return false }
            ex.weight = weight
            ex.volume = weight
            ex.achievedAt = achievedAt
        } else {
            let pr = PersonalRecord(exerciseId: exerciseId, weight: weight, volume: weight, achievedAt: achievedAt)
            modelContext.insert(pr)
        }
        try modelContext.save()
        return true
    }
}
