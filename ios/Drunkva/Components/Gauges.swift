import SwiftUI

/// The chaos score, as a dial. Strava has a heart-rate zone chart; this is worse.
@MainActor
struct ChaosDial: View {
    var score: Int
    var band: ChaosBand
    var size: CGFloat = 148

    @State private var swept: Double = 0

    private var fraction: Double { min(Double(score) / 100, 1) }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.06), lineWidth: size * 0.11)

            Circle()
                .trim(from: 0, to: swept * fraction)
                .stroke(
                    AngularGradient(
                        colors: [Ink.cyan, Ink.acid, Ink.amber, Ink.magenta, Ink.violet, Ink.cyan],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .glow(Ink.chaos(score), radius: 18)

            VStack(spacing: 0) {
                Text(band.emoji)
                    .font(.system(size: size * 0.20))
                Text("\(score)")
                    .font(.readout(size * 0.30))
                    .foregroundStyle(Ink.chalk)
                    .contentTransition(.numericText())
                Text(band.label)
                    .eyebrowStyle(Ink.chaos(score))
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.spring(response: 1.1, dampingFraction: 0.75)) { swept = 1 }
        }
    }
}

/// A glass that fills up. Used on the record screen for the running unit count.
@MainActor
struct LiquidGlass: View {
    /// 0-1 fill level.
    var level: Double
    var tint: Color = Ink.amber
    var width: CGFloat = 108

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let height = width * 1.35

            ZStack(alignment: .bottom) {
                GlassShape()
                    .fill(Color.white.opacity(0.04))

                WaveShape(phase: t * 1.6, amplitude: 0.035 + 0.02 * sin(t), level: level)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(0.95), tint.opacity(0.45)],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .glow(tint, radius: 20)

                WaveShape(phase: t * 1.9 + 1.4, amplitude: 0.03, level: level)
                    .fill(Color.white.opacity(0.16))
                    .blendMode(.plusLighter)

                GlassShape()
                    .strokeBorder(Ink.coolGlass, lineWidth: 1.4)
            }
            .frame(width: width, height: height)
            .clipShape(GlassShape())
            .overlay(
                GlassShape().strokeBorder(Color.white.opacity(0.22), lineWidth: 1.2)
            )
        }
    }
}

/// A tapered pint-ish silhouette.
struct GlassShape: InsettableShape {
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let taper = r.width * 0.13
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - taper, y: r.maxY - r.height * 0.05))
        path.addQuadCurve(
            to: CGPoint(x: r.minX + taper, y: r.maxY - r.height * 0.05),
            control: CGPoint(x: r.midX, y: r.maxY + r.height * 0.03)
        )
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> GlassShape {
        GlassShape(inset: inset + amount)
    }
}

/// Sine surface at a given fill level, in normalised shape space.
struct WaveShape: Shape {
    var phase: Double
    var amplitude: Double
    var level: Double

    func path(in rect: CGRect) -> Path {
        let clamped = max(0.0, min(level, 1.0))
        let surface = rect.maxY - rect.height * CGFloat(clamped)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: surface))

        let steps = 48
        for step in 0...steps {
            let x = rect.minX + rect.width * CGFloat(step) / CGFloat(steps)
            let angle = Double(step) / Double(steps) * .pi * 3 + phase
            let y = surface + CGFloat(sin(angle) * amplitude) * rect.height
            path.addLine(to: CGPoint(x: x, y: y))
        }

        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Ring used for challenge and badge progress.
@MainActor
struct ProgressRing: View {
    var progress: Double
    var tint: Color
    var size: CGFloat = 46
    var lineWidth: CGFloat = 5
    var label: String?

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(
                    LinearGradient(colors: [tint, tint.opacity(0.4)], startPoint: .top, endPoint: .bottom),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .glow(tint, radius: 10)
            if let label {
                Text(label)
                    .font(.label(size * 0.28))
                    .foregroundStyle(Ink.chalk)
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.7, dampingFraction: 0.8), value: progress)
    }
}
