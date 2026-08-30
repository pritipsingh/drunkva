import SwiftUI

enum Tab: Hashable {
    case feed, explore, record, clubs, profile
}

/// Signed out, this is the sign-up screen. Signed in, it is a tab bar with a
/// raised record button in the middle, because that is the shape every fitness
/// app has agreed on and this one is not brave enough to differ.
@MainActor
struct RootView: View {
    @Environment(Store.self) private var store

    @State private var tab: Tab = .feed
    @State private var showRecorder = false
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .bottom) {
            AuroraBackground(intensity: store.liveSession == nil ? 0.3 : 0.65)

            if store.signedIn && store.me != nil {
                signedIn
            } else {
                OnboardingView()
            }
        }
        .preferredColorScheme(.dark)
        .tint(Ink.acid)
        .overlay(alignment: .top) {
            if let banner = store.banner {
                BannerStrip(message: banner) { store.clearBanner() }
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.banner)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.liveSession?.id)
        .animation(.easeInOut(duration: 0.25), value: store.signedIn)
        .sheet(isPresented: $showRecorder) {
            RecordView()
                .environment(store)
                .phoneSheet()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environment(store)
                .phoneSheet()
        }
        .task { await store.bootstrap() }
    }

    private var signedIn: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .feed, .record: FeedView(showSettings: $showSettings)
                case .explore: ExploreView()
                case .clubs: ClubsView()
                case .profile: ProfileView(handle: store.handle, showSettings: $showSettings)
                }
            }
            .transition(.opacity)

            VStack(spacing: 10) {
                if let live = store.liveSession {
                    LiveSessionBar(session: live) { showRecorder = true }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                tabBar
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            tabButton(.feed, icon: "bolt.horizontal.fill", label: "Feed")
            tabButton(.explore, icon: "map.fill", label: "Explore")

            Button {
                Haptics.thud()
                showRecorder = true
            } label: {
                ZStack {
                    Circle()
                        .fill(Ink.sweep)
                        .frame(width: 58, height: 58)
                        .glow(Ink.magenta, radius: 22)
                    Image(systemName: store.liveSession == nil ? "plus" : "waveform")
                        .font(.system(size: 22, weight: .black))
                        .foregroundStyle(Ink.void)
                }
                .offset(y: -14)
            }
            .buttonStyle(PressScale())
            .frame(maxWidth: .infinity)

            tabButton(.clubs, icon: "person.3.fill", label: "Clubs")
            tabButton(.profile, icon: "person.crop.circle.fill", label: "You")
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(Ink.void.opacity(0.5))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Ink.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
    }

    private func tabButton(_ target: Tab, icon: String, label: String) -> some View {
        Button {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.18)) { tab = target }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(label)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
            }
            .foregroundStyle(tab == target ? Ink.acid : Ink.ghost)
            .glow(tab == target ? Ink.acid : .clear, radius: 8)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// Persistent "you are still out" strip, mirroring Strava's in-progress banner.
@MainActor
struct LiveSessionBar: View {
    var session: DrinkSession
    var onTap: () -> Void

    @State private var pulse = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Ink.acid.opacity(0.25))
                        .frame(width: 34, height: 34)
                        .scaleEffect(pulse ? 1.25 : 0.9)
                    Text(session.vibe).font(.system(size: 16))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(session.title)
                        .font(.label(14))
                        .foregroundStyle(Ink.chalk)
                        .lineLimit(1)
                    Text("\(Fmt.units(session.totalUnits)) units · \(Fmt.duration(session.durationMinutes)) · live")
                        .font(.body(11))
                        .foregroundStyle(Ink.acid)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Ink.mist)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(.ultraThinMaterial)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Ink.acid.opacity(0.5), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, 14)
        }
        .buttonStyle(PressScale())
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}
