import SwiftUI

extension View {
    func musicImportFeedback(message: Binding<String?>) -> some View {
        alert("Could not import music", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { if !$0 { message.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) { message.wrappedValue = nil }
        } message: {
            Text(LocalizedStringKey(message.wrappedValue ?? ""))
        }
    }
}
