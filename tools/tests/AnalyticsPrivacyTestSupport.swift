import Foundation
import SwiftUI
import XCTest

@MainActor
enum Track {
    static func applyConsent(_ enabled: Bool) {
        XCTFail("Tests must use an isolated consent store, not the production singleton")
    }
}

extension View {
    func trackScreen(_ name: String) -> some View { self }
}

enum ProfileViewController {
    static let versionString = "1.0.0 (9)"
}

nonisolated enum SketchfabClient {
    static let modelsDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("privacy-test-models")
}
