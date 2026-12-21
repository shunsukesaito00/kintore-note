// File: Modules/Statistics/StatisticsViewModel.swift
// 統計画面のデータ取得・集計結果の保持。View は表示専念。

import Foundation
import SwiftData

@Observable
final class StatisticsViewModel {
    struct BodyPartBalanceItem {
        let bodyPart: String
        let count: Int
        let ratio: Double
    }

    struct ExerciseGrowthSnapshot: Identifiable {
        var id: UUID { exerciseId }
        let exerciseId: UUID
        let name: String
        let bodyPart: String
        let kind: ExerciseKind
        let executionCount: Int
        let recentDate: Date?
        let recentWeightKg: Double
        let maxWeightKg: Double
        let recentVolume: Double
        let trendPoints: [ExerciseTrendPointDTO]
    }

    var workoutCountAll: Int = 0
    /// 今週（カレンダー週の開始〜現在まで）の完了セッション数。ホームの週目標と同一基準。
    var workoutCountWeek: Int = 0
    var workoutCountMonth: Int = 0
    /// 設定の「週のトレーニング目標」（0＝未設定）
    var weeklyWorkoutGoalSessions: Int = 0
    var totalVolume: Double = 0
    var currentStreakWeeks: Int = 0
    var weeklySessionCounts: [(weekStart: Date, count: Int)] = []
    /// 週別の平均種目数（記録推移チャート用）
    var weeklyAverageExerciseCounts: [(weekStart: Date, average: Double)] = []
    var bodyPartCounts: [(bodyPart: String, count: Int)] = []
    var recentPRs: [(PersonalRecord, String)] = []
    /// 部位別ボリューム（分析タブ）
    var bodyPartVolumes: [(bodyPart: String, volume: Double)] = []
    /// 直近14日で最大部位負荷の20%未満の標準部位
    var undertrainedBodyParts: [String] = []
    var recent30DaysTrainingCount: Int = 0
    var averageDuration: Double = 0
    var averageExercises: Double = 0
    var exerciseGrowthSnapshots: [ExerciseGrowthSnapshot] = []
    var weekdaySessionSummaries: [WorkoutStatsService.WeekdayTrainingSummary] = []

    var previousWeekSessionCount: Int = 0
    var weekSessionDelta: Int = 0
    var previousMonthSessionCount: Int = 0
    var monthSessionDelta: Int = 0

    /// 期間内に達成日がある PR 件数
    var prAchievedWeek: Int = 0
    var prAchievedMonth: Int = 0
    /// PR レコード総数（全期間・種目数に相当）
    var prRecordCountAll: Int = 0

    var trainingDaysLast12Weeks: [Date: Int] = [:]

    var insightMessage: String?
    var insightIcon: String = "lightbulb.fill"

    private(set) var chartWeekCount = 12

    var weeklyGoalProgress: Double? {
        guard weeklyWorkoutGoalSessions > 0 else { return nil }
        return min(1, Double(workoutCountWeek) / Double(weeklyWorkoutGoalSessions))
    }

    var bodyPartBalanceTopItems: [BodyPartBalanceItem] {
        let top = Array(bodyPartCounts.prefix(5))
        let total = top.reduce(0) { $0 + $1.count }
        guard total > 0 else { return [] }
        return top.map {
            BodyPartBalanceItem(
                bodyPart: $0.bodyPart,
                count: $0.count,
                ratio: Double($0.count) / Double(total)
            )
        }
    }

