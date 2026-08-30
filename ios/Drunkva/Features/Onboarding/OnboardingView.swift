import SwiftUI

/// First launch: make an account, or restore one with its key.
@MainActor
struct OnboardingView: View {
    @Environment(Store.self) private var store

    @State private var mode = "new"
    @State private var handle = ""
    @State private var name = ""
    @State private var city = ""
    @State private var avatar = "\u{1F47E}"
    @State private var weight: Double = 72
    @State private var pastedToken = ""
    @State private var working = false
    @State private var serverDraft = ""
    @State private var showServer = false

    private let avatars = [
        "\u{1F47E}", "\u{1F984}", "\u{1F52E}", "\u{1F3B7}",
        "\u{1F30A}", "\u{1F3C1}", "\u{1F98A}", "\u{1F419}",
    ]

    private var cleanedHandle: String {
        handle
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.45, speed: 0.8)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    hero

                    if !store.connected {
                        offlineCard
                    }

                    NeonPicker(
                        options: [("new", "New account"), ("restore", "I have a key")],
                        selection: $mode
                    )

                    if mode == "new" { newAccount } else { restore }

                    Color.clear.frame(height: 40)
                }
                .padding(.horizontal, 20)
                .padding(.top, 40)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
        .task {
            serverDraft = store.serverURL
            await store.checkConnection()
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            NeonTitle(text: "DRUNKVA", size: 44)
            Text("the only sport you already train for")
                .font(.body(13))
                .foregroundStyle(Ink.mist)
        }
        .padding(.bottom, 8)
    }

    private var offlineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Circle().fill(Ink.magenta).frame(width: 8, height: 8)
                Text("Cannot reach the backend")
                    .font(.label(14))
                    .foregroundStyle(Ink.chalk)
            }
            Text("Start it with ./run.sh, then check the address below.")
                .font(.body(12))
                .foregroundStyle(Ink.ghost)

            if showServer {
                TextField("http://127.0.0.1:7799", text: $serverDraft)
                    .textFieldStyle(.plain)
                    .font(.body(13))
                    .foregroundStyle(Ink.chalk)
                    #if canImport(UIKit)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    #endif
                    .autocorrectionDisabled()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
            }

            HStack(spacing: 8) {
                Button {
                    showServer.toggle()
                } label: {
                    Chip(text: showServer ? "Hide" : "Change address", tint: Ink.violet)
                }
                .buttonStyle(.plain)

                Button {
                    if showServer { store.serverURL = serverDraft }
                    Task { await store.bootstrap() }
                } label: {
                    Chip(text: "Retry", tint: Ink.cyan, filled: true)
                }
                .buttonStyle(.plain)
                Spacer()
            }
        }
        .glassCard(padding: 18)
    }

    private var newAccount: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Who are you", subtitle: "no email, no password, no verification")

                field("Handle", text: $handle, placeholder: "nightbus")
                if !handle.isEmpty && cleanedHandle != handle.lowercased().trimmingCharacters(in: .whitespaces) {
                    Text("Will be saved as @\(cleanedHandle)")
                        .font(.body(11))
                        .foregroundStyle(Ink.amber)
                }
                field("Display name", text: $name, placeholder: "Night Bus")
                field("City", text: $city, placeholder: "London")

                VStack(alignment: .leading, spacing: 8) {
                    Text("Avatar").eyebrowStyle()
                    HStack(spacing: 8) {
                        ForEach(avatars, id: \.self) { option in
                            Button {
                                avatar = option
                                Haptics.tap()
                            } label: {
                                Text(option)
                                    .font(.system(size: 20))
                                    .frame(width: 38, height: 38)
                                    .background(
                                        Circle().fill(avatar == option
                                            ? Ink.acid.opacity(0.2)
                                            : Color.white.opacity(0.05))
                                    )
                                    .overlay(
                                        Circle().strokeBorder(
                                            avatar == option ? Ink.acid : Ink.hairline,
                                            lineWidth: 1.3
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("You can swap this for a photo later.")
                        .font(.body(10))
                        .foregroundStyle(Ink.ghost)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Body weight").eyebrowStyle()
                        Spacer()
                        Text("\(Int(weight)) kg")
                            .font(.label(14))
                            .foregroundStyle(Ink.cyan)
                    }
                    Slider(value: $weight, in: 40...140, step: 1).tint(Ink.cyan)
                    Text("Only feeds the toy BAC estimate. Nothing else reads it.")
                        .font(.body(10))
                        .foregroundStyle(Ink.ghost)
                }
            }
            .glassCard(padding: 18)

            NeonButton(title: working ? "Creating\u{2026}" : "Create account", systemImage: "sparkles") {
                guard !cleanedHandle.isEmpty, !working else { return }
                working = true
                Task {
                    _ = await store.signUp(
                        handle: cleanedHandle,
                        name: name.isEmpty ? cleanedHandle : name,
                        avatar: avatar,
                        city: city,
                        weight: weight
                    )
                    working = false
                }
            }
            .opacity(cleanedHandle.isEmpty || !store.connected ? 0.45 : 1)
            .disabled(cleanedHandle.isEmpty || !store.connected || working)

            Text(
                "You will get a key that is the account. Copy it from Settings and keep it "
                + "somewhere safe: it is the only way back in if you reinstall."
            )
            .font(.body(11))
            .foregroundStyle(Ink.ghost)
        }
    }

    private var restore: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Paste your key", subtitle: "from Settings on your other device")

                TextField("token", text: $pastedToken, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(Ink.chalk)
                    #if canImport(UIKit)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .lineLimit(3, reservesSpace: true)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.06))
                    )
            }
            .glassCard(padding: 18)

            NeonButton(title: "Sign in", systemImage: "key.fill") {
                guard !pastedToken.isEmpty, !working else { return }
                working = true
                Task {
                    _ = await store.signIn(token: pastedToken)
                    working = false
                }
            }
            .opacity(pastedToken.isEmpty || !store.connected ? 0.45 : 1)
            .disabled(pastedToken.isEmpty || !store.connected || working)
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).eyebrowStyle()
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.body(15))
                .foregroundStyle(Ink.chalk)
                #if canImport(UIKit)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
        }
    }
}
