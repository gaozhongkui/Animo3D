import Combine
import Foundation

/// Only committed audio files appear in the local library.
@MainActor
final class LocalMusicStore: ObservableObject {
    static let shared = LocalMusicStore()

    @Published private(set) var tracks: [MusicTrack] = []
    @Published private(set) var isImporting = false

    private let directory: URL
    private let fileManager: FileManager

    init(
        directory: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("music", isDirectory: true),
        fileManager: FileManager = .default
    ) {
        self.directory = directory
        self.fileManager = fileManager
        reload()
    }

    func reload() {
        let files = (try? fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        tracks = files
            .filter {
                MusicFileImporter.supportedExtensions.contains($0.pathExtension.lowercased())
                    && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
            }
            .map {
                MusicTrack(
                    id: "local_" + $0.lastPathComponent,
                    name: $0.deletingPathExtension().lastPathComponent,
                    url: $0
                )
            }
            .sorted { $0.name < $1.name }
    }

    @discardableResult
    func importFile(from url: URL) async throws -> MusicTrack {
        try Task.checkCancellation()
        guard !isImporting else { throw MusicImportError.busy }
        isImporting = true
        defer { isImporting = false }

        let importer = MusicFileImporter(directory: directory, fileManager: fileManager)
        let worker = Task.detached(priority: .userInitiated) {
            try importer.importFile(from: url)
        }
        let destination = try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
        // Once committed, refresh even if the view was closed at the same instant.
        reload()
        return MusicTrack(
            id: "local_" + destination.lastPathComponent,
            name: destination.deletingPathExtension().lastPathComponent,
            url: destination
        )
    }

    func delete(_ track: MusicTrack) {
        try? fileManager.removeItem(at: track.url)
        reload()
    }
}
