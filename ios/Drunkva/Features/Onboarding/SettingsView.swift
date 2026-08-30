import SwiftUI

/// Where the app points, who it is signed in as, and the small print.
@MainActor
struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var draftURL = ""
    @State private var showToken = false
    @State private var copied = false
    @State private var confirmSignOut = false

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.25, speed: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Capsule().fill(Ink.hairline).frame(width: 40, height: 4)
                        .frame(maxWidth: .infinity)

                    NeonTitle(text: "SETTINGS", size: 30)

                    accountCard
                    photoCard
                    serverCard
                    tokenCard
                    smallPrint

                    GhostButton(title: "Done", systemImage: nil) { dismiss() }
                    Color.clear.frame(height: 30)
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .confirmationDialog(
            "Sign out?",
            isPresented: $confirmSignOut,
            titleVisibility: .visible
        ) {
            Button("Sign out", role: .destructive) {
                store.signOut()
                dismiss()
            }
            Button("Stay", role: .cancel) {}
        } message: {
            Text(
                "Your sessions stay on the server. You will need your token to get back in, "
                + "so copy it first if you have not."
            )
        }
        .task { draftURL = store.serverURL }
    }

    // MARK: - Cards

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Signed in as")

            if let me = store.me {
                HStack(spacing: 13) {
                    AvatarBubble(emoji: me.avatar, size: 54, photoUrl: me.photoUrl)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(me.displayName)
                            .font(.label(17))
                            .foregroundStyle(Ink.chalk)
                        Text("@\(me.handle)\(me.city.isEmpty ? "" : " · \(me.city)")")
                            .font(.body(12))
                            .foregroundStyle(Ink.ghost)
                    }
                    Spacer()
                }

                GhostButton(title: "Sign out", systemImage: "rectangle.portrait.and.arrow.right", tint: Ink.blush) {
                    confirmSignOut = true
                }
            } else {
                Text("Not signed in.")
                    .font(.body(13))
                    .foregroundStyle(Ink.mist)
            }
        }
        .glassCard(padding: 18)
    }

    private var photoCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Your face", subtitle: "replaces the emoji everywhere")

            HStack(spacing: 14) {
                AvatarBubble(
                    emoji: store.me?.avatar ?? "\u{1F47E}",
                    size: 66,
                    photoUrl: store.me?.photoUrl
                )

                VStack(spacing: 8) {
                    PhotoPickButton { data in
                        await store.setMyPhoto(data)
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "photo.on.rectangle")
                            Text("Choose a photo").font(.label(14))
                        }
                        .foregroundStyle(Ink.void)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Capsule().fill(Ink.sweep))
                    }

                    if store.me?.photoUrl != nil {
                        GhostButton(title: "Back to emoji", systemImage: nil, tint: Ink.blush) {
                            Task { await store.clearMyPhoto() }
                        }
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private var serverCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(
                title: "Backend",
                subtitle: "the simulator can use 127.0.0.1; a real phone needs your Mac's LAN address"
            )

            TextField("http://127.0.0.1:7799", text: $draftURL)
                .textFieldStyle(.plain)
                .font(.body(14))
                .foregroundStyle(Ink.chalk)
                #if canImport(UIKit)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
                #endif
                .autocorrectionDisabled()
                .padding(.horizontal, 15)
                .padding(.vertical, 12)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))

            HStack(spacing: 8) {
                Circle()
                    .fill(store.connected ? Ink.acid : Ink.magenta)
                    .frame(width: 8, height: 8)
                    .glow(store.connected ? Ink.acid : Ink.magenta, radius: 8)
                Text(store.connected ? "Connected" : "Not reachable")
                    .font(.body(12))
                    .foregroundStyle(Ink.mist)
                Spacer()
                Button {
                    store.serverURL = draftURL
                    Task { await store.bootstrap() }
                } label: {
                    Chip(text: "Test", tint: Ink.cyan, filled: true)
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard(padding: 18)
    }

    private var tokenCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Your key",
                subtitle: "this is the whole account - anyone holding it is you"
            )

            if let token = store.token {
                Text(showToken ? token : String(repeating: "\u{2022}", count: 28))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundStyle(showToken ? Ink.amber : Ink.ghost)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 11)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    )

                HStack(spacing: 8) {
                    Button {
                        showToken.toggle()
                        Haptics.tap()
                    } label: {
                        Chip(text: showToken ? "Hide" : "Reveal", tint: Ink.violet)
                    }
                    .buttonStyle(.plain)

                    Button {
                        copyToPasteboard(token)
                        copied = true
                        Haptics.success()
                    } label: {
                        Chip(text: copied ? "Copied" : "Copy", tint: Ink.cyan, filled: copied)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                }

                Text(
                    "Save it somewhere safe. It is the only way back into this account on "
                    + "another device, and the server cannot show it to you again."
                )
                .font(.body(11))
                .foregroundStyle(Ink.ghost)
            }
        }
        .glassCard(padding: 18)
    }

    private var smallPrint: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "The small print")
            Text(
                "The BAC readout is a Widmark estimate from the 1930s applied to numbers "
                + "you typed in yourself. It is entertainment. It is not a breathalyser, "
                + "and it can never tell you whether you are safe to drive."
            )
            .font(.body(12))
            .foregroundStyle(Ink.mist)

            Text("Chaos score is made up. Trophies are made up. The hangover is real.")
                .font(.body(12))
                .foregroundStyle(Ink.ghost)
        }
        .glassCard(padding: 18)
    }

    private func copyToPasteboard(_ value: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = value
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        #endif
    }
}

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
