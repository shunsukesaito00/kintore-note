// File: Modules/Home/HomeViewModel.swift
// ホーム: 種目最大値の入力状態・今日の結果・未完了詳細セッション

import Foundation
import SwiftData

/// 本日すでに保存された種目ごとの最大値（ホーム「今日の結果」）
struct HomeTodayMaxRecord: Identifiable {
    var id: UUID { exerciseId }
    let exerciseId: UUID
    let exerciseName: String
    let kind: ExerciseKind
    let maxWeightKg: Double?
    let durationSeconds: Int?
    let isPersonalBest: Bool
}

/// 本日のトレーニング選択：部位ごとの表示ブロック
struct HomeTodayBodyPartGroup: Identifiable {
    var id: String { bodyPartKey }
    let bodyPartKey: String
    let displayTitle: String
    let exercises: [Exercise]
}

struct HomeExerciseMaxHistory {
    struct RankedWeight: Identifiable {
        let id = UUID()
        let rank: Int
        let weight: Double
        let dateText: String
    }

    let rankedWeights: [RankedWeight]
}

private enum HomeTodayTrainingGrouping {
    static let emptyBodyPartKey = "__body_part_empty__"
    private static let supportedHomeKinds: Set<ExerciseKind> = [.strength, .weightedBodyweight, .time]
    static let preferredBodyPartOrder: [String] = ["胸", "背中", "肩", "脚", "腕", "体幹"]

    static func buildGroups(from allExercises: [Exercise], includeEmptyPreferredParts: Bool = false) -> [HomeTodayBodyPartGroup] {
        let homeEnabled = allExercises.filter { supportedHomeKinds.contains(ExerciseKind(stored: $0.exerciseKind)) }
        var groups = Dictionary(grouping: homeEnabled) { ex -> String in
            let tag = ex.bodyPartTag.trimmingCharacters(in: .whitespacesAndNewlines)
            return tag.isEmpty ? Self.emptyBodyPartKey : tag
        }
        if includeEmptyPreferredParts {
            for part in preferredBodyPartOrder where groups[part] == nil {
                groups[part] = []
            }
        }
        let sortedKeys = groups.keys.sorted { lhs, rhs in
            let leftRank = sortRank(for: lhs)
            let rightRank = sortRank(for: rhs)
            if leftRank != rightRank { return leftRank < rightRank }
            return lhs.localizedCompare(rhs) == .orderedAscending
        }
        return sortedKeys.compactMap { key -> HomeTodayBodyPartGroup? in
            let list = (groups[key] ?? []).sorted { e1, e2 in
                if e1.isFavorite != e2.isFavorite { return e1.isFavorite }
                if e1.sortOrder != e2.sortOrder { return e1.sortOrder < e2.sortOrder }
                return e1.name.localizedCompare(e2.name) == .orderedAscending
            }
            if list.isEmpty, !includeEmptyPreferredParts { return nil }
            if list.isEmpty, key == emptyBodyPartKey { return nil }
            let title: String = if key == Self.emptyBodyPartKey {
                String(localized: "exercise_body_part_other")
            } else {
                key
            }
            return HomeTodayBodyPartGroup(bodyPartKey: key, displayTitle: title, exercises: list)
        }
    }

    private static func sortRank(for key: String) -> Int {
        if key == emptyBodyPartKey || key == "その他" { return 10_000 }
        if let index = preferredBodyPartOrder.firstIndex(of: key) { return index }
        return 5_000
    }
}

@Observable
final class HomeViewModel {
    /// 本日開始の未完了詳細セッション（再開／破棄バナー用）
    var incompleteSession: WorkoutSession?
    /// 今日の完了セッション一覧
    var todaySessions: [WorkoutSession] = []
    /// 今週達成したPR一覧 (PR, 種目名)
    var weeklyPRs: [(PersonalRecord, String)] = []
    /// 本日保存済みの種目最大値一覧
    var todayMaxRecords: [HomeTodayMaxRecord] = []
    var isLoading = false
    var errorMessage: String?

    private let workoutRepository: WorkoutRepositoryProtocol
    private let exerciseRepository: ExerciseRepository
    private let modelContext: ModelContext

