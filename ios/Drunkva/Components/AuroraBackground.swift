import SwiftUI

/// The thing behind everything: slow neon blobs drifting in a dark room.
///
/// Drawn in a single Canvas rather than as stacked blurred Circles, because a
/// dozen animated `.blur` layers is a reliable way to make a phone warm.
@MainActor
struct AuroraBackground: View {
    /// 0 = calm, 1 = fully unwell. The record screen pushes this up as the
    /// session gets messier.
    var intensity: Double = 0.35
    var speed: Double = 1

    private struct Blob {
        let hue: Color
        let radius: CGFloat
        let orbit: CGFloat
        let phase: Double
        let rate: Double
    }

    private let blobs: [Blob] = [
        Blob(hue: Ink.violet, radius: 0.62, orbit: 0.30, phase: 0.0, rate: 0.09),
        Blob(hue: Ink.magenta, radius: 0.48, orbit: 0.36, phase: 1.7, rate: -0.13),
        Blob(hue: Ink.cyan, radius: 0.44, orbit: 0.28, phase: 3.1, rate: 0.16),
        Blob(hue: Ink.acid, radius: 0.34, orbit: 0.40, phase: 4.6, rate: -0.07),
        Blob(hue: Ink.amber, radius: 0.30, orbit: 0.24, phase: 5.9, rate: 0.11),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate * speed

            Canvas { context, size in
                let short = min(size.width, size.height)
                context.addFilter(.blur(radius: short * 0.16))
                context.blendMode = .plusLighter

                for blob in blobs {
                    let angle = t * blob.rate + blob.phase
                    let wobble = sin(t * 0.31 + blob.phase) * 0.06
                    let orbit = (blob.orbit + wobble) * short
                    let center = CGPoint(
                        x: size.width / 2 + cos(angle) * orbit,
                        y: size.height / 2 + sin(angle * 1.3) * orbit * 0.9
                    )
                    let radius = blob.radius * short * (0.85 + 0.25 * sin(t * 0.4 + blob.phase))
                    let rect = CGRect(
                        x: center.x - radius,
                        y: center.y - radius,
                        width: radius * 2,
                        height: radius * 2
                    )
                    context.fill(
                        Circle().path(in: rect),
                        with: .radialGradient(
                            Gradient(colors: [
                                blob.hue.opacity(0.55 * (0.35 + intensity)),
                                blob.hue.opacity(0),
                            ]),
                            center: center,
                            startRadius: 0,
                            endRadius: radius
                        )
                    )
                }
            }
        }
        .background(Ink.void)
        .overlay(FilmGrain().opacity(0.16))
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// A static speckle layer. Stops the gradients from banding and adds the
/// slightly-degraded feel the rest of the design is going for.
@MainActor
struct FilmGrain: View {
    var body: some View {
        Canvas { context, size in
            var generator = SplitMix(seed: 0xD3AD_BEEF)
            context.blendMode = .plusLighter
            let count = Int(size.width * size.height / 900)
            for _ in 0..<count {
                let x = generator.nextUnit() * size.width
                let y = generator.nextUnit() * size.height
                let alpha = 0.02 + generator.nextUnit() * 0.10
                context.fill(
                    Path(ellipseIn: CGRect(x: x, y: y, width: 1.2, height: 1.2)),
                    with: .color(.white.opacity(alpha))
                )
            }
        }
        .allowsHitTesting(false)
    }
}

/// Deterministic noise, so the grain does not crawl on every redraw.
struct SplitMix {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double {
        Double(next() >> 11) / Double(1 << 53)
    }
}
