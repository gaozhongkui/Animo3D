import SwiftUI

struct DanceMovieFormatMenu: View {
    @Binding var selection: DanceMovieFormat

    var body: some View {
        Menu {
            Picker("Aspect Ratio", selection: $selection) {
                ForEach(DanceMovieFormat.allCases, id: \.self) { format in
                    Text(LocalizedStringKey(format.rawValue)).tag(format)
                }
            }
        } label: {
            Label(LocalizedStringKey(selection.rawValue), systemImage: "aspectratio")
                .font(.subheadline.weight(.semibold))
                .frame(minHeight: 44)
        }
        .accessibilityLabel(Text("Aspect Ratio"))
        .accessibilityValue(Text(LocalizedStringKey(selection.rawValue)))
        .accessibilityIdentifier("movie.format")
    }
}

struct DanceMovieView: View {
    let request: DanceMovieRequest
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var pro = ProStore.shared
    @StateObject private var output = RecordingOutput()
    @State private var format: DanceMovieFormat
    @State private var task: Task<Void, Never>?
    @State private var progress: Float = 0
    @State private var failure: AssetLoadingFailure?
    @State private var started = false

    init(request: DanceMovieRequest) {
        self.request = request
        _format = State(initialValue: request.format)
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let viewport = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom
            )
            ZStack {
                LivoTheme.paper.ignoresSafeArea()
                if let work = output.finished {
                    WorkDetailView(url: work.url, justSaved: true) { dismiss() }
                        .id(work.id)
                        .overlay(alignment: .topTrailing) {
                            regenerateControls(viewport: viewport)
                        }
                } else if let failure {
                    AssetLoadingFailureView(
                        failure: failure,
                        onRetry: { generate(viewport: viewport) },
                        onClose: { dismiss() }
                    )
                } else {
                    progressPanel(viewport: viewport)
                }
            }
            .onAppear {
                guard !started else { return }
                started = true
                generate(viewport: viewport)
            }
        }
        .recordingIssues(output: output)
        .interactiveDismissDisabled()
        .onChange(of: scenePhase) { phase in
            if phase != .active { cancelRender() }
        }
        .onChange(of: pro.isPro) { unlocked in
            if !unlocked { cancelRender() }
        }
        .onDisappear { cancelRender() }
    }

    private func regenerateControls(viewport: CGSize) -> some View {
        HStack(spacing: 12) {
            DanceMovieFormatMenu(selection: $format)
            Button {
                generate(viewport: viewport)
            } label: {
                Label("Generate Again", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .accessibilityIdentifier("movie.regenerate")
        }
        .padding(.horizontal, 14)
        .foregroundStyle(Color.white)
        .background(LivoTheme.charcoal.opacity(0.9), in: Capsule())
        .padding(.leading, 70)
        .padding(.trailing, 16)
        .padding(.top, 8)
    }

    private func progressPanel(viewport: CGSize) -> some View {
        VStack(spacing: 20) {
            Image("ProDanceFreestyle")
                .resizable()
                .scaledToFit()
                .frame(height: min(170, viewport.height * 0.24))
                .accessibilityHidden(true)
            if output.isProcessing {
                Text("Mixing music & exporting…")
                ProgressView(value: output.progress)
            } else if task != nil {
                if progress > 0 {
                    Text(verbatim: String(format: L("Generating... %d%%"), Int(progress * 100)))
                        .monospacedDigit()
                    ProgressView(value: progress)
                } else {
                    Text("Preparing assets…")
                    ProgressView()
                }
            } else {
                Button("Try Again") { generate(viewport: viewport) }
                    .buttonStyle(.bordered)
            }
            if !output.isProcessing {
                Button("Cancel") {
                    cancelRender()
                    dismiss()
                }
                .buttonStyle(.bordered)
            }
        }
        .font(.headline)
        .foregroundStyle(LivoTheme.ink)
        .tint(LivoTheme.accent)
        .multilineTextAlignment(.center)
        .frame(maxWidth: 288)
        .padding(24)
        .background(LivoTheme.surface, in: RoundedRectangle(cornerRadius: 26))
        .padding(.horizontal, 18)
    }

    private func cancelRender() {
        guard !output.isProcessing else { return }
        task?.cancel()
    }

    private func generate(viewport: CGSize) {
        guard task == nil, !output.isProcessing, scenePhase == .active else { return }
        output.finished = nil
        failure = nil
        progress = 0
        let size = format.size(viewport: viewport, longSide: Int(DeviceTier.captureLongSide))
        task = Task { @MainActor in
            defer { task = nil }
            do {
                let movie = try await DanceMovieRenderer.render(request: request, size: size) { value in
                    progress = value
                }
                await output.process(.success(movie), audio: request.music?.url)
            } catch is CancellationError {
                return
            } catch let error as AssetLoadingFailure {
                failure = error
            } catch {
                output.reportRecordingError(error)
            }
        }
    }
}
