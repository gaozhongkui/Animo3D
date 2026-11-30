import AVFoundation
import Darwin
import Foundation

/// Staging and the destination share a volume, so rename can replace a file atomically.
nonisolated struct MusicFileImporter: @unchecked Sendable {
    typealias Commit = @Sendable (URL, URL) throws -> Void

    static let supportedExtensions: Set<String> = ["m4a", "mp3", "wav", "aac"]

    let directory: URL
    // Immutable operation dependencies; no FileManager delegate or configuration is mutated.
    private let fileManager: FileManager
    private let commit: Commit

    init(
        directory: URL,
        fileManager: FileManager = .default,
        commit: @escaping Commit = { try Self.commitFile($0, $1) }
    ) {
        self.directory = directory
        self.fileManager = fileManager
        self.commit = commit
    }

    func importFile(from source: URL) throws -> URL {
        try Task.checkCancellation()
        guard source.isFileURL,
              Self.supportedExtensions.contains(source.pathExtension.lowercased()) else {
            throw MusicImportError.unsupportedFormat
        }

        let access = source.startAccessingSecurityScopedResource()
        defer {
            if access { source.stopAccessingSecurityScopedResource() }
        }

        let staging = directory.appendingPathComponent(".import-\(UUID().uuidString)", isDirectory: true)
        let temporary = staging.appendingPathComponent(source.lastPathComponent)
        let destination = directory.appendingPathComponent(source.lastPathComponent)
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

        try copyCoordinatedFile(from: source, to: temporary)
        try Task.checkCancellation()
        try validateAudio(at: temporary)
        try Task.checkCancellation()
        // Never remove the previous file first. A failed rename leaves it in place.
        try commit(temporary, destination)
        return destination
    }

    private func copyCoordinatedFile(from source: URL, to destination: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var copyError: Error?
        coordinator.coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { readable in
            do {
                try fileManager.copyItem(at: readable, to: destination)
            } catch {
                copyError = error
            }
        }
        if let coordinationError { throw coordinationError }
        if let copyError { throw copyError }
    }

    private func validateAudio(at url: URL) throws {
        do {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true else {
                throw MusicImportError.invalidAudio
            }
            let file = try AVAudioFile(forReading: url)
            guard file.length > 0,
                  file.processingFormat.sampleRate.isFinite,
                  file.processingFormat.sampleRate > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024) else {
                throw MusicImportError.invalidAudio
            }
            try file.read(into: buffer, frameCount: 1024)
            guard buffer.frameLength > 0 else { throw MusicImportError.invalidAudio }
        } catch {
            throw MusicImportError.invalidAudio
        }
    }

    static func commitFile(_ source: URL, _ destination: URL) throws {
        let result = source.withUnsafeFileSystemRepresentation { sourcePath in
            destination.withUnsafeFileSystemRepresentation { destinationPath in
                guard let sourcePath, let destinationPath else {
                    errno = EINVAL
                    return Int32(-1)
                }
                return Darwin.rename(sourcePath, destinationPath)
            }
        }
        if result != 0 {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
    }
}

nonisolated enum MusicImportError: Error {
    case unsupportedFormat
    case invalidAudio
    case busy

    static func message(for error: Error) -> String {
        var failure = error as NSError
        // File provider errors can wrap the underlying disk or permission failure.
        for _ in 0..<8 {
            if (failure.domain == NSCocoaErrorDomain && failure.code == CocoaError.fileWriteOutOfSpace.rawValue)
                || (failure.domain == NSPOSIXErrorDomain && failure.code == Int(ENOSPC)) {
                return "There is not enough free space to import this music. Your existing music is unchanged. Free up storage and try again."
            }
            guard let underlying = failure.userInfo[NSUnderlyingErrorKey] as? NSError else { break }
            failure = underlying
        }
        switch error as? MusicImportError {
        case .unsupportedFormat:
            return "Choose an MP3, M4A, WAV, or AAC audio file. Your existing music is unchanged."
        case .invalidAudio:
            return "This file doesn't contain readable audio. Your existing music is unchanged. Choose another file."
        case .busy:
            return "Please wait for the current music import to finish."
        default:
            return "The music couldn't be imported. Your existing music is unchanged. Check file access and available storage, then try again."
        }
    }
}
