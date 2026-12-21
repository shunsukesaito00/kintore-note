// File: Core/Services/WorkoutFinishInterstitialPresenter.swift
// トレーニング保存成功のあと、完了画面を閉じたタイミングでインタースティシャルを表示する。

import Foundation
import GoogleMobileAds
import UIKit

/// 広告 SDK のオブジェクトをメインスレッドのみで扱う前提で、ロード完了ハンドラから MainActor へ渡すための合意。
extension InterstitialAd: @unchecked Sendable {}

@MainActor
final class WorkoutFinishInterstitialPresenter: NSObject, FullScreenContentDelegate {
    static let shared = WorkoutFinishInterstitialPresenter()

    private var pendingCompletion: (() -> Void)?
    private var retainedAd: InterstitialAd?
    private var isPresenting = false

    private override init() {
        super.init()
    }

    /// 保存成功の直後に回数だけ加算する。広告表示の成否とは独立。
    @discardableResult
    func recordSuccessfulSave() -> Int {
        WorkoutFinishInterstitialPolicy.recordSuccessfulSave()
    }

    /// 完了画面を閉じたあとなどに呼ぶ。回数は加算しない。
    /// 広告の成否は保存結果に影響しない。
    func presentAfterSuccessfulSaveIfNeeded(shouldPresentInterstitial: Bool = true, completion: @escaping () -> Void = {}) {
        guard shouldPresentInterstitial else {
            completion()
            return
        }
        guard !(PremiumService.isPremiumPurchaseOffered && PremiumService.shared.isPremium) else {
            completion()
            return
        }
        let count = WorkoutFinishInterstitialPolicy.currentCount()
        guard WorkoutFinishInterstitialPolicy.shouldShow(afterSuccessfulSaveCount: count) else {
            completion()
            return
        }
        guard AdConsentManager.shared.canShowAds else {
            completion()
            return
        }
        guard !isPresenting else {
            completion()
            return
        }
        isPresenting = true
        pendingCompletion = completion
        let unitID = AdMobConfiguration.interstitialWorkoutFinishAdUnitID
        InterstitialAd.load(with: unitID, request: Request()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else {
                    completion()
                    return
                }
                guard let ad else {
                    self.clearPendingAndFinish()
                    return
                }
                self.retainedAd = ad
                ad.fullScreenContentDelegate = self
                guard let presenter = UIApplication.kintore_topViewController() else {
                    self.clearPendingAndFinish()
                    return
                }
                ad.present(from: presenter)
            }
        }
    }

    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) {
        clearPendingAndFinish()
    }

    func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        clearPendingAndFinish()
    }

    private func clearPendingAndFinish() {
        let block = pendingCompletion
        pendingCompletion = nil
        retainedAd = nil
        isPresenting = false
        block?()
    }
}
