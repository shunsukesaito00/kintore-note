// File: Core/Services/AdConsentManager.swift
// UMP 同意 → ATT → 広告 SDK 初期化。同意前に広告リクエストしない。

import AppTrackingTransparency
import Combine
import Foundation
import GoogleMobileAds
import UIKit
import UserMessagingPlatform

@MainActor
final class AdConsentManager: ObservableObject {
    static let shared = AdConsentManager()

    @Published private(set) var canShowAds = false
    @Published private(set) var isPrivacyOptionsRequired = false
    @Published private(set) var trackingStatus: TrackingAuthorizationState = .notDetermined

    private var gatherTask: Task<Void, Never>?
    private var didStartMobileAds = false

    private init() {
        trackingStatus = Self.currentTrackingStatus()
    }

    /// 起動時と同意変更後に呼ぶ。同時呼び出しは1本にまとめる。
    func gatherConsentIfNeeded() async {
        if let gatherTask {
            await gatherTask.value
            return
        }
        let task = Task { await self.performGather() }
        gatherTask = task
        await task.value
        gatherTask = nil
    }

    func presentPrivacyOptions() async {
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: UIApplication.kintore_topViewController())
        } catch {
            #if DEBUG
            print("[AdConsent] privacy options failed: \(error.localizedDescription)")
            #endif
        }
        await refreshAfterConsentChange()
    }

    private func performGather() async {
        let parameters = RequestParameters()
        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: parameters)
            try await ConsentForm.loadAndPresentIfRequired(from: UIApplication.kintore_topViewController())
        } catch {
            #if DEBUG
            print("[AdConsent] consent update failed: \(error.localizedDescription)")
            #endif
        }
        await refreshAfterConsentChange()
    }

    private func refreshAfterConsentChange() async {
        isPrivacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        trackingStatus = Self.currentTrackingStatus()

        let canRequestAds = ConsentInformation.shared.canRequestAds
        if AdConsentPolicy.shouldRequestATT(afterConsent: canRequestAds, status: trackingStatus) {
            trackingStatus = await Self.requestATT()
        }

        applyPrivacyConfiguration()

        guard canRequestAds else {
            canShowAds = false
            return
        }

        startMobileAdsIfNeeded()
        canShowAds = AdConsentPolicy.canShowAds(canRequestAds: canRequestAds, adsStarted: didStartMobileAds)
    }

    private func applyPrivacyConfiguration() {
        let allowTracking = AdConsentPolicy.allowsTracking(trackingStatus)
        MobileAds.shared.requestConfiguration.publisherPrivacyPersonalizationState = allowTracking ? .default : .disabled
        MobileAds.shared.requestConfiguration.setPublisherFirstPartyIDEnabled(allowTracking)
    }

    private func startMobileAdsIfNeeded() {
        guard !didStartMobileAds else { return }
        didStartMobileAds = true
        MobileAds.shared.start(completionHandler: nil)
    }

    private static func currentTrackingStatus() -> TrackingAuthorizationState {
        map(ATTrackingManager.trackingAuthorizationStatus)
    }

    private static func requestATT() async -> TrackingAuthorizationState {
        await withCheckedContinuation { continuation in
            ATTrackingManager.requestTrackingAuthorization { status in
                continuation.resume(returning: map(status))
            }
        }
    }

    private static func map(_ status: ATTrackingManager.AuthorizationStatus) -> TrackingAuthorizationState {
        switch status {
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        case .notDetermined: return .notDetermined
        @unknown default: return .notDetermined
        }
    }
}