    func load(modelContext: ModelContext) {
        do {
            let stats = WorkoutStatsService(modelContext: modelContext)
            let prService = PersonalRecordService(modelContext: modelContext)
            let exRepo = ExerciseRepository(modelContext: modelContext)
            let exerciseReviewService = ExerciseReviewService(modelContext: modelContext)

            let calendar = Calendar.current
            let now = Date()
            let weekStart = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) ?? now
            let monthStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
            let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? now

            chartWeekCount = 12

            let settingsRepo = SettingsRepository(modelContext: modelContext)
            weeklyWorkoutGoalSessions = (try? settingsRepo.fetchUserPreference())?.weeklyWorkoutGoalSessions ?? 0

            workoutCountAll = try stats.workoutCount(from: nil, to: nil)
            workoutCountWeek = try stats.workoutCount(from: weekStart, to: now)
            workoutCountMonth = try stats.workoutCount(from: monthStart, to: monthEnd)

            totalVolume = try stats.totalVolumeAllCompletedSessions()

            let prs = try prService.fetchRecentPRs(limit: 20)
            recentPRs = prs.compactMap { pr -> (PersonalRecord, String)? in
                guard let ex = try? exRepo.fetchExercise(by: pr.exerciseId) else { return nil }
                return (pr, ex.name)
            }

            bodyPartCounts = try stats.bodyPartSessionCounts()
            let agg = try stats.bodyPartAggregates(in: nil)
            bodyPartVolumes = agg.volumes
            undertrainedBodyParts = try stats.undertrainedCanonicalBodyParts()
            let allExercises = try exRepo.fetchAllExercises()

            weeklySessionCounts = try stats.weeklySessionCounts(weekCount: chartWeekCount)
            weeklyAverageExerciseCounts = try stats.weeklyAverageExerciseCounts(weekCount: chartWeekCount)
            currentStreakWeeks = try stats.currentStreakWeeks()
            recent30DaysTrainingCount = try stats.trainingDaysCount(lastDays: 30)
            weekdaySessionSummaries = try stats.weekdaySessionCounts(lastDays: 90)
            averageDuration = try stats.averageSessionDuration()
            averageExercises = try stats.averageExerciseCountPerSession()

            let exerciseTrendStart = calendar.date(byAdding: .month, value: -6, to: now)
            exerciseGrowthSnapshots = allExercises.compactMap { exercise in
                let kind = ExerciseKind(stored: exercise.exerciseKind)
                guard let kpi = try? exerciseReviewService.exerciseKpi(exerciseId: exercise.id, start: exerciseTrendStart, limit: 120) else {
                    return nil
                }
                let points = (try? exerciseReviewService.exerciseTrendPoints(exerciseId: exercise.id, start: exerciseTrendStart, limit: 40)) ?? []
                return ExerciseGrowthSnapshot(
                    exerciseId: exercise.id,
                    name: exercise.name,
                    bodyPart: exercise.bodyPartTag.isEmpty ? "その他" : exercise.bodyPartTag,
                    kind: kind,
                    executionCount: kpi.executionCount,
                    recentDate: kpi.recentDate,
                    recentWeightKg: kpi.recentWeight,
                    maxWeightKg: kpi.maxWeight,
                    recentVolume: kpi.recentVolume,
                    trendPoints: points
                )
            }
            .filter { $0.executionCount > 0 }
            .sorted {
                if $0.executionCount != $1.executionCount { return $0.executionCount > $1.executionCount }
                return $0.maxWeightKg > $1.maxWeightKg
            }

            let prevWeekStart = calendar.date(byAdding: .weekOfYear, value: -1, to: weekStart) ?? weekStart
            previousWeekSessionCount = try stats.workoutCount(from: prevWeekStart, to: weekStart)
            weekSessionDelta = workoutCountWeek - previousWeekSessionCount

            let prevMonthStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
            previousMonthSessionCount = try stats.workoutCount(from: prevMonthStart, to: monthStart)
            monthSessionDelta = workoutCountMonth - previousMonthSessionCount

            prAchievedWeek = try prService.countAchievedBetween(start: weekStart, end: now)
            prAchievedMonth = try prService.countAchievedBetween(start: monthStart, end: monthEnd)
            prRecordCountAll = try prService.countAllRecords()

            trainingDaysLast12Weeks = try stats.dailySessionCounts(weekCount: 12)

            updateInsight()
        } catch {
            resetToDefaults()
        }
    }

    private func updateInsight() {
        let topPart = bodyPartCounts.first?.bodyPart

        if currentStreakWeeks >= 4 {
            insightMessage = String(format: String(localized: "insight_streak_strong"), currentStreakWeeks)
            insightIcon = "flame.fill"
            return
        }

        if weekSessionDelta > 0 {
            insightMessage = String(format: String(localized: "insight_session_up"), weekSessionDelta)
            insightIcon = "arrow.up.right"
            return
        }

        if prAchievedWeek > 0 {
            insightMessage = String(format: String(localized: "insight_recent_pr"), recentPRs.first?.1 ?? "")
            insightIcon = "trophy.fill"
            return
        }

        if let part = topPart, !part.isEmpty {
            insightMessage = String(format: String(localized: "insight_top_body_part"), part)
            insightIcon = "figure.strengthtraining.traditional"
            return
        }

        if !recentPRs.isEmpty {
            insightMessage = String(format: String(localized: "insight_recent_pr"), recentPRs.first?.1 ?? "")
            insightIcon = "trophy.fill"
            return
        }

        if workoutCountAll == 0 {
            insightMessage = String(localized: "insight_get_started")
            insightIcon = "plus.circle.fill"
            return
        }

        insightMessage = nil
    }

    private func resetToDefaults() {
        workoutCountAll = 0
        workoutCountWeek = 0
        workoutCountMonth = 0
        weeklyWorkoutGoalSessions = 0
        totalVolume = 0
        currentStreakWeeks = 0
        weeklySessionCounts = []
        weeklyAverageExerciseCounts = []
        bodyPartCounts = []
        recentPRs = []
        bodyPartVolumes = []
        undertrainedBodyParts = []
        recent30DaysTrainingCount = 0
        weekdaySessionSummaries = []
        averageDuration = 0
        averageExercises = 0
        exerciseGrowthSnapshots = []
        chartWeekCount = 12
        previousWeekSessionCount = 0
        weekSessionDelta = 0
        previousMonthSessionCount = 0
        monthSessionDelta = 0
        prAchievedWeek = 0
        prAchievedMonth = 0
        prRecordCountAll = 0
        trainingDaysLast12Weeks = [:]
        insightMessage = nil
    }
}
