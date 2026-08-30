import SwiftUI

/// The blood-alcohol squiggle. Strava draws elevation; we draw regret.
///
/// Hand-drawn rather than Swift Charts so the line can glow, the fill can bleed
/// and the peak can be marked without fighting a chart library's opinions.
@MainActor
struct BACWave: View {
    var curve: [BACPoint]
    var tint: Color = Ink.magenta
    var height: CGFloat = 130
    var showPeak = true

    @State private var reveal: CGFloat = 0

    private var peak: Double { curve.map(\.bac).max() ?? 0 }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let maxBac = max(peak, 0.02)
            let points = normalised(in: size, maxBac: maxBac)

            ZStack {
                gridLines(size: size)

                if points.count > 1 {
                    // Fill under the curve.
                    smoothPath(points, closingIn: size)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.42), tint.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .mask(revealMask(size: size))

                    smoothPath(points, closingIn: nil)
                        .trim(from: 0, to: reveal)
                        .stroke(
                            LinearGradient(
                                colors: [Ink.cyan, tint, Ink.violet],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
                        )
                        .glow(tint, radius: 16)

                    if showPeak, let marker = peakPoint(points) {
                        Circle()
                            .fill(Ink.chalk)
                            .frame(width: 8, height: 8)
                            .glow(tint, radius: 12)
                            .position(marker)
                            .opacity(reveal > 0.9 ? 1 : 0)
                    }
                }
            }
        }
        .frame(height: height)
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { reveal = 1 }
        }
    }

    private func normalised(in size: CGSize, maxBac: Double) -> [CGPoint] {
        guard curve.count > 1, let span = curve.last?.minute, span > 0 else { return [] }
        let topPadding: CGFloat = 12
        return curve.map { point in
            CGPoint(
                x: size.width * CGFloat(point.minute / span),
                y: topPadding + (size.height - topPadding) * CGFloat(1 - point.bac / maxBac)
            )
        }
    }

    private func peakPoint(_ points: [CGPoint]) -> CGPoint? {
        points.min(by: { $0.y < $1.y })
    }

    /// Catmull-Rom-ish smoothing, cheap version: midpoints with quad curves.
    private func smoothPath(_ points: [CGPoint], closingIn size: CGSize?) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)

        for index in 1..<points.count {
            let previous = points[index - 1]
            let current = points[index]
            let mid = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
            path.addQuadCurve(to: mid, control: previous)
        }
        if let last = points.last { path.addLine(to: last) }

        if let size {
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.addLine(to: CGPoint(x: 0, y: size.height))
            path.closeSubpath()
        }
        return path
    }

    private func revealMask(size: CGSize) -> some View {
        Rectangle()
            .frame(width: size.width * reveal, height: size.height)
            .frame(width: size.width, alignment: .leading)
    }

    private func gridLines(size: CGSize) -> some View {
        Path { path in
            for step in 1..<4 {
                let y = size.height * CGFloat(step) / 4
                path.move(to: CGPoint(x: 0, y: y))
                path.addLine(to: CGPoint(x: size.width, y: y))
            }
        }
        .stroke(Color.white.opacity(0.05), lineWidth: 1)
    }
}

/// Twelve weeks of units. The profile's training-load block.
@MainActor
struct WeekBars: View {
    var weeks: [WeekBar]
    var height: CGFloat = 96

    @State private var grown = false

    private var peak: Double { max(weeks.map(\.units).max() ?? 1, 1) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(weeks.enumerated()), id: \.element.id) { index, week in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: index == weeks.count - 1
                                    ? [Ink.acid, Ink.cyan]
                                    : [Ink.violet.opacity(0.9), Ink.magenta.opacity(0.5)],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(height: grown ? max(3, height * CGFloat(week.units / peak)) : 3)
                        .glow(index == weeks.count - 1 ? Ink.acid : Ink.violet, radius: 8)

                    Text(Fmt.weekLabel(week.weekStart))
                        .font(.system(size: 8, weight: .semibold, design: .rounded))
                        .foregroundStyle(Ink.ghost)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .frame(height: height + 16, alignment: .bottom)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7).delay(0.1)) { grown = true }
        }
    }
}

/// Horizontal split of what someone actually drinks.
@MainActor
struct CategoryBar: View {
    var breakdown: [CategoryBreakdown]

    private var total: Double { max(breakdown.reduce(0) { $0 + $1.units }, 0.01) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(breakdown) { slice in
                        Ink.tint(slice.tint)
                            .frame(width: max(2, proxy.size.width * CGFloat(slice.units / total) - 2))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 12)

            FlowRow(spacing: 8) {
                ForEach(breakdown) { slice in
                    HStack(spacing: 5) {
                        Circle().fill(Ink.tint(slice.tint)).frame(width: 7, height: 7)
                        Text("\(slice.emoji) \(slice.count)")
                            .font(.body(12))
                            .foregroundStyle(Ink.mist)
                    }
                }
            }
        }
    }
}

/// Minimal wrapping HStack. Used for chips and legends.
struct FlowRow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += lineHeight + spacing
                lineHeight = 0
            }
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += lineHeight + spacing
                lineHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
