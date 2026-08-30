import SwiftUI

/// The screen you get when you stop the clock: the dial, the numbers, and the
/// coach telling you what it thinks.
@MainActor
struct SessionSummaryView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var session: DrinkSession
    var onDone: () -> Void

    @State private var take: CoachTake?
    @State private var loading = true
    @State private var titleIdeas: [String] = []
    @State private var newTitle = ""
    @State private var showShare = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            AuroraBackground(intensity: 0.55, speed: 1.4)
            Confetti()

            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 4) {
                        Text("SESSION COMPLETE").eyebrowStyle(Ink.acid)
                        Text("\(session.vibe) \(session.title)")
                            .font(.readout(26))
                            .foregroundStyle(Ink.chalk)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 24)

                    ChaosDial(score: session.chaosScore, band: session.chaosBand, size: 168)

                    HStack(spacing: 0) {
                        StatTile(value: Fmt.units(session.totalUnits), label: "units", tint: Ink.amber)
                        StatTile(value: Fmt.duration(session.durationMinutes), label: "elapsed", tint: Ink.acid)
                        StatTile(value: "\(session.venueCount)", label: "venues", tint: Ink.cyan)
                        StatTile(value: Fmt.bac(session.peakBac), label: "peak bac", tint: Ink.magenta)
                    }
                    .glassCard(padding: 18)

                    coachCard

                    renameCard

                    NeonButton(title: "Share to Instagram", systemImage: "camera.fill") {
                        showShare = true
                    }

                    GhostButton(title: "Done", systemImage: "checkmark") {
                        Haptics.success()
                        onDone()
                    }

                    Text("Already saved to your feed.")
                        .font(.body(11))
                        .foregroundStyle(Ink.ghost)

                    Color.clear.frame(height: 30)
                }
                .padding(.horizontal, 18)
            }
            .scrollIndicators(.hidden)

            // Always an obvious way out. The buttons below both *do* something;
            // this one just leaves.
            Button(action: onDone) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Ink.mist)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Ink.void.opacity(0.55)))
                    .overlay(Circle().strokeBorder(Ink.hairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(16)
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showShare) {
            ShareSheetView(session: session).environment(store).phoneSheet()
        }
        .task {
            take = await store.coachTake(session.id)
            loading = false
        }
    }

    private var coachCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Coach's take")

            if loading {
                HStack(spacing: 10) {
                    ProgressView().tint(Ink.acid)
                    Text("Reading the damage")
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                }
            } else if let take {
                Text(take.headline)
                    .font(.readout(20))
                    .foregroundStyle(Ink.sweep)
                    .glow(Ink.cyan, radius: 12)
                Text(take.verdict)
                    .font(.body(14))
                    .foregroundStyle(Ink.chalk)
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "sunrise.fill").foregroundStyle(Ink.blush)
                    Text(take.tomorrow)
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                }
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: "arrow.turn.up.right").foregroundStyle(Ink.acid)
                    Text(take.nudge)
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                }
            }
        }
        .glassCard(padding: 18)
    }

    private var renameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Rename it", subtitle: "if the coach did it better")

            if titleIdeas.isEmpty {
                GhostButton(title: "Suggest titles", systemImage: "wand.and.stars", tint: Ink.violet) {
                    Task { titleIdeas = await store.titleIdeas(session.id) }
                }
            } else {
                FlowRow(spacing: 7) {
                    ForEach(titleIdeas, id: \.self) { idea in
                        Button {
                            newTitle = idea
                            Task {
                                await store.updateLiveSession(SessionPatch(title: idea))
                            }
                            Haptics.tap()
                        } label: {
                            Chip(text: idea, tint: Ink.violet, filled: newTitle == idea)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }
}

/// Falling neon confetti. Purely decorative, deliberately cheap: one Canvas,
/// no per-particle views.
@MainActor
struct Confetti: View {
    var count = 70

    private let colors: [Color] = [Ink.acid, Ink.magenta, Ink.cyan, Ink.amber, Ink.violet]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate

            Canvas { context, size in
                var generator = SplitMix(seed: 0xC0FF_EE00)
                context.blendMode = .plusLighter

                for index in 0..<count {
                    let lane = generator.nextUnit()
                    let speed = 0.35 + generator.nextUnit() * 0.55
                    let drift = generator.nextUnit() * 2 - 1
                    let spin = generator.nextUnit() * 6
                    let color = colors[index % colors.count]

                    let progress = (t * speed + generator.nextUnit()).truncatingRemainder(dividingBy: 1)
                    let y = progress * (size.height + 60) - 30
                    let x = lane * size.width + sin(t * 1.2 + spin) * 26 * drift

                    let rect = CGRect(x: x, y: y, width: 5, height: 11)
                    var path = Path(roundedRect: rect, cornerRadius: 1.6)
                    path = path.applying(
                        CGAffineTransform(translationX: rect.midX, y: rect.midY)
                            .rotated(by: t * 2 + spin)
                            .translatedBy(x: -rect.midX, y: -rect.midY)
                    )
                    context.fill(path, with: .color(color.opacity(0.75 * (1 - progress * 0.5))))
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
