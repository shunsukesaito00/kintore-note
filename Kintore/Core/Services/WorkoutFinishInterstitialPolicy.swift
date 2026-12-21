// File: Core/Services/WorkoutFinishInterstitialPolicy.swift
// 保存成功後の全画面広告判定。既存カウンターキーを引き継ぐ。

import Foundation

enum WorkoutFinishInterstitialPolicy {
    static let completionCountKey = "kintore.workoutFinishInterstitialCompletionCount"

    /// 既存ユーザーの回数はそのまま使う。最初の3回は出さず、以降は4回に1回。
    static func shouldShow(afterSuccessfulSaveCount count: Int) -> Bool {
        count > 3 && count.isMultiple(of: 4)
    }

    @discardableResult
    static func recordSuccessfulSave(defaults: UserDefaults = .standard) -> Int {
        let next = defaults.integer(forKey: completionCountKey) + 1
        defaults.set(next, forKey: completionCountKey)
        return next
    }

    static func currentCount(defaults: UserDefaults = .standard) -> Int {
        defaults.integer(forKey: completionCountKey)
    }

    /// 永続化できたときだけ回数を加算する。
    @discardableResult
    static func recordIfPersisted(_ persisted: Bool, defaults: UserDefaults = .standard) -> Bool {
        guard persisted else { return false }
        recordSuccessfulSave(defaults: defaults)
        return true
    }
}
