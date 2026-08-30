import SwiftUI

#if canImport(UIKit)
import UIKit
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformImage = NSImage
#endif

/// A tiny in-memory cache of downloaded image *bytes*.
///
/// `AsyncImage` would do most of this, but the share card needs the pixels on hand
/// before it renders, so loads go through here and get kept.
///
/// Deliberately stores `Data` rather than decoded images: `NSImage` is not Sendable,
/// so holding one inside an actor cannot be handed back across the boundary. Bytes
/// are Sendable, and decoding happens on the main actor in `loadImage(for:)`.
actor PhotoCache {
    static let shared = PhotoCache()

    private var bytes: [URL: Data] = [:]
    private var inFlight: [URL: Task<Data?, Never>] = [:]

    func data(for url: URL) async -> Data? {
        if let hit = bytes[url] { return hit }
        if let running = inFlight[url] { return await running.value }

        let task = Task<Data?, Never> {
            guard let (data, response) = try? await URLSession.shared.data(from: url) else {
                return nil
            }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                return nil
            }
            return data
        }
        inFlight[url] = task
        let loaded = await task.value
        inFlight[url] = nil
        if let loaded { bytes[url] = loaded }
        return loaded
    }
}

/// Fetch and decode. Decoding on the main actor is fine here - nothing the backend
/// serves is bigger than 1600px on its long edge.
@MainActor
func loadImage(for url: URL) async -> PlatformImage? {
    guard let data = await PhotoCache.shared.data(for: url) else { return nil }
    return PlatformImage(data: data)
}

extension Image {
    init(platform: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platform)
        #else
        self.init(nsImage: platform)
        #endif
    }
}

/// Loads an image from the backend, with a neon shimmer while it arrives.
struct RemoteImage<Placeholder: View>: View {
    var url: URL?
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: () -> Placeholder

    @State private var loaded: PlatformImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let loaded {
                Image(platform: loaded)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else if failed || url == nil {
                placeholder()
            } else {
                ShimmerBlock()
            }
        }
        .task(id: url) {
            guard let url else { return }
            loaded = await loadImage(for: url)
            failed = loaded == nil
        }
    }
}

extension RemoteImage where Placeholder == AnyView {
    init(url: URL?, contentMode: ContentMode = .fill) {
        self.init(url: url, contentMode: contentMode) {
            AnyView(
                ZStack {
                    Ink.voidLift
                    Image(systemName: "photo")
                        .font(.system(size: 18))
                        .foregroundStyle(Ink.ghost)
                }
            )
        }
    }
}

struct ShimmerBlock: View {
    @State private var shift: CGFloat = -1

    var body: some View {
        Ink.voidLift
            .overlay(
                LinearGradient(
                    colors: [.clear, Color.white.opacity(0.10), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: shift * 240)
                .blendMode(.plusLighter)
            )
            .onAppear {
                withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) {
                    shift = 1.4
                }
            }
    }
}

/// The photo strip on a session: a swipeable row of the night's pictures.
struct PhotoStrip: View {
    @Environment(Store.self) private var store

    var photos: [SessionPhoto]
    var height: CGFloat = 190
    var onDelete: ((SessionPhoto) -> Void)?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 9) {
                ForEach(photos) { photo in
                    RemoteImage(url: store.mediaURL(photo.url))
                        .frame(width: height * CGFloat(min(max(photo.aspectRatio, 0.6), 1.6)), height: height)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Ink.hairline, lineWidth: 1)
                        )
                        .overlay(alignment: .bottomLeading) {
                            if !photo.caption.isEmpty {
                                Text(photo.caption)
                                    .font(.body(11))
                                    .foregroundStyle(Ink.chalk)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(Ink.void.opacity(0.6)))
                                    .padding(8)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if let onDelete {
                                Button { onDelete(photo) } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 17))
                                        .foregroundStyle(Ink.chalk, Ink.void.opacity(0.6))
                                }
                                .buttonStyle(.plain)
                                .padding(7)
                            }
                        }
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: height)
    }
}
