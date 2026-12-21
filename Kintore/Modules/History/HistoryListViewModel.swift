// File: Modules/History/HistoryListViewModel.swift
// 履歴: 日×種目最大値の一覧（セッションは補助）

import Foundation
import SwiftData

/// ある日の種目1件分の最大値
struct HistoryExerciseMaxRow: Identifiable {
    var id: UUID { exerciseId }
    let exerciseId: UUID
    let exerciseName: String
    let bodyPart: String
    let kind: ExerciseKind
    let maxWeightKg: Double?
    let durationSeconds: Int?
    /// その日の該当種目が簡易記録だけのとき true。詳細・不明は閲覧のみ。
    let canEdit: Bool
}

/// 1日分の種目MAXまとめ
struct HistoryDayMaxGroup: Identifiable {
    var id: Date { dayStart }
    let dayStart: Date
    let records: [HistoryExerciseMaxRow]
    /// 補助: その日のセッション詳細へ
    let sessionIds: [UUID]
}

@Observable
final class HistoryListViewModel {
    var sessions: [WorkoutSession] = []
    var isLoading = false
    var isLoadingMore = false
    var hasMore = true
    var errorMessage: String?

    private let pageSize = 100
    private let workoutRepository: WorkoutRepositoryProtocol

    init(workoutRepository: WorkoutRepositoryProtocol) {
        self.workoutRepository = workoutRepository
    }

    func load() {
        isLoading = true
        errorMessage = nil
        hasMore = true
        do {
            let fetched = try workoutRepository.fetchRecentSessions(limit: pageSize, before: nil)
            sessions = fetched.filter { $0.endedAt != nil }
            hasMore = fetched.count >= pageSize
        } catch {
            errorMessage = error.localizedDescription
            sessions = []
        }
        isLoading = false
    }

    func loadMore() {
        guard hasMore, !isLoadingMore, let last = sessions.last else { return }
        isLoadingMore = true
        do {
            let next = try workoutRepository.fetchRecentSessions(limit: pageSize, before: last.startedAt)
            sessions.append(contentsOf: next.filter { $0.endedAt != nil })
            hasMore = next.count >= pageSize
        } catch {
            hasMore = false
        }
        isLoadingMore = false
    }

    func fetchSessions(on date: Date, bodyPart: String?) -> [WorkoutSession] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: date)
        let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        do {
            let sessions = try workoutRepository.fetchSessions(from: dayStart, to: dayEnd)
            guard let bodyPart, !bodyPart.isEmpty else { return sessions }
            return sessions.filter { session in
                session.workoutExercises.contains { $0.exercise?.bodyPartTag == bodyPart }
            }
        } catch {
            return []
        }
    }

    /// 選択日の種目MAX一覧
    func maxGroup(on date: Date, bodyPart: String?) -> HistoryDayMaxGroup {
        let daySessions = fetchSessions(on: date, bodyPart: nil)
        let dayStart = Calendar.current.startOfDay(for: date)
        return Self.buildDayGroup(dayStart: dayStart, sessions: daySessions, bodyPartFilter: bodyPart)
    }

    /// タイムライン用: 読み込み済みセッションを日ごとに種目MAXへ集約
    func timelineDayGroups(bodyPart: String?) -> [HistoryDayMaxGroup] {
        let cal = Calendar.current
        var buckets: [Date: [WorkoutSession]] = [:]
        for session in sessions {
            let day = cal.startOfDay(for: session.startedAt)
            buckets[day, default: []].append(session)
        }
        return buckets.keys.sorted(by: >).compactMap { day in
            let group = Self.buildDayGroup(
                dayStart: day,
                sessions: buckets[day] ?? [],
                bodyPartFilter: bodyPart
            )
            return group.records.isEmpty ? nil : group
        }
    }

    private static func buildDayGroup(
        dayStart: Date,
        sessions: [WorkoutSession],
        bodyPartFilter: String?
    ) -> HistoryDayMaxGroup {
        struct Acc {
            var name: String
            var bodyPart: String
            var kind: ExerciseKind
            var maxWeightKg: Double?
            var durationSeconds: Int?
            var onlySimple: Bool
        }
        var byId: [UUID: Acc] = [:]
        let completed = sessions.filter { $0.endedAt != nil }
        for session in completed {
            for we in session.workoutExercises {
                guard let ex = we.exercise else { continue }
                let part = ex.bodyPartTag.trimmingCharacters(in: .whitespacesAndNewlines)
                if let filter = bodyPartFilter, !filter.isEmpty, part != filter {
                    continue
                }
                let kind = ExerciseKind(stored: ex.exerciseKind)
                var acc = byId[ex.id] ?? Acc(name: ex.name, bodyPart: part, kind: kind, maxWeightKg: nil, durationSeconds: nil, onlySimple: true)
                acc.onlySimple = acc.onlySimple && session.isSimpleRecord
                switch kind {
                case .time:
                    let best = we.sets.compactMap(\.durationSeconds).filter { $0 > 0 }.max()
                    if let best, best > (acc.durationSeconds ?? 0) {
                        acc.durationSeconds = best
                    }
                case .strength, .weightedBodyweight, .cardio:
                    let best = we.sets.compactMap(\.weight).filter { $0 > 0 }.max()
                    if let best, best > (acc.maxWeightKg ?? 0) {
                        acc.maxWeightKg = best
                    }
                }
                byId[ex.id] = acc
            }
        }
        let records = byId.compactMap { exerciseId, acc -> HistoryExerciseMaxRow? in
            let hasValue = (acc.maxWeightKg ?? 0) > 0 || (acc.durationSeconds ?? 0) > 0
            guard hasValue else { return nil }
            return HistoryExerciseMaxRow(
                exerciseId: exerciseId,
                exerciseName: acc.name,
                bodyPart: acc.bodyPart,
                kind: acc.kind,
                maxWeightKg: acc.maxWeightKg,
                durationSeconds: acc.durationSeconds,
                canEdit: acc.onlySimple
            )
        }
        .sorted { $0.exerciseName.localizedCompare($1.exerciseName) == .orderedAscending }

        return HistoryDayMaxGroup(
            dayStart: dayStart,
            records: records,
            sessionIds: completed.map(\.id)
        )
    }
}
