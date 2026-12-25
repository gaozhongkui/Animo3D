//
//  DanceThumb.swift
//  Animo3D
//
//  Home uses the packaged dancer for each take. Studio replaces that poster with the
//  selected character as its model and dance clip become available.
//

import SwiftUI

struct DanceCardView: View {
    let character: String
    let dance: String
    var style: Int = 0
    /// The studio loops continuously. A visible home cover previews just one cycle.
    var animated: Bool = false
    var featured = false
    var preferPoster = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var image: UIImage?
    @State private var gesture: UIImage?
    @State private var frames: [UIImage] = []
    @State private var onScreen = false
    @State private var previewUnavailable = false

    /// How long one frame of the loop is held. Derived from the renderer's own window so the two
    /// cannot drift: it drew `loopFrames` frames spanning `loopWindow` seconds, and this plays them
    /// back over the same span.
    private static var interval: Double {
        Double(ThumbRenderer.loopWindow) / Double(ThumbRenderer.loopFrames)
    }

    /// Enough of the loop has arrived, and this card is on screen to see it.
    private var loops: Bool { animated && onScreen && frames.count >= 3 }

    var body: some View {
        ZStack {
            if featured {
                CardBackdrop()
            } else {
                LivoTheme.silver
            }

            if let gesture {
                Image(uiImage: gesture)
                    .resizable()
                    .scaledToFit()
            } else if loops {
                TimelineView(.periodic(from: .now, by: Self.interval)) { context in
                    let step = Int(context.date.timeIntervalSinceReferenceDate / Self.interval)
                    // Both the offset and the modulus count the whole loop, not the frames that have
                    // arrived so far. Counting arrivals meant that every time one landed the cadence
                    // was re-dealt underneath the playhead - at three frames the card played 0,1,2,
                    // at four it played a different order from a different phase - so frames the eye
                    // had already seen flashed back. The frames themselves still stream in; a slot
                    // the renderer has not reached yet holds on the newest one instead of jumping.
                    let i = (step + abs(dance.hashValue % ThumbRenderer.loopFrames)) % ThumbRenderer.loopFrames
                    Image(uiImage: frames[min(i, frames.count - 1)]).resizable().scaledToFit()
                }
            } else if let image {
                // Showing static signature frame exclusively when loops is false.
                // This prevents the semi-transparent overlay "ghosting" or "artifacting"
                // between the static and moving layers during animation transitions.
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .transition(.opacity)
            } else if previewUnavailable {
                GeometryReader { geometry in
                    let size = geometry.size
                    Image(systemName: "figure.dance")
                        .font(.system(size: min(size.width, size.height) * 0.40))
                        .foregroundStyle(Color.secondary)
                        .position(x: size.width / 2, y: size.height * 0.4)
                }
                .accessibilityHidden(true)
            } else {
                ProgressView()
                    .tint(Color.secondary)
                    .scaleEffect(1.1)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: image != nil)
        .animation(.none, value: loops) // Disable container interpolation which bleeds transparency.
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .task(id: "\(character)|\(dance)|\(style)|\(animated)|\(reduceMotion)|\(preferPoster)") {
            await loadPreview()
        }
    }

    private func loadPreview() async {
        previewUnavailable = false
        frames = []
        gesture = nil
        let renderer = ThumbRenderer.shared
        let poster = await renderer.danceCover(dance)
        guard !Task.isCancelled else { return }
        image = poster

        let canAnimate = animated && !reduceMotion && DeviceTier.allowsLiveDanceCards
        if preferPoster, poster != nil {
            if featured && canAnimate { await playGesture() }
            return
        }

        // For catalog additions without packaged art, keep the on-device rendering path.
        let rendered = await renderer.danceCard(character: character, dance: dance, style: style)
        guard !Task.isCancelled else { return }
        guard let rendered else {
            previewUnavailable = poster == nil
            return
        }
        image = rendered
        guard canAnimate else { return }
        await loadLoop()
    }

    private func playGesture() async {
        // Skip short scrolls and always start on the first frame, regardless of wall clock time.
        try? await Task.sleep(for: .milliseconds(240))
        for index in 0..<ThumbRenderer.loopFrames {
            guard !Task.isCancelled else { return }
            let frame = await ThumbRenderer.shared.gestureFrame(dance, index: index)
            guard !Task.isCancelled else { return }
            guard let frame else { break }
            gesture = frame
            try? await Task.sleep(for: .seconds(Self.interval))
        }
        if !Task.isCancelled { gesture = nil }
    }

    private func loadLoop() async {
        // Let visible cards queue their static covers before any card queues ten more renders.
        try? await Task.sleep(for: .milliseconds(120))
        var built: [UIImage] = []
        for index in 0..<ThumbRenderer.loopFrames {
            guard !Task.isCancelled else { return }
            let frame = await ThumbRenderer.shared.danceLoopFrame(
                character: character,
                dance: dance,
                style: style,
                index: index
            )
            guard !Task.isCancelled else { return }
            guard let frame else { continue }
            built.append(frame)
            if !featured { frames = built }
        }
        if featured && built.count >= 3 {
            frames = built
            try? await Task.sleep(for: .seconds(Double(ThumbRenderer.loopWindow)))
            if !Task.isCancelled { frames = [] }
        }
    }
}

struct DancePoster: View {
    let id: String
    @State private var image: UIImage?
    @State private var unavailable = false

    init(id: String) {
        self.id = id
        _image = State(initialValue: ThumbRenderer.shared.cachedDanceCover(id))
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else if unavailable {
                Image(systemName: "figure.dance")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            } else {
                Color.clear
            }
        }
        .accessibilityHidden(true)
        .task(id: id) {
            unavailable = false
            let cover = await ThumbRenderer.shared.danceCover(id)
            guard !Task.isCancelled else { return }
            image = cover
            unavailable = cover == nil
        }
    }
}
