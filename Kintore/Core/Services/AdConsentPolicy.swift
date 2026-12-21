// File: Core/Services/AdConsentPolicy.swift
// ATT / UMP の結果から、トラッキングと広告表示の可否だけを決める。

import Foundation

enum TrackingAuthorizationState: Equatable {
    case notDetermined
    case restricted
    case denied
    case authorized
}

enum AdConsentPolicy {
    /// ATT 許可時だけトラッキングを許可する。拒否・制限・未確定は不可。
    static func allowsTracking(_ status: TrackingAuthorizationState) -> Bool {
        status == .authorized
    }

    /// UMP が広告リクエストを許可し、SDK 初期化が終わったときだけ広告を出す。
    static func canShowAds(canRequestAds: Bool, adsStarted: Bool) -> Bool {
        canRequestAds && adsStarted
    }

    /// 同意取得後、ATT が未確定のときだけ OS の許可ダイアログを出す。
    static func shouldRequestATT(afterConsent canRequestAds: Bool, status: TrackingAuthorizationState) -> Bool {
        canRequestAds && status == .notDetermined
    }
}
