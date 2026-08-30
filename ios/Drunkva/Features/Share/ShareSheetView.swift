import PhotosUI
import SwiftUI

/// Preview the story card, pick which photo backs it, then send it to Instagram.
@MainActor
struct ShareSheetView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var session: DrinkSession

    @State private var selected: SessionPhoto?
    @State private var backdrop: PlatformImage?
    @State private var face: PlatformImage?
    @State private var status: String?
    @State private var working = false

    private var card: ShareCardView {
        ShareCardView(session: session, photo: backdrop, athletePhoto: face)
    }

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.3, speed: 0.6)

            ScrollView {
                VStack(spacing: 18) {
                    Capsule().fill(Ink.hairline).frame(width: 40, height: 4)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)

                    NeonTitle(text: "SHARE IT", size: 28)

                    // The card is laid out at 360x640; show it a touch smaller.
                    card
                        .scaleEffect(0.78, anchor: .center)
                        .frame(width: 360 * 0.78, height: 640 * 0.78)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Ink.coolGlass, lineWidth: 1)
                        )
                        .shadow(color: Ink.violet.opacity(0.45), radius: 26)

                    backdropPicker

                    VStack(spacing: 10) {
                        #if os(iOS)
                        NeonButton(title: "Share to Instagram", systemImage: "camera.fill") {
                            hand(to: ShareService.shareToInstagram)
                        }
                        GhostButton(title: "Other apps", systemImage: "square.and.arrow.up", tint: Ink.cyan) {
                            hand(to: ShareService.shareSheet)
                        }
                        #else
                        NeonButton(title: "Save the card", systemImage: "square.and.arrow.down") {
                            hand(to: ShareService.save)
                        }
                        Text("Instagram Stories only accepts a hand-off from the iOS app.")
                            .font(.body(11))
                            .foregroundStyle(Ink.ghost)
                            .multilineTextAlignment(.center)
                        #endif

                        if let status {
                            Text(status)
                                .font(.body(12))
                                .foregroundStyle(Ink.acid)
                                .multilineTextAlignment(.center)
                        }
                    }

                    GhostButton(title: "Close", systemImage: nil) { dismiss() }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, 18)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .task { await loadImages() }
    }

    private var backdropPicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Backdrop", subtitle: "a photo from the night, or the house gradient")

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    Button {
                        selected = nil
                        backdrop = nil
                        Haptics.tap()
                    } label: {
                        ZStack {
                            StaticAurora()
                            if selected == nil {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(Ink.acid)
                            }
                        }
                        .frame(width: 54, height: 86)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(selected == nil ? Ink.acid : Ink.hairline, lineWidth: 1.5)
                        )
                    }
                    .buttonStyle(.plain)

                    ForEach(session.photos) { photo in
                        Button {
                            selected = photo
                            Haptics.tap()
                            Task { backdrop = await load(photo.url) }
                        } label: {
                            RemoteImage(url: store.mediaURL(photo.url))
                                .frame(width: 54, height: 86)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(
                                            selected?.id == photo.id ? Ink.acid : Ink.hairline,
                                            lineWidth: 1.5
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)

            if session.photos.isEmpty {
                Text("No photos on this session yet. Add one from the session screen.")
                    .font(.body(11))
                    .foregroundStyle(Ink.ghost)
            }
        }
        .glassCard(padding: 16)
    }

    private func loadImages() async {
        face = await load(session.user.photoUrl)
        if let first = session.photos.first {
            selected = first
            backdrop = await load(first.url)
        }
    }

    private func load(_ path: String?) async -> PlatformImage? {
        guard let url = store.mediaURL(path) else { return nil }
        return await loadImage(for: url)
    }

    /// Render once, then hand the bytes to whichever destination was tapped.
    private func hand(to destination: (Data) -> ShareResult) {
        guard !working else { return }
        working = true
        defer { working = false }

        guard let png = ShareService.render(card) else {
            status = "Could not render the card."
            return
        }
        switch destination(png) {
        case .openedInstagram:
            status = "Handed to Instagram."
            Haptics.success()
        case .sharedElsewhere:
            status = nil
        case let .saved(url):
            status = "Saved to \(url.lastPathComponent)"
            Haptics.success()
        case let .failed(message):
            status = message
            Haptics.warning()
        }
    }
}

/// Wraps PhotosPicker so callers just get JPEG bytes back.
@MainActor
struct PhotoPickButton<Label: View>: View {
    var onPicked: (Data) async -> Void
    @ViewBuilder var label: () -> Label

    @State private var item: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $item, matching: .images, photoLibrary: .shared()) {
            label()
        }
        .buttonStyle(.plain)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                // The backend re-encodes anyway, so whatever the library hands over is fine.
                if let data = try? await picked.loadTransferable(type: Data.self) {
                    await onPicked(data)
                }
                item = nil
            }
        }
    }
}
