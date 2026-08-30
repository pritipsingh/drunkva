import SwiftUI

/// Drunkva's look: near-black glass, neon ink, and nothing at rest.
///
/// The palette is deliberately over-saturated. Everything on top of it is either
/// a material or a gradient, so flat fills basically never appear.
enum Ink {
    static let void = Color(hex: 0x07060D)
    static let voidLift = Color(hex: 0x11101E)

    static let acid = Color(hex: 0x7CFF6B)
    static let magenta = Color(hex: 0xFF2D95)
    static let cyan = Color(hex: 0x00E5FF)
    static let violet = Color(hex: 0x7B2CFF)
    static let amber = Color(hex: 0xFFB020)
    static let blush = Color(hex: 0xFF6B9D)

    static let chalk = Color.white
    static let mist = Color.white.opacity(0.62)
    static let ghost = Color.white.opacity(0.34)
    static let hairline = Color.white.opacity(0.10)

    /// The signature sweep. Used for headlines, rings and anything that should
    /// look slightly radioactive.
    static let sweep = LinearGradient(
        colors: [magenta, violet, cyan, acid],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let heat = LinearGradient(
        colors: [amber, magenta, violet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let coolGlass = LinearGradient(
        colors: [Color.white.opacity(0.18), Color.white.opacity(0.02)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func tint(_ hex: String) -> Color {
        Color(hexString: hex) ?? cyan
    }

    /// Colour for a chaos score, 0-100.
    static func chaos(_ score: Int) -> Color {
        switch score {
        case ..<15: return cyan
        case ..<30: return acid
        case ..<50: return amber
        case ..<70: return blush
        case ..<88: return magenta
        default: return violet
        }
    }

    static func category(_ id: String) -> Color {
        switch id {
        case "beer": return amber
        case "wine": return magenta
        case "cocktail": return Color(hex: 0x00E5C0)
        case "shot": return Color(hex: 0xFF3D71)
        case "seltzer": return Color(hex: 0x4CC9F0)
        case "cider": return blush
        case "soft": return acid
        case "water": return Color(hex: 0x5AA9FF)
        default: return cyan
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// Parses "#RRGGBB" as sent by the backend catalog.
    init?(hexString: String) {
        var trimmed = hexString.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") { trimmed.removeFirst() }
        guard trimmed.count == 6, let value = UInt32(trimmed, radix: 16) else { return nil }
        self.init(hex: value)
    }
}

// MARK: - Type

extension Font {
    /// Numbers that want to be read across a room.
    static func readout(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }

    static func label(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded)
    }

    static func body(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .rounded)
    }

    /// Small all-caps eyebrow text.
    static func eyebrow(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }
}

// MARK: - Reusable modifiers

struct GlowText: ViewModifier {
    var color: Color
    var radius: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .shadow(color: color.opacity(0.75), radius: radius / 2)
            .shadow(color: color.opacity(0.35), radius: radius)
    }
}

struct NeonStroke: ViewModifier {
    var corner: CGFloat = 24
    var gradient: LinearGradient = Ink.sweep
    var width: CGFloat = 1

    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .strokeBorder(gradient, lineWidth: width)
                .blendMode(.plusLighter)
        )
    }
}

extension View {
    func glow(_ color: Color, radius: CGFloat = 14) -> some View {
        modifier(GlowText(color: color, radius: radius))
    }

    func neonStroke(corner: CGFloat = 24, gradient: LinearGradient = Ink.sweep, width: CGFloat = 1) -> some View {
        modifier(NeonStroke(corner: corner, gradient: gradient, width: width))
    }

    /// The house card: dark glass, hairline edge, generous corner.
    func glassCard(corner: CGFloat = 26, padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(Ink.voidLift.opacity(0.55))
                    .background(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Ink.coolGlass, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }

    /// Pin a sheet to phone proportions.
    ///
    /// On iOS a sheet is handed the screen width and this does nothing. The Mac
    /// build has no screen to match, so sheets size to their content and sprawl
    /// far wider than the window behind them - this gives them the same frame as
    /// the main window instead.
    @ViewBuilder
    func phoneSheet() -> some View {
        #if os(macOS)
        self.frame(width: 430, height: 932)
        #else
        self
        #endif
    }

    func eyebrowStyle(_ color: Color = Ink.ghost) -> some View {
        self
            .font(.eyebrow())
            .textCase(.uppercase)
            .kerning(1.6)
            .foregroundStyle(color)
    }
}
