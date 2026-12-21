// File: Core/Services/HistoryMaxRecordEditor.swift
// 履歴の日×種目最大値を修正・削除する。簡易記録だけを対象にし、詳細・不明は変更しない。

import Foundation
import SwiftData

enum HistoryMaxRecordEditor {
    static func canEdit(day: Date, exerciseId: UUID, modelContext: ModelContext) -> Bool {
        (try? editableSimpleExercises(on: day, exerciseId: exerciseId, modelContext: modelContext)) != nil
    }

    static func update(
        day: Date,
        exerciseId: UUID,
        metricText: String,
        displayWeightUnit: String,
        modelContext: ModelContext
    ) throws {
        let exercise = try requireExercise(exerciseId, modelContext: modelContext)
        let kind = ExerciseKind(stored: exercise.exerciseKind)
        let parsed: (weightKg: Double?, durationSeconds: Int?)
        switch MetricInputValidator.parse(metricText, kind: kind, displayWeightUnit: displayWeightUnit) {
        case .success(let value):
            parsed = value
        case .failure(let failure):
            throw NSError(
                domain: "HistoryMaxRecordEditor",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: MetricInputValidator.errorMessage(for: failure, kind: kind)]
            )
        }

        let targets = try editableSimpleExercises(on: day, exerciseId: exerciseId, modelContext: modelContext)
        switch kind {
        case .time:
            let newSeconds = parsed.durationSeconds ?? 0
            for we in targets {
                for set in we.sets where set.completedAt != nil {
                    set.durationSeconds = newSeconds
                }
            }
        case .strength, .weightedBodyweight, .cardio:
            let newWeight = parsed.weightKg ?? 0
            for we in targets {
                for set in we.sets where set.completedAt != nil {
                    set.weight = newWeight
                }
            }
        }

        do {
            try modelContext.save()
            try PersonalRecordService(modelContext: modelContext).recalculate(exerciseId: exerciseId)
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    static func delete(
        day: Date,
        exerciseId: UUID,
        modelContext: ModelContext
    ) throws {
        let targets = try editableSimpleExercises(on: day, exerciseId: exerciseId, modelContext: modelContext)

        var sessionsToCheck: [WorkoutSession] = []
        for we in targets {
            if let session = we.session {
                sessionsToCheck.append(session)
            }
            modelContext.delete(we)
        }
        do {
            try modelContext.save()

            for session in sessionsToCheck {
                if session.workoutExercises.isEmpty {
                    modelContext.delete(session)
                }
            }
            try modelContext.save()
            try PersonalRecordService(modelContext: modelContext).recalculate(exerciseId: exerciseId)
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private static func requireExercise(_ id: UUID, modelContext: ModelContext) throws -> Exercise {
        guard let exercise = try ExerciseRepository(modelContext: modelContext).fetchExercise(by: id) else {
            throw NSError(
                domain: "HistoryMaxRecordEditor",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "history_edit_missing")]
            )
        }
        return exercise
    }

    /// その日の該当種目がすべて簡易記録のときだけ返す。詳細・不明が1件でもあれば編集しない。
    private static func editableSimpleExercises(
        on day: Date,
        exerciseId: UUID,
        modelContext: ModelContext
    ) throws -> [WorkoutExercise] {
        let targets = try workoutExercises(on: day, exerciseId: exerciseId, modelContext: modelContext)
        guard !targets.isEmpty else {
            throw NSError(
                domain: "HistoryMaxRecordEditor",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "history_edit_missing")]
            )
        }
        guard targets.allSatisfy({ $0.session?.isSimpleRecord == true }) else {
            throw NSError(
                domain: "HistoryMaxRecordEditor",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "history_edit_readonly")]
            )
        }
        return targets
    }

    private static func workoutExercises(
        on day: Date,
        exerciseId: UUID,
        modelContext: ModelContext
    ) throws -> [WorkoutExercise] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: day)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        let sessions = try WorkoutRepository(modelContext: modelContext).fetchSessions(from: dayStart, to: dayEnd)
        return sessions.flatMap(\.workoutExercises).filter { $0.exercise?.id == exerciseId }
    }
}