    /// 互換用（旧マイメニュー一覧）。本日選択UIは `todayTrainingGroups` を参照。
    var userMenuExercises: [Exercise] = []
    /// プリセット＋ユーザー追加を含む全種目を部位別表示（筋力・加重自体重などボリューム対象のみ）
    var todayTrainingGroups: [HomeTodayBodyPartGroup] = []
    /// ホーム編集シート用。非表示メニューも含めて部位別に表示する。
    var homeMenuEditGroups: [HomeTodayBodyPartGroup] = []
    /// ホームのメニュー選択から非表示にする種目ID。履歴・統計のため Exercise 自体は残す。
    var hiddenHomeExerciseIds: Set<UUID> = []
    /// 今日記録する種目（簡易記録用）
    var selectedTodayExerciseIds: Set<UUID> = []
    /// ホームのドリルダウン第1階層（部位カテゴリ）で現在選択中のキー。
    var selectedTodayBodyPartKey: String?
    /// ホーム上で入力中の記録値（種目タイプに応じて重量または分）。日付キーで UserDefaults に永続化。
    var metricDraftByExerciseId: [UUID: String] = [:]

    init(workoutRepository: WorkoutRepositoryProtocol, modelContext: ModelContext) {
        self.workoutRepository = workoutRepository
        self.exerciseRepository = ExerciseRepository(modelContext: modelContext)
        self.modelContext = modelContext
    }

    func loadRecentSessions() {
        isLoading = true
        errorMessage = nil
        do {
            incompleteSession = try workoutRepository.fetchIncompleteSessionStartedToday(referenceDate: Date())
            loadTodaySessions()
            loadWeeklyPRs()
            rebuildTodayMaxRecords()
            loadUserMenusAndTodaySelection()
        } catch {
            errorMessage = error.localizedDescription
            incompleteSession = nil
            todaySessions = []
            weeklyPRs = []
            todayMaxRecords = []
            userMenuExercises = []
            todayTrainingGroups = []
            homeMenuEditGroups = []
            hiddenHomeExerciseIds = []
            selectedTodayExerciseIds = []
            selectedTodayBodyPartKey = nil
            metricDraftByExerciseId = [:]
        }
        isLoading = false
    }

    /// 未完了の詳細セッションを破棄する。
    func discardIncompleteSession() {
        guard let session = incompleteSession else { return }
        do {
            try workoutRepository.deleteSession(session)
            incompleteSession = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadWeeklyPRs() {
        let cal = Calendar.current
        let now = Date()
        guard let weekStart = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) else {
            weeklyPRs = []
            return
        }
        do {
            let prService = PersonalRecordService(modelContext: modelContext)
            let exRepo = ExerciseRepository(modelContext: modelContext)
            let recentPRs = try prService.fetchRecentPRs(limit: 50)
            weeklyPRs = recentPRs
                .filter { $0.achievedAt >= weekStart }
                .compactMap { pr in
                    guard let ex = try? exRepo.fetchExercise(by: pr.exerciseId) else { return nil }
                    return (pr, ex.name)
                }
        } catch {
            weeklyPRs = []
        }
    }

    private func loadTodaySessions() {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: Date())
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else {
            todaySessions = []
            return
        }
        todaySessions = (try? workoutRepository.fetchSessions(from: dayStart, to: dayEnd)) ?? []
    }

