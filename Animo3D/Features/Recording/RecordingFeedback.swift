import SwiftUI

/// All recording entry points share the same recovery actions and saved-video presentation.
private struct RecordingIssues: ViewModifier {
    @ObservedObject var output: RecordingOutput

    func body(content: Content) -> some View {
        content
            .alert(
                LocalizedStringKey(output.issue?.title ?? "Recording failed"),
                isPresented: Binding(
                    get: { output.issue != nil },
                    set: { if !$0 { output.issue = nil } }
                ),
                presenting: output.issue
            ) { _ in
                if output.canRetry {
                    Button("Retry") {
                        Task { await output.retry() }
                    }
                }
                if output.canKeepOriginal {
                    Button("Keep Original Video") { output.keepOriginal() }
                } else {
                    Button("OK", role: .cancel) {}
                }
            } message: { issue in
                Text(verbatim: issue.message)
            }
            .onChange(of: output.finished?.id) { id in
                if id != nil { HapticManager.success() }
            }
    }
}

private struct RecordingPreview: ViewModifier {
    @ObservedObject var output: RecordingOutput

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $output.finished) { work in
            WorkDetailView(url: work.url, justSaved: true) { output.finished = nil }
        }
    }
}

extension View {
    func recordingIssues(output: RecordingOutput) -> some View {
        modifier(RecordingIssues(output: output))
    }

    func recordingFeedback(output: RecordingOutput) -> some View {
        recordingIssues(output: output)
            .modifier(RecordingPreview(output: output))
    }
}
