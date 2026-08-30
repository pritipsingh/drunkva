import SwiftUI

@MainActor
struct FeedView: View {
    @Environment(Store.self) private var store
    @Binding var showSettings: Bool

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    header

                    NeonPicker(
                        options: FeedScope.allCases.map { ($0, $0.label) },
                        selection: $store.feedScope
                    )
                    .padding(.horizontal, 16)

                    if store.loadingFeed && store.feed.isEmpty {
                        ForEach(0..<3, id: \.self) { _ in SkeletonCard() }
                    } else if store.feed.isEmpty {
                        EmptyState(
                            emoji: "\u{1F573}",
                            title: "Nothing logged yet",
                            message: store.connected
                                ? "Hit the plus and start a session. Or follow someone with a worse routine than yours."
                                : "Cannot reach the server. Check the address in settings."
                        )
                    } else {
                        ForEach(store.feed) { session in
                            NavigationLink(value: session) {
                                SessionCard(session: session)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Color.clear.frame(height: 120)
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            .background(Color.clear)
            .refreshable { await store.loadFeed() }
            .navigationDestination(for: DrinkSession.self) { session in
                SessionDetailView(sessionId: session.id, preloaded: session)
            }
            .navigationDestination(for: String.self) { handle in
                ProfileView(handle: handle, showSettings: $showSettings)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: -2) {
                NeonTitle(text: "DRUNKVA", size: 32)
                Text("the only sport you already train for")
                    .font(.body(11))
                    .foregroundStyle(Ink.ghost)
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Ink.mist)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.white.opacity(0.06)))
                    .overlay(Circle().strokeBorder(Ink.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }
}

/// Loading placeholder with a moving sheen.
@MainActor
struct SkeletonCard: View {
    @State private var shift: CGFloat = -1

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Circle().fill(Color.white.opacity(0.07)).frame(width: 42, height: 42)
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(Color.white.opacity(0.07)).frame(width: 120, height: 11)
                    Capsule().fill(Color.white.opacity(0.05)).frame(width: 78, height: 9)
                }
                Spacer()
            }
            Capsule().fill(Color.white.opacity(0.07)).frame(height: 14)
            RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)).frame(height: 76)
        }
        .glassCard()
        .overlay(
            LinearGradient(
                colors: [.clear, Color.white.opacity(0.08), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .offset(x: shift * 260)
            .blendMode(.plusLighter)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 16)
        .onAppear {
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { shift = 1.4 }
        }
    }
}
