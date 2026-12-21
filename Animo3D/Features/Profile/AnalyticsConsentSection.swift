import SwiftUI

struct AnalyticsConsentSection: View {
    @ObservedObject var store: AnalyticsConsentStore

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.isEnabled },
                set: { store.setEnabled($0) }
            )) {
                Label("Share Usage Analytics", systemImage: "chart.bar.fill")
                    .foregroundStyle(.primary)
            }
            .accessibilityIdentifier("analyticsConsent")
        } footer: {
            Text("Off by default. If enabled, Google Analytics for Firebase receives usage events, app identifiers and technical information to help improve Livo 3D. Your media and file names are not sent. You can turn this off anytime without affecting free or Pro features.")
        }
    }
}