    /// 本日セッションから種目ごとの最大値を組み立てる。
    private func rebuildTodayMaxRecords() {
        struct Acc {
            var name: String
            var kind: ExerciseKind
            var maxWeightKg: Double?
            var durationSeconds: Int?
        }
        var byId: [UUID: Acc] = [:]
        for session in todaySessions where session.endedAt != nil {
            for we in session.workoutExercises {
                guard let ex = we.exercise else { continue }
                let kind = ExerciseKind(stored: ex.exerciseKind)
                var acc = byId[ex.id] ?? Acc(name: ex.name, kind: kind, maxWeightKg: nil, durationSeconds: nil)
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
        let cal = Calendar.current
        let today = Date()
        let prTodayIds = Set(
            weeklyPRs
                .filter { cal.isDate($0.0.achievedAt, inSameDayAs: today) }
                .map { $0.0.exerciseId }
        )
        todayMaxRecords = byId.compactMap { exerciseId, acc in
            let hasValue = (acc.maxWeightKg ?? 0) > 0 || (acc.durationSeconds ?? 0) > 0
            guard hasValue else { return nil }
            return HomeTodayMaxRecord(
                exerciseId: exerciseId,
                exerciseName: acc.name,
                kind: acc.kind,
                maxWeightKg: acc.maxWeightKg,
                durationSeconds: acc.durationSeconds,
                isPersonalBest: prTodayIds.contains(exerciseId)
            )
        }
        .sorted { $0.exerciseName.localizedCompare($1.exerciseName) == .orderedAscending }
    }

    /// 種目カード用の過去ベスト重量（kg）。履歴がなければ nil。
    func bestPastWeightKg(exerciseId: UUID, kind: ExerciseKind) -> Double? {
        maxHistoryForSheet(exerciseId: exerciseId, kind: kind).rankedWeights.first?.weight
    }

    private static let todaySelectionKeyPrefix = "kintore.simpleTodaySelection."
    private static let metricDraftKeyPrefix = "kintore.simpleTodayWeightDraft."
    private static let hiddenHomeExerciseIdsKey = "kintore.hiddenHomeExerciseIds"

    private static func calendarDayKey(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar.current
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    private func loadUserMenusAndTodaySelection() {
        userMenuExercises = (try? exerciseRepository.fetchUserCreatedExercises()) ?? []
        let allExercises = (try? exerciseRepository.fetchAllExercises()) ?? []
        loadHiddenHomeExerciseIds()
        homeMenuEditGroups = HomeTodayTrainingGrouping.buildGroups(from: allExercises, includeEmptyPreferredParts: true)
        let visibleExercises = allExercises.filter { !hiddenHomeExerciseIds.contains($0.id) }
        todayTrainingGroups = HomeTodayTrainingGrouping.buildGroups(from: visibleExercises)
        let day = Self.calendarDayKey(Date())
        let key = Self.todaySelectionKeyPrefix + day
        if let data = UserDefaults.standard.data(forKey: key),
           let uuids = try? JSONDecoder().decode([UUID].self, from: data) {
            selectedTodayExerciseIds = Set(uuids)
        } else {
            selectedTodayExerciseIds = []
        }
        loadMetricDrafts(dayKey: day)
        selectedTodayExerciseIds = selectedTodayExerciseIds.filter { hasValidMetricDraft(for: $0) }
        persistTodaySelection()
        ensureSelectedTodayBodyPart()
    }

    func selectTodayBodyPart(_ key: String) {
        guard todayTrainingGroups.contains(where: { $0.bodyPartKey == key }) else { return }
        selectedTodayBodyPartKey = key
    }

    var selectedTodayBodyPartGroup: HomeTodayBodyPartGroup? {
        guard let key = selectedTodayBodyPartKey else { return todayTrainingGroups.first }
        return todayTrainingGroups.first(where: { $0.bodyPartKey == key }) ?? todayTrainingGroups.first
    }

    private func ensureSelectedTodayBodyPart() {
        guard !todayTrainingGroups.isEmpty else {
            selectedTodayBodyPartKey = nil
            return
        }
        if let key = selectedTodayBodyPartKey,
           todayTrainingGroups.contains(where: { $0.bodyPartKey == key }) {
            return
        }
        selectedTodayBodyPartKey = todayTrainingGroups.first?.bodyPartKey
    }

    private func loadHiddenHomeExerciseIds() {
        guard let data = UserDefaults.standard.data(forKey: Self.hiddenHomeExerciseIdsKey),
              let ids = try? JSONDecoder().decode([UUID].self, from: data) else {
            hiddenHomeExerciseIds = []
            return
        }
        hiddenHomeExerciseIds = Set(ids)
    }

    private func persistHiddenHomeExerciseIds() {
        if hiddenHomeExerciseIds.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.hiddenHomeExerciseIdsKey)
            return
        }
        if let data = try? JSONEncoder().encode(Array(hiddenHomeExerciseIds)) {
            UserDefaults.standard.set(data, forKey: Self.hiddenHomeExerciseIdsKey)
        }
    }

    func hideExerciseFromHome(_ id: UUID) {
        hiddenHomeExerciseIds.insert(id)
        selectedTodayExerciseIds.remove(id)
        metricDraftByExerciseId.removeValue(forKey: id)
        persistHiddenHomeExerciseIds()
        persistTodaySelection()
        persistMetricDrafts()
        loadUserMenusAndTodaySelection()
    }

    func unhideExerciseOnHome(_ id: UUID) {
        hiddenHomeExerciseIds.remove(id)
        persistHiddenHomeExerciseIds()
        loadUserMenusAndTodaySelection()
    }

    @discardableResult
    func addHomeExercise(name: String, bodyPartKey: String) throws -> Exercise {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            throw NSError(
                domain: "HomeViewModel",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: String(localized: "home_menu_add_empty_name")]
            )
        }
        let tag = bodyPartKey.hasPrefix("__")
            ? ""
            : bodyPartKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let count = (try? exerciseRepository.fetchAllExercises().count) ?? 0
        let exercise = Exercise(
            name: trimmedName,
            bodyPartTag: tag,
            equipmentTag: "",
            defaultRestSeconds: 90,
            exerciseKind: ExerciseKind.strength.rawValue,
            isPreset: false,
            isFavorite: false,
            sortOrder: count,
            createdAt: Date()
        )
        try exerciseRepository.insertExercise(exercise)
        loadUserMenusAndTodaySelection()
        let selectKey = tag.isEmpty ? HomeTodayTrainingGrouping.emptyBodyPartKey : tag
        if todayTrainingGroups.contains(where: { $0.bodyPartKey == selectKey })
            || homeMenuEditGroups.contains(where: { $0.bodyPartKey == selectKey }) {
            selectedTodayBodyPartKey = selectKey
        }
        return exercise
    }

    private func loadMetricDrafts(dayKey: String) {
        let wKey = Self.metricDraftKeyPrefix + dayKey
        if let dict = UserDefaults.standard.dictionary(forKey: wKey) as? [String: String] {
            metricDraftByExerciseId = Dictionary(uniqueKeysWithValues: dict.compactMap { key, value in
                guard let u = UUID(uuidString: key) else { return nil }
                return (u, value)
            })
        } else {
            metricDraftByExerciseId = [:]
        }
    }

    private func persistMetricDrafts() {
        let wKey = Self.metricDraftKeyPrefix + Self.calendarDayKey(Date())
        if metricDraftByExerciseId.isEmpty {
            UserDefaults.standard.removeObject(forKey: wKey)
            return
        }
        let dict = Dictionary(uniqueKeysWithValues: metricDraftByExerciseId.map { ($0.key.uuidString, $0.value) })
        UserDefaults.standard.set(dict, forKey: wKey)
    }

    func setMetricDraft(exerciseId: UUID, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            metricDraftByExerciseId.removeValue(forKey: exerciseId)
        } else {
            metricDraftByExerciseId[exerciseId] = text
        }
        persistMetricDrafts()
    }

    /// 種目タイプに応じて、入力値がホーム簡易記録として有効か判定する。
    func hasValidMetricDraft(for exerciseId: UUID, kind explicitKind: ExerciseKind? = nil) -> Bool {
        let raw = (metricDraftByExerciseId[exerciseId] ?? "")
            .replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return false }
        let kind = explicitKind ?? exerciseKind(for: exerciseId)
        switch kind {
        case .strength, .weightedBodyweight, .cardio:
            return MetricInputValidator.isValid(raw, kind: kind, displayWeightUnit: UserDefaults.standard.string(forKey: AppTheme.weightUnitStorageKey) ?? "kg")
        case .time:
            return MetricInputValidator.isValid(raw, kind: kind, displayWeightUnit: "kg")
        }
    }

    /// 今日の簡易記録の保存対象（選択済みかつ MAX 入力あり）。表示順は部位→種目の並びに合わせる。
    func exercisesReadyForSimpleCommit() -> [Exercise] {
        let all = (try? exerciseRepository.fetchAllExercises()) ?? []
        let idToEx = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        var ordered: [Exercise] = []
        for group in todayTrainingGroups {
            for ex in group.exercises {
                if selectedTodayExerciseIds.contains(ex.id), hasValidMetricDraft(for: ex.id, kind: ExerciseKind(stored: ex.exerciseKind)) {
                    ordered.append(ex)
                }
            }
        }
        let included = Set(ordered.map(\.id))
        let orphanIds = selectedTodayExerciseIds.filter { !included.contains($0) }.sorted {
            (idToEx[$0]?.name ?? "") < (idToEx[$1]?.name ?? "")
        }
        for id in orphanIds {
            if let ex = idToEx[id], hasValidMetricDraft(for: id, kind: ExerciseKind(stored: ex.exerciseKind)) {
                ordered.append(ex)
            }
        }
        return ordered
    }

    /// 簡易記録保存成功後に、保存した種目の選択と下書きを消す（再保存の誤操作と表示の食い違いを防ぐ）。
    func clearTodaySelectionAfterCommit() {
        let committedIds = selectedTodayExerciseIds
        selectedTodayExerciseIds.removeAll()
        for id in committedIds {
            metricDraftByExerciseId.removeValue(forKey: id)
        }
        let day = Self.calendarDayKey(Date())
        UserDefaults.standard.removeObject(forKey: Self.todaySelectionKeyPrefix + day)
        persistMetricDrafts()
    }

    func setTodayExerciseSelected(_ id: UUID, selected: Bool) {
        if selected {
            selectedTodayExerciseIds.insert(id)
        } else {
            selectedTodayExerciseIds.remove(id)
            metricDraftByExerciseId.removeValue(forKey: id)
            persistMetricDrafts()
        }
        persistTodaySelection()
    }

    private func persistTodaySelection() {
        let key = Self.todaySelectionKeyPrefix + Self.calendarDayKey(Date())
        let arr = Array(selectedTodayExerciseIds)
        if let data = try? JSONEncoder().encode(arr) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    /// シート入力時の保存補助。入力が空なら下書きを削除、値が有効なら選択状態にして保存する。
    func applyTodayMetricFromSheet(exerciseId: UUID, text: String, kind: ExerciseKind) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard hasValidMetricText(trimmed, kind: kind) else { return }
        setTodayExerciseSelected(exerciseId, selected: true)
        setMetricDraft(exerciseId: exerciseId, text: trimmed)
    }

    func metricValidationError(exerciseId: UUID, text: String, kind: ExerciseKind, displayWeightUnit: String) -> String? {
        switch MetricInputValidator.parse(text, kind: kind, displayWeightUnit: displayWeightUnit) {
        case .success:
            return nil
        case .failure(let failure):
            return MetricInputValidator.errorMessage(for: failure, kind: kind)
        }
    }

    func todaySavedMetricText(exerciseId: UUID, kind: ExerciseKind, displayWeightUnit: String) -> String? {
        guard let record = todayMaxRecords.first(where: { $0.exerciseId == exerciseId }) else { return nil }
        switch kind {
        case .time:
            guard let seconds = record.durationSeconds, seconds > 0 else { return nil }
            return "\(max(1, Int(round(Double(seconds) / 60.0))))"
        case .strength, .weightedBodyweight, .cardio:
            guard let kg = record.maxWeightKg, kg > 0 else { return nil }
            let display = displayWeightUnit == "lb" ? AppFormatters.kilogramsToPounds(kg) : kg
            return AppFormatters.formatWeightNumber(display)
        }
    }

    /// 重量入力シート用: その種目の過去重量を重い順に3件返す。
    func maxHistoryForSheet(exerciseId: UUID, kind: ExerciseKind) -> HomeExerciseMaxHistory {
        guard kind == .strength || kind == .weightedBodyweight else {
            return HomeExerciseMaxHistory(rankedWeights: [])
        }
        let history = (try? workoutRepository.fetchHistoryForExercise(exerciseId: exerciseId, limit: 50, from: nil, to: nil)) ?? []
        let candidates: [(weight: Double, date: Date)] = history.flatMap { workoutExercise, session in
            workoutExercise.sets.compactMap { set in
                guard let weight = set.weight, weight > 0 else { return nil }
                return (weight, session.endedAt ?? session.startedAt)
            }
        }
        let ranked = candidates
            .sorted {
                if $0.weight != $1.weight { return $0.weight > $1.weight }
                return $0.date > $1.date
            }
            .prefix(3)
            .enumerated()
            .map { index, item in
                HomeExerciseMaxHistory.RankedWeight(
                    rank: index + 1,
                    weight: item.weight,
                    dateText: AppFormatters.formatDateWithWeekday(item.date)
                )
            }
        return HomeExerciseMaxHistory(rankedWeights: Array(ranked))
    }

    private func hasValidMetricText(_ rawText: String, kind: ExerciseKind) -> Bool {
        MetricInputValidator.isValid(rawText, kind: kind, displayWeightUnit: UserDefaults.standard.string(forKey: AppTheme.weightUnitStorageKey) ?? "kg")
    }

    private func exerciseKind(for exerciseId: UUID) -> ExerciseKind {
        for group in homeMenuEditGroups {
            if let ex = group.exercises.first(where: { $0.id == exerciseId }) {
                return ExerciseKind(stored: ex.exerciseKind)
            }
        }
        return .strength
    }
}
