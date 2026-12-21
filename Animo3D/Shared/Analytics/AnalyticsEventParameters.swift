import Foundation

nonisolated enum AnalyticsEventParameters {
    // A display name can be a private filename without the local_ prefix.
    private static let allowedMusicValues: Set<String> = {
        var values: Set<String> = ["none", "yes", "no", "imported"]
        for fileExtension in ["m4a", "mp3"] {
            let tracks = Bundle.main.urls(forResourcesWithExtension: fileExtension, subdirectory: nil) ?? []
            values.formUnion(tracks.map(\.lastPathComponent))
        }
        return values
    }()

    static func musicIdentifier(_ id: String?) -> String {
        guard let id else { return "none" }
        return id.hasPrefix("local_") ? "imported" : id
    }

    private static func sanitisedText(_ text: String, for key: String) -> String {
        if key == "music", !allowedMusicValues.contains(text) {
            return "imported"
        }
        if text.hasPrefix("user_") || text.hasPrefix("local_") {
            return "imported"
        }
        return String(text.prefix(100))
    }

    static func sanitise(_ parameters: [String: Any]) -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in parameters.prefix(25) {
            let name = String(key.prefix(40))
            if let text = value as? String {
                result[name] = sanitisedText(text, for: name)
            } else if value is NSNumber {
                result[name] = value
            }
            // Do not stringify URLs or arbitrary objects, which may contain personal file paths.
        }
        return result
    }
}
