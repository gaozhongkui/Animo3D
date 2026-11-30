import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import XCTest

@MainActor
final class MusicImportTests: XCTestCase {
    private var root: URL!
    private var library: URL { root.appendingPathComponent("music", isDirectory: true) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private func audio(_ name: String = "beat.wav", amplitude: Float = 0.1) throws -> URL {
        let source = root.appendingPathComponent(name)
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_410))
        buffer.frameLength = buffer.frameCapacity
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        for index in 0..<Int(buffer.frameLength) {
            samples[index] = amplitude * sin(Float(index) * 0.1)
        }
        let file = try AVAudioFile(forWriting: source, settings: format.settings)
        try file.write(from: buffer)
        return source
    }

    private func installOriginal() async throws -> (store: LocalMusicStore, file: URL, bytes: Data) {
        let source = try audio()
        let store = LocalMusicStore(directory: library)
        let track = try await store.importFile(from: source)
        return (store, track.url, try Data(contentsOf: track.url))
    }

    private func assertNoStagingFiles(file: StaticString = #filePath, line: UInt = #line) throws {
        let entries = try FileManager.default.contentsOfDirectory(at: library, includingPropertiesForKeys: nil)
        XCTAssertFalse(entries.contains { $0.lastPathComponent.hasPrefix(".import-") }, file: file, line: line)
    }

    func testImportAddsReadableAudioToLibrary() async throws {
        let source = try audio()
        let store = LocalMusicStore(directory: library)
        let track = try await store.importFile(from: source)
        XCTAssertEqual(store.tracks, [track])
        XCTAssertEqual(track.name, "beat")
        XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: track.url))
        XCTAssertGreaterThan(try AVAudioFile(forReading: track.url).length, 0)
        XCTAssertFalse(store.isImporting)
        try assertNoStagingFiles()
    }

    func testSuccessfulReplacementKeepsIdentityAndSource() async throws {
        let original = try await installOriginal()
        let source = try audio(amplitude: 0.8)
        let expected = try Data(contentsOf: source)
        XCTAssertNotEqual(original.bytes, expected)
        let track = try await original.store.importFile(from: source)
        XCTAssertEqual(track.url, original.file)
        XCTAssertEqual(original.store.tracks.count, 1)
        XCTAssertEqual(original.store.tracks.first?.id, track.id)
        XCTAssertEqual(try Data(contentsOf: original.file), expected)
        XCTAssertEqual(try Data(contentsOf: source), expected)
        try assertNoStagingFiles()
    }

    func testCompressedM4AAudioCanBeImportedAndPreparedForPlayback() async throws {
        let fixture = try XCTUnwrap(Bundle.main.url(forResource: "music_sample_beat", withExtension: "m4a"))
        let source = root.appendingPathComponent("beat.m4a")
        try FileManager.default.copyItem(at: fixture, to: source)
        let store = LocalMusicStore(directory: library)
        let track = try await store.importFile(from: source)
        let player = try AVAudioPlayer(contentsOf: track.url)
        XCTAssertTrue(player.prepareToPlay())
        XCTAssertGreaterThan(player.duration, 0)
        XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: track.url))
        try assertNoStagingFiles()
    }

    func testUnicodeFilenameAndUppercaseExtensionArePreserved() async throws {
        let source = try audio("节拍 🎵.WAV")
        let store = LocalMusicStore(directory: library)
        let track = try await store.importFile(from: source)
        XCTAssertEqual(track.url.lastPathComponent, source.lastPathComponent)
        XCTAssertEqual(store.tracks, [track])
        XCTAssertEqual(try Data(contentsOf: source), try Data(contentsOf: track.url))
        try assertNoStagingFiles()
    }

    func testMissingSourcePreservesExistingAudio() async throws {
        let original = try await installOriginal()
        try FileManager.default.removeItem(at: root.appendingPathComponent("beat.wav"))
        do {
            _ = try await original.store.importFile(from: root.appendingPathComponent("beat.wav"))
            XCTFail("Missing source should fail")
        } catch {}
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        XCTAssertEqual(original.store.tracks.count, 1)
        XCTAssertFalse(original.store.isImporting)
        try assertNoStagingFiles()
    }

    func testInvalidReplacementPreservesExistingAudio() async throws {
        let original = try await installOriginal()
        let source = root.appendingPathComponent("beat.wav")
        try Data("invalid audio".utf8).write(to: source)
        do {
            _ = try await original.store.importFile(from: source)
            XCTFail("Invalid audio should fail")
        } catch {
            XCTAssertEqual(error as? MusicImportError, .invalidAudio)
        }
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        XCTAssertEqual(original.store.tracks.count, 1)
        try assertNoStagingFiles()
    }

    func testInvalidNewAudioIsNotAdded() async throws {
        let source = root.appendingPathComponent("invalid.wav")
        try Data().write(to: source)
        let store = LocalMusicStore(directory: library)
        do {
            _ = try await store.importFile(from: source)
            XCTFail("Empty audio should fail")
        } catch {
            XCTAssertEqual(error as? MusicImportError, .invalidAudio)
        }
        XCTAssertTrue(store.tracks.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.appendingPathComponent("invalid.wav").path))
        try assertNoStagingFiles()
    }

    func testUnsupportedFormatDoesNotReplaceExistingFile() async throws {
        let original = try await installOriginal()
        let source = root.appendingPathComponent("beat.txt")
        try Data("text".utf8).write(to: source)
        do {
            _ = try await original.store.importFile(from: source)
            XCTFail("Unsupported formats should be explained")
        } catch {
            XCTAssertEqual(error as? MusicImportError, .unsupportedFormat)
        }
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        try assertNoStagingFiles()
    }

    func testPartialCopyFailureCleansStagingAndAllowsRetry() async throws {
        let original = try await installOriginal()
        let source = try audio(amplitude: 0.7)
        let manager = MusicCopyFileManager { _ in throw CocoaError(.fileWriteOutOfSpace) }
        let failingStore = LocalMusicStore(directory: library, fileManager: manager)
        do {
            _ = try await failingStore.importFile(from: source)
            XCTFail("Copy should fail")
        } catch {
            XCTAssertTrue(MusicImportError.message(for: error).contains("not enough free space"))
        }
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        XCTAssertEqual(failingStore.tracks.count, 1)
        XCTAssertFalse(failingStore.isImporting)
        try assertNoStagingFiles()

        _ = try await original.store.importFile(from: source)
        XCTAssertEqual(try Data(contentsOf: original.file), try Data(contentsOf: source))
        try assertNoStagingFiles()
    }

    func testCommitFailurePreservesExistingAudio() async throws {
        let original = try await installOriginal()
        let source = try audio(amplitude: 0.5)
        let importer = MusicFileImporter(directory: library, commit: { _, _ in
            throw CocoaError(.fileWriteNoPermission)
        })
        do {
            _ = try await Task.detached { try importer.importFile(from: source) }.value
            XCTFail("Commit should fail")
        } catch {}
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        try assertNoStagingFiles()
    }

    func testNativeRenameFailureDoesNotRemoveDestination() async throws {
        let original = try await installOriginal()
        let missing = root.appendingPathComponent("missing.wav")
        XCTAssertThrowsError(try MusicFileImporter.commitFile(missing, original.file))
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
    }

    func testReimportingLibraryFileDoesNotDeleteIt() async throws {
        let original = try await installOriginal()
        _ = try await original.store.importFile(from: original.file)
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        XCTAssertEqual(original.store.tracks.count, 1)
        try assertNoStagingFiles()
    }

    func testCopyRunsInBackgroundAndCancellationPreventsReplacement() async throws {
        let original = try await installOriginal()
        let source = try audio(amplitude: 0.5)
        let started = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        let manager = MusicCopyFileManager { _ in
            started.signal()
            _ = release.wait(timeout: .now() + 5)
        }
        let store = LocalMusicStore(directory: library, fileManager: manager)
        let task = Task { try await store.importFile(from: source) }
        defer { release.signal() }
        var didStart = false
        for _ in 0..<200 {
            if started.wait(timeout: .now()) == .success {
                didStart = true
                break
            }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(didStart)
        XCTAssertTrue(store.isImporting)
        XCTAssertFalse(manager.copiedOnMainThread)
        do {
            _ = try await store.importFile(from: source)
            XCTFail("Concurrent import should be rejected")
        } catch {
            XCTAssertEqual(error as? MusicImportError, .busy)
        }
        task.cancel()
        release.signal()
        do {
            _ = try await task.value
            XCTFail("Cancelled import should not commit")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertFalse(store.isImporting)
        XCTAssertEqual(try Data(contentsOf: original.file), original.bytes)
        try assertNoStagingFiles()
    }

    func testReloadIgnoresStagingFilesAndDirectories() async throws {
        let original = try await installOriginal()
        let staging = library.appendingPathComponent(".import-stale")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: original.file, to: staging.appendingPathComponent("partial.wav"))
        try FileManager.default.createDirectory(
            at: library.appendingPathComponent("folder.wav"),
            withIntermediateDirectories: true
        )
        original.store.reload()
        XCTAssertEqual(original.store.tracks.count, 1)
        XCTAssertEqual(original.store.tracks.first?.url, original.file)
    }

    func testNestedStorageFailureHasActionableMessage() {
        let error = NSError(domain: "FileProvider", code: 1, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        ])
        XCTAssertTrue(MusicImportError.message(for: error).contains("Free up storage"))
        XCTAssertTrue(MusicImportError.message(for: CocoaError(.fileReadNoPermission)).contains("Check file access"))
    }

    func testAudioPickerCancellationDoesNotImportAFile() {
        var pickedURL: URL?
        var cancelled = false
        let coordinator = AudioDoc.Coord(
            onPick: { pickedURL = $0 },
            onCancel: { cancelled = true }
        )
        coordinator.documentPickerWasCancelled(UIDocumentPickerViewController(forOpeningContentTypes: [.audio]))
        XCTAssertTrue(cancelled)
        XCTAssertNil(pickedURL)
    }

    func testErrorMessagesExistInEverySupportedLanguage() throws {
        let keys = ["Could not import music"] + [
            MusicImportError.message(for: MusicImportError.invalidAudio),
            MusicImportError.message(for: MusicImportError.unsupportedFormat),
            MusicImportError.message(for: MusicImportError.busy),
            MusicImportError.message(for: CocoaError(.fileWriteOutOfSpace)),
            MusicImportError.message(for: CocoaError(.fileReadNoPermission))
        ]
        for language in ["en", "de", "es", "fr", "ja", "ko", "pt"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            for key in keys {
                XCTAssertNotEqual(bundle.localizedString(forKey: key, value: "MISSING", table: nil), "MISSING")
            }
        }
    }

    func testNativeFailureAlertsInEnglishAndGerman() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for language in ["en", "de"] {
            let state = MusicImportAlertState()
            let window = UIWindow(windowScene: scene)
            let controller = UIHostingController(rootView: MusicImportAlertPreview(state: state)
                .environment(\.locale, Locale(identifier: language)))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            state.message = MusicImportError.message(for: CocoaError(.fileWriteOutOfSpace))
            for _ in 0..<100 {
                if controller.presentedViewController != nil { break }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            XCTAssertNotNil(controller.presentedViewController)
            try await Task.sleep(nanoseconds: 300_000_000)
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            let attachment = XCTAttachment(image: image)
            attachment.name = "Music-import-failure-\(language)"
            attachment.lifetime = .keepAlways
            add(attachment)
            controller.dismiss(animated: false)
            window.isHidden = true
            window.rootViewController = nil
        }
    }
}

nonisolated private final class MusicCopyFileManager: FileManager, @unchecked Sendable {
    private let afterCopy: @Sendable (URL) throws -> Void
    private let lock = NSLock()
    private var copiedOnMain = false

    var copiedOnMainThread: Bool { lock.withLock { copiedOnMain } }

    init(afterCopy: @escaping @Sendable (URL) throws -> Void) {
        self.afterCopy = afterCopy
        super.init()
    }

    override func copyItem(at source: URL, to destination: URL) throws {
        lock.withLock { copiedOnMain = Thread.isMainThread }
        try super.copyItem(at: source, to: destination)
        try afterCopy(destination)
    }
}

@MainActor
private final class MusicImportAlertState: ObservableObject {
    @Published var message: String?
}

private struct MusicImportAlertPreview: View {
    @ObservedObject var state: MusicImportAlertState

    var body: some View {
        Text("Local Music")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .musicImportFeedback(message: $state.message)
    }
}
