import SwiftUI

/// Section title with the house gradient bleeding through the letters.
@MainActor
struct NeonTitle: View {
    var text: String
    var size: CGFloat = 30

    var body: some View {
        Text(text)
            .font(.readout(size))
            .foregroundStyle(Ink.sweep)
            .glow(Ink.magenta, radius: 16)
    }
}

@MainActor
struct SectionHeader: View {
    var title: String
    var subtitle: String?
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.label(17))
                    .foregroundStyle(Ink.chalk)
                if let subtitle {
                    Text(subtitle)
                        .font(.body(12))
                        .foregroundStyle(Ink.ghost)
                }
            }
            Spacer()
            if let trailing {
                Text(trailing).eyebrowStyle(Ink.mist)
            }
        }
    }
}

/// Small labelled number. The building block of every stats strip in the app.
@MainActor
struct StatTile: View {
    var value: String
    var label: String
    var tint: Color = Ink.cyan
    var emoji: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if let emoji { Text(emoji).font(.system(size: 13)) }
                Text(value)
                    .font(.readout(21))
                    .foregroundStyle(tint)
                    .glow(tint, radius: 10)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            Text(label)
                .eyebrowStyle()
                .lineLimit(1)
                .minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

@MainActor
struct Chip: View {
    var text: String
    var tint: Color = Ink.mist
    var filled = false

    var body: some View {
        Text(text)
            .font(.label(12))
            .foregroundStyle(filled ? Ink.void : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.12)))
            )
            .overlay(Capsule().strokeBorder(tint.opacity(filled ? 0 : 0.35), lineWidth: 1))
    }
}

/// Avatar in a glowing ring: an uploaded face when there is one, the emoji otherwise.
@MainActor
struct AvatarBubble: View {
    @Environment(Store.self) private var store

    var emoji: String
    var size: CGFloat = 42
    var ringed = true
    var photoUrl: String?

    var body: some View {
        Group {
            if let url = store.mediaURL(photoUrl) {
                RemoteImage(url: url) {
                    AnyView(Text(emoji).font(.system(size: size * 0.5)))
                }
                .frame(width: size, height: size)
                .clipShape(Circle())
            } else {
                Text(emoji)
                    .font(.system(size: size * 0.5))
                    .frame(width: size, height: size)
            }
        }
        .background(Circle().fill(Ink.voidLift))
        .overlay(
            Circle().strokeBorder(ringed ? AnyShapeStyle(Ink.sweep) : AnyShapeStyle(Ink.hairline), lineWidth: 1.5)
        )
        .glow(Ink.violet, radius: ringed ? 8 : 0)
    }
}

/// The kudos button. Clinks, bursts, and turns gold once pressed.
@MainActor
struct CheersButton: View {
    var count: Int
    var active: Bool
    var action: () -> Void

    @State private var burst = false

    var body: some View {
        Button {
            if !active { burst = true }
            action()
        } label: {
            HStack(spacing: 6) {
                Text("\u{1F37B}")
                    .font(.system(size: 16))
                    .scaleEffect(active ? 1.18 : 1)
                    .rotationEffect(.degrees(active ? -12 : 0))
                Text("\(count)")
                    .font(.label(14))
                    .contentTransition(.numericText())
            }
            .foregroundStyle(active ? Ink.amber : Ink.mist)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(active ? Ink.amber.opacity(0.16) : Color.white.opacity(0.05))
            )
            .overlay(Capsule().strokeBorder(active ? Ink.amber.opacity(0.55) : Ink.hairline, lineWidth: 1))
            .overlay(alignment: .center) {
                if burst { SparkBurst().allowsHitTesting(false) }
            }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.35, dampingFraction: 0.5), value: active)
        .onChange(of: burst) { _, isBursting in
            guard isBursting else { return }
            Task {
                try? await Task.sleep(nanoseconds: 620_000_000)
                burst = false
            }
        }
    }
}

/// Little radial spray of sparks, for cheers and finished sessions.
@MainActor
struct SparkBurst: View {
    var tint: Color = Ink.amber
    var count = 10

    @State private var fired = false

    var body: some View {
        ZStack {
            ForEach(0..<count, id: \.self) { index in
                let angle = Double(index) / Double(count) * 2 * .pi
                Circle()
                    .fill(tint)
                    .frame(width: 4, height: 4)
                    .offset(
                        x: fired ? cos(angle) * 34 : 0,
                        y: fired ? sin(angle) * 34 : 0
                    )
                    .opacity(fired ? 0 : 1)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.55)) { fired = true }
        }
    }
}

/// Full-bleed primary button.
@MainActor
struct NeonButton: View {
    var title: String
    var systemImage: String?
    var gradient: LinearGradient = Ink.sweep
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).font(.label(16))
            }
            .foregroundStyle(Ink.void)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(gradient))
            .glow(Ink.magenta, radius: 18)
        }
        .buttonStyle(PressScale())
    }
}

@MainActor
struct GhostButton: View {
    var title: String
    var systemImage: String?
    var tint: Color = Ink.mist
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).font(.label(15))
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().strokeBorder(tint.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(PressScale())
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Shown when a list is empty, which for a fresh account is most of them.
@MainActor
struct EmptyState: View {
    var emoji: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Text(emoji).font(.system(size: 44))
            Text(title)
                .font(.label(17))
                .foregroundStyle(Ink.chalk)
            Text(message)
                .font(.body(13))
                .foregroundStyle(Ink.ghost)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 28)
    }
}

/// Error strip. Sits under the nav bar rather than stealing focus with an alert.
@MainActor
struct BannerStrip: View {
    var message: String
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "antenna.radiowaves.left.and.right.slash")
            Text(message)
                .font(.body(12))
                .lineLimit(3)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Ink.chalk)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Ink.magenta.opacity(0.22))
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Ink.magenta.opacity(0.5), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
    }
}

/// Segmented control that does not look like a segmented control.
@MainActor
struct NeonPicker<Value: Hashable>: View {
    var options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let active = option.value == selection
                Button {
                    Haptics.tap()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selection = option.value
                    }
                } label: {
                    Text(option.label)
                        .font(.label(13))
                        .foregroundStyle(active ? Ink.void : Ink.mist)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            Capsule().fill(active ? AnyShapeStyle(Ink.sweep) : AnyShapeStyle(Color.clear))
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
    }
}
