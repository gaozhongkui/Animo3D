import SwiftUI
import XCTest

@MainActor
final class AnalyticsPrivacyTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUpWithError() throws {
        suite = "analytics-privacy-tests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suite)
    }

    func testFreshInstallIsOffWithoutInvokingAnalytics() {
        var calls: [Bool] = []
        let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { calls.append($0) })
        XCTAssertFalse(store.isEnabled)
        XCTAssertTrue(calls.isEmpty)
    }

    func testExistingSDKPreferencesDoNotCountAsConsent() {
        defaults.set(true, forKey: "FIREBASE_ANALYTICS_COLLECTION_ENABLED")
        defaults.set(true, forKey: "legacy_analytics_enabled")
        let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { _ in
            XCTFail("Existing users must explicitly enable analytics")
        })
        XCTAssertFalse(store.isEnabled)
    }

    func testExplicitEnableIsPersistedAndForwarded() {
        var calls: [Bool] = []
        let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { calls.append($0) })
        store.setEnabled(true)
        XCTAssertTrue(store.isEnabled)
        XCTAssertEqual(calls, [true])
        XCTAssertTrue(defaults.bool(forKey: AnalyticsConsentStore.consentKey))
        let reopened = AnalyticsConsentStore(defaults: defaults, applyConsent: { _ in
            XCTFail("Loading a preference should not start an SDK")
        })
        XCTAssertTrue(reopened.isEnabled)
    }

    func testWithdrawalIsPersistedWithoutChangingProOrOtherPreferences() {
        defaults.set("existing-entitlement", forKey: "pro_entitlement")
        defaults.set("user_stage", forKey: "stage.id")
        var calls: [Bool] = []
        let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { calls.append($0) })
        store.setEnabled(true)
        store.setEnabled(false)
        XCTAssertFalse(store.isEnabled)
        XCTAssertEqual(calls, [true, false])
        XCTAssertEqual(defaults.string(forKey: "pro_entitlement"), "existing-entitlement")
        XCTAssertEqual(defaults.string(forKey: "stage.id"), "user_stage")
        XCTAssertFalse(AnalyticsConsentStore(defaults: defaults, applyConsent: { _ in }).isEnabled)
    }

    func testRepeatedSettingDoesNotRestartAnalytics() {
        var calls: [Bool] = []
        let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { calls.append($0) })
        store.setEnabled(false)
        store.setEnabled(true)
        store.setEnabled(true)
        store.setEnabled(false)
        store.setEnabled(false)
        XCTAssertEqual(calls, [true, false])
    }

    func testLocalMusicNamesAreReplacedWithCategory() {
        XCTAssertEqual(AnalyticsEventParameters.musicIdentifier(nil), "none")
        XCTAssertEqual(AnalyticsEventParameters.musicIdentifier("local_Private name.wav"), "imported")
        XCTAssertEqual(AnalyticsEventParameters.musicIdentifier("music_sample_beat.m4a"), "music_sample_beat.m4a")
    }

    func testPerformanceStartedRedactsAnAccidentalDisplayName() {
        let parameters = AnalyticsEventParameters.sanitise([
            "music": "私人录音",
            "mode": "screen"
        ])
        XCTAssertEqual(parameters["music"] as? String, "imported")
        XCTAssertEqual(parameters["mode"] as? String, "screen")
    }

    func testMusicStatusValuesArePreserved() {
        for status in ["none", "yes", "no", "imported"] {
            let parameters = AnalyticsEventParameters.sanitise(["music": status])
            XCTAssertEqual(parameters["music"] as? String, status)
        }
    }

    func testImportedContentIdentifiersDoNotLeaveDevice() {
        let parameters = AnalyticsEventParameters.sanitise([
            "music": "local_Private song.wav",
            "character": "user_private-avatar",
            "stage": "user_home-photo"
        ])
        XCTAssertEqual(parameters["music"] as? String, "imported")
        XCTAssertEqual(parameters["character"] as? String, "imported")
        XCTAssertEqual(parameters["stage"] as? String, "imported")
    }

    func testURLsAndArbitraryObjectsAreDroppedRatherThanStringified() {
        let parameters = AnalyticsEventParameters.sanitise([
            "path": URL(fileURLWithPath: "/private/personal-file.wav"),
            "object": NSObject(),
            "ok": "yes",
            "ms": 42
        ])
        XCTAssertNil(parameters["path"])
        XCTAssertNil(parameters["object"])
        XCTAssertEqual(parameters["ok"] as? String, "yes")
        XCTAssertEqual(parameters["ms"] as? Int, 42)
    }

    func testAnalyticsParameterLimitsRemainBounded() {
        let key = String(repeating: "a", count: 80)
        let parameters = AnalyticsEventParameters.sanitise([key: String(repeating: "b", count: 150)])
        XCTAssertEqual(parameters.keys.first?.count, 40)
        XCTAssertEqual((parameters.values.first as? String)?.count, 100)
        let many = Dictionary(uniqueKeysWithValues: (0..<50).map { ("field_\($0)", $0 as Any) })
        XCTAssertLessThanOrEqual(AnalyticsEventParameters.sanitise(many).count, 25)
    }

    func testPrivacyChoiceAndExplanationExistInAllLanguages() throws {
        for language in ["en", "de", "es", "fr", "ja", "ko", "pt"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            XCTAssertNotEqual(bundle.localizedString(forKey: "Share Usage Analytics", value: "MISSING", table: nil), "MISSING")
        }
    }

    func testSettingsWithConsentOnOffAndLargeText() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for (language, enabled, largeText) in [("en", false, false), ("de", true, false), ("de", false, true)] {
            let store = AnalyticsConsentStore(defaults: defaults, applyConsent: { _ in })
            store.setEnabled(enabled)
            let window = UIWindow(windowScene: scene)
            let controller = UIHostingController(rootView: SettingsView(analyticsConsent: store)
                .environment(\.locale, Locale(identifier: language))
                .environment(\.dynamicTypeSize, largeText ? .accessibility1 : .large))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            try await Task.sleep(nanoseconds: 350_000_000)
            XCTAssertEqual(store.isEnabled, enabled)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Settings-privacy-\(language)-\(enabled ? "on" : "off")-\(largeText ? "large" : "normal")"
            attachment.lifetime = .keepAlways
            add(attachment)
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}
