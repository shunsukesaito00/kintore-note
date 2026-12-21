// File: Modules/Workout/SimpleWorkoutSave.swift
// 簡易記録: 種目ごと最大重量1セットでセッション保存

import Foundation
import SwiftData

enum SimpleRecordSaveGate {
    /// 保存中なら false。開始できたときだけ true。
    static func tryBegin(_ isSaving: inout Bool) -> Bool {
        if isSaving { return false }
        isSaving = true
        return true
    }
}

enum FailedSaveRecovery {
    static func sessionIds(in context: ModelContext) -> Set<UUID> {
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        return Set(sessions.map(\.id))
    }

    /// 保存失敗後、未確定の変更を破棄する。失敗直後の関連オブジェクト走査は行わない。
    static func discardUnpersistedChanges(in context: ModelContext, keeping sessionIds: Set<UUID>) {
        _ = sessionIds
        context.rollback()
    }
}

enum SimpleWorkoutSave {
    /// 重量は表示単位に応じて kg に正規化して保存する。
    static func commit(
        exercises: [Exercise],
        metricTextById: [UUID: String],
        displayWeightUnit: String,
        modelContext: ModelContext
    ) throws -> WorkoutSession {
        let repo = WorkoutRepository(modelContext: modelContext)
        let exRepo = ExerciseRepository(modelContext: modelContext)

        var anyMetric = false
        for ex in exercises {
            let raw = metricTextById[ex.id] ?? ""
            let trimmed = raw.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
            if parsedSimpleMetric(from: trimmed, kind: ExerciseKind(stored: ex.exerciseKind), displayWeightUnit: displayWeightUnit) != nil {
                anyMetric = true
                break
            }
        }
        guard anyMetric else {
            throw NSError(
                domain: "SimpleWorkoutSave",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "simple_record_error_no_weight")]
            )
        }

        var exercisesDraft: [WorkoutExerciseDraft] = []
        for (idx, ex) in exercises.enumerated() {
            let raw = metricTextById[ex.id] ?? ""
            let trimmed = raw.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespacesAndNewlines)
            let kind = ExerciseKind(stored: ex.exerciseKind)
            let parsed = parsedSimpleMetric(from: trimmed, kind: kind, displayWeightUnit: displayWeightUnit)

            let set = WorkoutSetDraft(
                weight: parsed?.weightKg,
                durationSeconds: parsed?.durationSeconds,
                orderIndex: 0,
                isCompleted: parsed != nil,
                completedAt: parsed != nil ? Date() : nil
            )
            exercisesDraft.append(
                WorkoutExerciseDraft(
                    exerciseId: ex.id,
                    exerciseName: ex.name,
                    exerciseKind: ex.exerciseKind,
                    cardioInputStyle: ex.cardioInputStyle,
                    orderIndex: idx,
                    sets: [set]
                )
            )
        }

        let merged = try mergedTodaySimpleDraft(repo: repo, incoming: exercisesDraft)

        let allIds = Set(merged.exercises.map(\.exerciseId)).union(exercises.map(\.id))
        var lookup: [UUID: Exercise] = [:]
        for id in allIds {
            if let e = try? exRepo.fetchExercise(by: id) {
                lookup[id] = e
            }
        }

        let persistedBefore = FailedSaveRecovery.sessionIds(in: modelContext)
        let session: WorkoutSession
        do {
            if let resumeId = merged.resumingPersistentSessionId {
                session = try replaceSimpleSession(
                    sessionId: resumeId,
                    draft: merged,
                    lookup: lookup,
                    repo: repo,
                    modelContext: modelContext
                )
            } else {
                session = try repo.saveSession(
                    from: merged,
                    exerciseLookup: lookup,
                    template: nil,
                    recordKindRaw: WorkoutRecordKind.simple.rawValue
                )
            }
        } catch {
            FailedSaveRecovery.discardUnpersistedChanges(in: modelContext, keeping: persistedBefore)
            throw error
        }
        recalculatePersonalRecords(for: session, modelContext: modelContext)
        return session
    }

    /// 同じ日の簡易記録だけを更新する。詳細・不明の既存記録は触らない。未入力の既存種目は残す。
    private static func mergedTodaySimpleDraft(repo: WorkoutRepository, incoming: [WorkoutExerciseDraft]) throws -> WorkoutSessionDraft {
        var draft = try todaySimpleDraft(repo: repo)
        for item in incoming where item.sets.contains(where: \.isCompleted) {
            if let index = draft.exercises.firstIndex(where: { $0.exerciseId == item.exerciseId }) {
                draft.exercises[index] = updatedExercise(existing: draft.exercises[index], incoming: item)
            } else {
                var copy = item
                copy.orderIndex = draft.exercises.count
                draft.exercises.append(copy)
            }
        }
        return draft
    }

    /// 当日の完了済み簡易記録だけをドラフト化する。未完了セッションや詳細・不明記録は再開しない。
    private static func todaySimpleDraft(repo: WorkoutRepository) throws -> WorkoutSessionDraft {
        if let completed = try fetchTodayCompletedSimpleSession(repo: repo) {
            return WorkoutSessionDraft(copyingCompleted: completed) ?? WorkoutSessionDraft()
        }
        return WorkoutSessionDraft()
    }

    private static func fetchTodayCompletedSimpleSession(repo: WorkoutRepository) throws -> WorkoutSession? {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: Date())
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
        return try repo.fetchSessions(from: dayStart, to: dayEnd).first(where: \.isSimpleRecord)
    }

    private static func replaceSimpleSession(
        sessionId: UUID,
        draft: WorkoutSessionDraft,
        lookup: [UUID: Exercise],
        repo: WorkoutRepository,
        modelContext: ModelContext
    ) throws -> WorkoutSession {
        guard let existing = try repo.fetchSession(by: sessionId), existing.isSimpleRecord else {
            throw NSError(domain: "SimpleWorkoutSave", code: 2, userInfo: [NSLocalizedDescriptionKey: String(localized: "simple_record_error_save_failed")])
        }
        let wasCompleted = existing.endedAt != nil
        if wasCompleted {
            existing.endedAt = nil
            existing.durationSeconds = nil
        }
        do {
            return try repo.completeIncompleteSession(
                sessionId: sessionId,
                from: draft,
                exerciseLookup: lookup,
                template: nil,
                recordKindRaw: WorkoutRecordKind.simple.rawValue
            )
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    /// 通常記録では当日最大値を維持し、より大きい値だけ更新する。
    private static func updatedExercise(existing: WorkoutExerciseDraft, incoming: WorkoutExerciseDraft) -> WorkoutExerciseDraft {
        var result = existing
        guard let newSet = incoming.sets.first(where: \.isCompleted) else { return result }
        if result.sets.isEmpty {
            var set = newSet
            set.orderIndex = 0
            result.sets = [set]
            return result
        }
        let kind = ExerciseKind(stored: result.exerciseKind)
        if kind == .time {
            let newSeconds = newSet.durationSeconds ?? 0
            if let idx = result.sets.indices.max(by: { (result.sets[$0].durationSeconds ?? 0) < (result.sets[$1].durationSeconds ?? 0) }),
               newSeconds > (result.sets[idx].durationSeconds ?? 0) {
                result.sets[idx].durationSeconds = newSeconds
                result.sets[idx].isCompleted = true
                result.sets[idx].completedAt = newSet.completedAt ?? Date()
            }
        } else if let newWeight = newSet.weight,
                  let idx = result.sets.indices.max(by: { (result.sets[$0].weight ?? 0) < (result.sets[$1].weight ?? 0) }),
                  newWeight > (result.sets[idx].weight ?? 0) {
            result.sets[idx].weight = newWeight
            result.sets[idx].isCompleted = true
            result.sets[idx].completedAt = newSet.completedAt ?? Date()
        }
        return result
    }

    private static func recalculatePersonalRecords(for session: WorkoutSession, modelContext: ModelContext) {
        let service = PersonalRecordService(modelContext: modelContext)
        let exerciseIds = Set(session.workoutExercises.compactMap { we -> UUID? in
            guard let exercise = we.exercise else { return nil }
            guard ExerciseKind(stored: exercise.exerciseKind).participatesInPersonalRecord else { return nil }
            return exercise.id
        })
        for exerciseId in exerciseIds {
            try? service.recalculate(exerciseId: exerciseId)
        }
    }

    private static func parsedSimpleMetric(from text: String, kind: ExerciseKind, displayWeightUnit: String) -> (weightKg: Double?, durationSeconds: Int?)? {
        switch MetricInputValidator.parse(text, kind: kind, displayWeightUnit: displayWeightUnit) {
        case .success(let value):
            return value
        case .failure:
            return nil
        }
    }
}
