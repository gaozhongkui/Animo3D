//
//  CharactersView.swift
//  Animo3D
//
//  The "Characters" tab: the main flow's armory.
//  - My characters: the bundled characters that can dance. Tap one to dance with it.
//  - Community: browse Sketchfab / view in AR.
//

import SwiftUI
import UniformTypeIdentifiers

struct CharactersView: View {
    // The segment lives in the router, not in local state, so Home can deep-link straight to
    // Community - see AppRouter.
    @ObservedObject private var router = AppRouter.shared
    @Namespace private var animation

    private var seg: AppRouter.CharactersSegment { router.charactersSegment }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                LivoMark()
                Text("Characters")
                    .font(.title.bold())
                    .tracking(-0.8)
                Spacer()
            }
            .frame(minHeight: 44)
            .padding(.bottom, 12)
            .padding(.horizontal, 18)
            .frame(maxWidth: 720)

            HStack(spacing: 4) {
                pickerItem(title: "My Characters", segment: .mine)
                pickerItem(title: "Community", segment: .community)
            }
            .padding(4)
            .background(.primary.opacity(0.055), in: Capsule())
            .padding(.horizontal, 18)
            .padding(.bottom, 12)
            .frame(maxWidth: 720)

            ZStack {
                if seg == .mine {
                    MyCharactersView()
                } else {
                    DiscoverView()
                }
            }
        }
        .background(LivoTheme.paper.ignoresSafeArea())
        .trackScreen("Characters")
    }

    private func pickerItem(title: LocalizedStringKey, segment: AppRouter.CharactersSegment) -> some View {
        let isOn = seg == segment
        return Button {
            HapticManager.selection()
            withAnimation(.easeInOut(duration: 0.22)) {
                router.charactersSegment = segment
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isOn ? LivoTheme.ink : Color.secondary)
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if isOn {
                        Capsule()
                            .fill(LivoTheme.surface)
                            .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
                            .matchedGeometryEffect(id: "picker", in: animation)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct PickedCharacter: Identifiable { let id: String; let name: String }

/// My characters: the library of characters that can dance. Tap one to enter the dance studio with it.
struct MyCharactersView: View {
    @ObservedObject private var remoteAssets = RemoteAssets.shared
    @ObservedObject private var pro = ProStore.shared
    @State private var picked: PickedCharacter?
    @State private var pendingPick: PickedCharacter?
    @State private var showPaywall = false

    private var contentAccess: ProContentAccess { remoteAssets.proContentAccess }
    @State private var showImporter = false
    @State private var importing = false
    @State private var importError: String?
    @State private var pendingDelete: PickedCharacter?
    private let cols = [GridItem(.adaptive(minimum: 144), spacing: 14)]


    /// Characters the user brought in themselves - the only ones that can be deleted.
    private var isImported: (String) -> Bool {
        let ids = Set(remoteAssets.userCharacters.map(\.id))
        return { ids.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("3D Virtual Dancers")
                        .font(.title3.bold())
                        .foregroundStyle(.primary)
                    Spacer()

                    Button {
                        HapticManager.light()
                        showImporter = true
                    } label: {
                        if importing {
                            ProgressView().frame(width: 32, height: 32)
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(LivoTheme.cobalt, in: Circle())
                                .frame(width: 44, height: 44)
                        }
                    }
                    .disabled(importing)
                    .accessibilityLabel("Import a VRM model")
                }
                .padding(.horizontal, 18)

                LazyVGrid(columns: cols, spacing: 18) {
                    ForEach(remoteAssets.characters) { c in
                        Button {
                            HapticManager.light()
                            if pro.characterLocked(c.id, in: contentAccess) {
                                Track.log(.lockedItemTapped, ["kind": "character", "id": c.id, "source": "library"])
                                pendingPick = PickedCharacter(id: c.id, name: c.name)
                                showPaywall = true
                            } else {
                                picked = PickedCharacter(id: c.id, name: c.name)
                            }
                        } label: {
                            CharacterPortrait(
                                character: c,
                                locked: pro.characterLocked(c.id, in: contentAccess)
                            )
                        }
                        .buttonStyle(CardButtonStyle())
                        .contextMenu {
                            if isImported(c.id) {
                                Button(role: .destructive) {
                                    pendingDelete = PickedCharacter(id: c.id, name: c.name)
                                } label: { Label("Remove", systemImage: "trash") }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
            }
            .padding(.top, 4)
            .padding(.bottom, 30)
            .frame(maxWidth: 720, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // `.data`, not a VRM type: the system has no type registered for the extension, so
        // `UTType(filenameExtension: "vrm")` is nil and there is nothing narrower to ask for. The
        // real check is in the importer, which parses the file before keeping it.
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            guard let url = try? result.get() else { return }
            importing = true
            Task {
                do {
                    try await remoteAssets.importLocalVRM(at: url)
                } catch {
                    importError = error.localizedDescription
                }
                importing = false
            }
        }
        .alert("Could not import", isPresented: Binding(get: { importError != nil },
                                                        set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .alert("Remove this character?", isPresented: Binding(get: { pendingDelete != nil },
                                                             set: { if !$0 { pendingDelete = nil } })) {
            Button("Remove", role: .destructive) {
                if let p = pendingDelete { remoteAssets.deleteUserCharacter(p.id) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("\(pendingDelete?.name ?? "") and its model file will be deleted from this device.")
        }
        .fullScreenCover(isPresented: $showPaywall, onDismiss: {
            guard let request = pendingPick else { return }
            pendingPick = nil
            if !pro.characterLocked(request.id, in: contentAccess) { picked = request }
        }) {
            PaywallView(onClose: { showPaywall = false }, source: "character_library")
        }
        .fullScreenCover(item: $picked) { p in
            NavigationStack {
                DanceStudioView(initialCharacter: p.id)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { picked = nil } label: {
                                Image(systemName: "xmark").font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
            }
        }
    }
}

struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
