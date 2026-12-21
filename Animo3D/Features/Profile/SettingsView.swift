import SwiftUI

// MARK: - Settings

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var analyticsConsent: AnalyticsConsentStore = .shared
    @State private var cacheSize = StorageManager.getCacheSize()

    static let termsURL = URL(string: "https://sites.google.com/view/livo3dtermsofservice")!
    static let privacyURL = URL(string: "https://sites.google.com/view/livo3dprivacypolicy")!

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color(.systemGroupedBackground).ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text(L("Settings"))
                        .font(.system(size: 28, weight: .black, design: .rounded))
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 70)
                .padding(.bottom, 20)

                List {
                    Section {
                        Button(action: clearCache) {
                            HStack(spacing: 16) {
                                settingIcon("trash.fill", color: 0xFF3B30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L("Clear Cache")).foregroundStyle(.primary).font(.headline)
                                    Text(cacheSize).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    AnalyticsConsentSection(store: analyticsConsent)

                    Section {
                        Link(destination: Self.termsURL) {
                            settingRow("doc.text.fill", color: 0x5856D6, title: L("Terms of Service"))
                        }
                        Link(destination: Self.privacyURL) {
                            settingRow("hand.raised.fill", color: 0x34C759, title: L("Privacy Policy"))
                        }
                    }

                    Section {
                        HStack(spacing: 16) {
                            settingIcon("info.circle.fill", color: 0x007AFF)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("About Livo")).foregroundStyle(.primary).font(.headline)
                                Text(ProfileViewController.versionString).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)

            CircleButton(system: "xmark") { dismiss() }
                .padding(.leading, 20)
                .padding(.top, 10)
        }
        .trackScreen("Settings")
    }

    private func settingIcon(_ system: String, color: UInt) -> some View {
        Image(systemName: system)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(Color(rgb: color), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func settingRow(_ system: String, color: UInt, title: String) -> some View {
        HStack(spacing: 16) {
            settingIcon(system, color: color)
            Text(title).foregroundStyle(.primary).font(.headline)
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(.tertiary)
        }
    }

    private func clearCache() {
        HapticManager.medium()
        StorageManager.clearCache()
        HapticManager.success()
        cacheSize = StorageManager.getCacheSize()
    }
}
