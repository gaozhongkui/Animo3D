import SwiftUI

// MARK: - Settings

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var analyticsConsent: AnalyticsConsentStore = .shared
    @State private var cacheSize = StorageManager.getCacheSize()

    static let termsURL = URL(string: "https://sites.google.com/view/livo3dtermsofservice")!
    static let privacyURL = URL(string: "https://sites.google.com/view/livo3dprivacypolicy")!

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                LivoMark()
                Text("Settings")
                    .font(.title.bold())
                    .tracking(-0.8)
                Spacer()
                CircleButton(system: "xmark") { dismiss() }
                    .accessibilityLabel("Close")
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)

            List {
                Section {
                    Button(action: clearCache) {
                        HStack(spacing: 16) {
                            settingIcon("trash.fill")
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("Clear Cache")).foregroundStyle(LivoTheme.ink).font(.headline)
                                Text(cacheSize).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                AnalyticsConsentSection(store: analyticsConsent)

                Section {
                    Link(destination: Self.termsURL) {
                        settingRow("doc.text.fill", title: L("Terms of Service"))
                    }
                    Link(destination: Self.privacyURL) {
                        settingRow("hand.raised.fill", title: L("Privacy Policy"))
                    }
                }

                Section {
                    HStack(spacing: 16) {
                        settingIcon("info.circle.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("About Livo")).foregroundStyle(LivoTheme.ink).font(.headline)
                            Text(ProfileViewController.versionString).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(LivoTheme.paper.ignoresSafeArea())
        .tint(LivoTheme.accent)
        .trackScreen("Settings")
    }

    private func settingIcon(_ system: String) -> some View {
        Image(systemName: system)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(LivoTheme.ink)
            .frame(width: 32, height: 32)
            .background(LivoTheme.paper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func settingRow(_ system: String, title: String) -> some View {
        HStack(spacing: 16) {
            settingIcon(system)
            Text(title).foregroundStyle(LivoTheme.ink).font(.headline)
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
