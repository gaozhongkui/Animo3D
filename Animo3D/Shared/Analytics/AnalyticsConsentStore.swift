import Combine
import Foundation

@MainActor
final class AnalyticsConsentStore: ObservableObject {
    static let consentKey = "privacy.analyticsConsent.v1"
    static let shared = AnalyticsConsentStore(applyConsent: { Track.applyConsent($0) })

    @Published private(set) var isEnabled: Bool

    private let defaults: UserDefaults
    private let applyConsent: (Bool) -> Void

    init(
        defaults: UserDefaults = .standard,
        applyConsent: @escaping (Bool) -> Void
    ) {
        self.defaults = defaults
        self.applyConsent = applyConsent
        // Existing installs also need an explicit choice; previous SDK settings are not consent.
        isEnabled = defaults.bool(forKey: Self.consentKey)
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        defaults.set(enabled, forKey: Self.consentKey)
        isEnabled = enabled
        applyConsent(enabled)
    }
}
