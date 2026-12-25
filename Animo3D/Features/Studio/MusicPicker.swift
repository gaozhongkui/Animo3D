//
//  MusicPicker.swift
//  Animo3D
//
//  Dance background music: bundled tracks (Res/music) + local imports (persisted).
//  Data + player + local library + file picker. The UI (the selection step) lives in DanceStudioView.
//

import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import Combine

struct MusicTrack: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL

    static let performancePreset: MusicTrack? = {
        let bundledTracks = presets
        return bundledTracks.first { $0.id == "music_sample_beat.m4a" } ?? bundledTracks.first
    }()

    static func soundtrack(for categories: [String]) -> MusicTrack? {
        let file: String
        switch categories.first {
        case "latin", "party": file = "music_anime_dance.m4a"
        case "capoeira": file = "music_delta_works.m4a"
        case "moves": file = "music_sample_chill.m4a"
        default: return performancePreset
        }
        return presets.first { $0.id == file } ?? performancePreset
    }

    /// The bundled tracks. Music is not in the index and never downloads: four fixed files, and the
    /// bundled copy won the catalog lookup anyway - listing them remotely only added upload nobody
    /// would ever pull.
    ///
    /// All four are short AAC loops (`numberOfLoops = -1`). Two of them used to be full 3m40s
    /// 256kbps MP3s - 14MB of the app for backing tracks under dances that run 5 to 22 seconds.
    static var presets: [MusicTrack] {
        var out: [MusicTrack] = []
        for ext in ["m4a", "mp3"] {
            for url in Bundle.main.urls(forResourcesWithExtension: ext, subdirectory: nil) ?? [] {
                let base = url.deletingPathExtension().lastPathComponent
                out.append(MusicTrack(id: url.lastPathComponent, name: friendly(base), url: url))
            }
        }
        return out.sorted { $0.name < $1.name }
    }

    private static func friendly(_ key: String) -> String {
        // The `music_` prefix has to come off first. Every bundled file is named `music_<key>`,
        // so the switch below never matched and all four presets fell through to the title-cased
        // fallback - the intended names were in the code but never on screen.
        var lookup = key.lowercased()
        if lookup.hasPrefix("music_") { lookup.removeFirst("music_".count) }
        switch lookup {
        case "sample_beat", "samplebeat":    return "Midnight Pulse"
        case "sample_chill", "samplechill":  return "Azure Horizon"
        case "anime_dance", "animedance":    return "Neon Sakura"
        case "delta_works", "deltaworks":    return "Digital Odyssey"
        default:
            // Fallback: title-case the key.
            return key.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

/// Background music player (looping).
final class MusicController: ObservableObject {
    @Published private(set) var current: MusicTrack?
    private var player: AVAudioPlayer?

    var playbackTime: TimeInterval { player?.currentTime ?? 0 }

    func play(_ track: MusicTrack) {
        stop()
        startPlayback(at: track.url, track: track)
    }

    private func startPlayback(at url: URL, track: MusicTrack) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1
            p.isMeteringEnabled = true   // Lets the VFX read the live energy (beat drive)
            p.play()
            player = p
            current = track
        } catch {
            print("[Music] playback failed: \(error.localizedDescription)")
        }
    }

    /// Current instantaneous volume energy (0...1), so the stage VFX can pulse with the beat. Returns 0 when there is no music.
    func currentLevel() -> Float {
        guard let p = player, p.isPlaying else { return 0 }
        p.updateMeters()
        let db = p.averagePower(forChannel: 0)          // Roughly -160...0 dB
        return max(0, min(1, (db + 45) / 45))            // -45dB…0 → 0…1
    }

    func stop() {
        player?.stop()
        player = nil
        current = nil
    }
}

/// Local audio file selection (the Files app, which sidesteps Apple Music DRM).
struct AudioDoc: UIViewControllerRepresentable {
    var onPick: (URL) -> Void
    var onCancel: () -> Void = {}

    func makeCoordinator() -> Coord {
        Coord(onPick: onPick, onCancel: onCancel)
    }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: [.audio])
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    final class Coord: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping (URL) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let u = urls.first { onPick(u) }
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
