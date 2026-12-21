import XCTest
@testable import Kintore

final class AdConsentTests: XCTestCase {
    func testTrackingAllowedOnlyWhenATTAuthorized() {
        XCTAssertTrue(AdConsentPolicy.allowsTracking(.authorized))
        XCTAssertFalse(AdConsentPolicy.allowsTracking(.denied))
        XCTAssertFalse(AdConsentPolicy.allowsTracking(.restricted))
        XCTAssertFalse(AdConsentPolicy.allowsTracking(.notDetermined))
    }

    func testAdsRequireConsentAndSDKStart() {
        XCTAssertFalse(AdConsentPolicy.canShowAds(canRequestAds: false, adsStarted: false))
        XCTAssertFalse(AdConsentPolicy.canShowAds(canRequestAds: false, adsStarted: true))
        XCTAssertFalse(AdConsentPolicy.canShowAds(canRequestAds: true, adsStarted: false))
        XCTAssertTrue(AdConsentPolicy.canShowAds(canRequestAds: true, adsStarted: true))
    }

    func testATTPromptOnlyAfterConsentAndWhenUndetermined() {
        XCTAssertTrue(AdConsentPolicy.shouldRequestATT(afterConsent: true, status: .notDetermined))
        XCTAssertFalse(AdConsentPolicy.shouldRequestATT(afterConsent: false, status: .notDetermined))
        XCTAssertFalse(AdConsentPolicy.shouldRequestATT(afterConsent: true, status: .denied))
        XCTAssertFalse(AdConsentPolicy.shouldRequestATT(afterConsent: true, status: .restricted))
        XCTAssertFalse(AdConsentPolicy.shouldRequestATT(afterConsent: true, status: .authorized))
    }
}
