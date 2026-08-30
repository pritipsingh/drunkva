import SwiftUI

/// The record screen. Strava has a start button and a running clock; so does this,
/// it just measures something less admirable.
@MainActor
struct RecordView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var finished: DrinkSession?
    @State private var showDiscardPrompt = false

    var body: some View {
        ZStack {
            AuroraBackground(intensity: intensity, speed: 1 + intensity)

            if let live = store.liveSession {
                LiveRecorder(session: live, onFinish: finish, onDiscard: { showDiscardPrompt = true })
            } else {
                SessionStarter()
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $finished) { session in
            SessionSummaryView(session: session) { closeEverything() }
                .environment(store)
                .phoneSheet()
        }
        .confirmationDialog(
            "Bin this session?",
            isPresented: $showDiscardPrompt,
            titleVisibility: .visible
        ) {
            Button("Delete it", role: .destructive) {
                Task {
                    await store.discardLiveSession()
                    dismiss()
                }
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Everything logged in this session goes with it.")
        }
    }

    /// Drop the summary, then the recorder. SwiftUI will not reliably unwind two
    /// nested sheets in the same tick, so the outer dismiss waits for the inner
    /// sheet's animation to finish.
    private func closeEverything() {
        finished = nil
        Task {
            try? await Task.sleep(nanoseconds: 380_000_000)
            dismiss()
        }
    }

    /// The background gets more agitated as the night does.
    private var intensity: Double {
        guard let live = store.liveSession else { return 0.3 }
        return 0.3 + min(Double(live.chaosScore) / 100, 1) * 0.55
    }

    private func finish() {
        Task {
            finished = await store.finishSession()
        }
    }
}

// MARK: - Starting

@MainActor
struct SessionStarter: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var note = ""
    @State private var vibe = "\u{1F37B}"
    @State private var visibility = "everyone"

    private let vibes = ["\u{1F37B}", "\u{1F30C}", "\u{1F52E}", "\u{1F31A}", "\u{1F3B7}", "\u{1F379}", "\u{1F9CA}", "\u{1F480}"]

    private let starterTitles = [
        "Evening Pints",
        "Recovery Spritz",
        "Tempo Session",
        "Base Miles",
        "Negative Split Negronis",
        "Just The One",
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                grabHandle

                VStack(alignment: .leading, spacing: 4) {
                    NeonTitle(text: "NEW SESSION", size: 30)
                    Text("The clock starts when you tap go.")
                        .font(.body(13))
                        .foregroundStyle(Ink.ghost)
                }

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Call it something")
                    TextField("Thursday Evening Pints", text: $title)
                        .textFieldStyle(.plain)
                        .font(.label(17))
                        .foregroundStyle(Ink.chalk)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(Color.white.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))

                    FlowRow(spacing: 7) {
                        ForEach(starterTitles, id: \.self) { idea in
                            Button {
                                title = idea
                                Haptics.tap()
                            } label: {
                                Chip(text: idea, tint: Ink.cyan)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .glassCard(padding: 18)

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Vibe")
                    HStack(spacing: 9) {
                        ForEach(vibes, id: \.self) { option in
                            Button {
                                vibe = option
                                Haptics.tap()
                            } label: {
                                Text(option)
                                    .font(.system(size: 22))
                                    .frame(width: 42, height: 42)
                                    .background(
                                        Circle().fill(vibe == option
                                            ? Ink.acid.opacity(0.22)
                                            : Color.white.opacity(0.05))
                                    )
                                    .overlay(
                                        Circle().strokeBorder(
                                            vibe == option ? Ink.acid : Ink.hairline,
                                            lineWidth: 1.4
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .glassCard(padding: 18)

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Who sees it")
                    NeonPicker(
                        options: [
                            ("everyone", "Everyone"),
                            ("followers", "Followers"),
                            ("private", "Only me"),
                        ],
                        selection: $visibility
                    )
                    TextField("Optional note", text: $note, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.body(14))
                        .foregroundStyle(Ink.chalk)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white.opacity(0.06))
                        )
                }
                .glassCard(padding: 18)

                NeonButton(title: "Start the clock", systemImage: "play.fill") {
                    Task {
                        await store.startSession(
                            title: title.isEmpty ? "Evening Session" : title,
                            vibe: vibe,
                            note: note,
                            visibility: visibility
                        )
                    }
                }

                GhostButton(title: "Not tonight", systemImage: nil) { dismiss() }

                Color.clear.frame(height: 30)
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
        }
        .scrollIndicators(.hidden)
    }

    private var grabHandle: some View {
        Capsule()
            .fill(Ink.hairline)
            .frame(width: 40, height: 4)
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Recording

@MainActor
struct LiveRecorder: View {
    @Environment(Store.self) private var store

    var session: DrinkSession
    var onFinish: () -> Void
    var onDiscard: () -> Void

    @State private var showPicker = false
    @State private var venue = ""

    /// Ten standard drinks is a full glass. Past that it just stays full, which
    /// is its own kind of feedback.
    private var fillLevel: Double { min(session.totalUnits / 10, 1) }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                dial
                quickAdd
                venueField
                if !session.photos.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "Tonight in pictures", trailing: "\(session.photos.count)")
                    PhotoStrip(photos: session.photos, height: 130) { photo in
                        Task { await store.removeSessionPhoto(session.id, photoId: photo.id) }
                    }
                }
                .glassCard(padding: 18)
            }
            if !session.drinks.isEmpty { loggedList }
                controls
                Color.clear.frame(height: 40)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showPicker) {
            DrinkPickerView(venue: venue).environment(store).phoneSheet()
        }
        .onAppear {
            venue = session.venueStops.last?.name ?? ""
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Capsule().fill(Ink.hairline).frame(width: 40, height: 4)

            HStack(spacing: 8) {
                Circle()
                    .fill(Ink.acid)
                    .frame(width: 8, height: 8)
                    .glow(Ink.acid, radius: 8)
                Text("RECORDING").eyebrowStyle(Ink.acid)
            }
            .padding(.top, 6)

            Text("\(session.vibe) \(session.title)")
                .font(.readout(22))
                .foregroundStyle(Ink.chalk)
                .multilineTextAlignment(.center)
        }
    }

    private var dial: some View {
        VStack(spacing: 18) {
            ElapsedClock(since: session.startedAt)

            HStack(alignment: .center, spacing: 24) {
                LiquidGlass(
                    level: fillLevel,
                    tint: Ink.chaos(session.chaosScore),
                    width: 96
                )

                VStack(alignment: .leading, spacing: 14) {
                    readout(Fmt.units(session.totalUnits), "standard drinks", Ink.amber)
                    readout("\(session.drinkCount)", "logged", Ink.cyan)
                    readout(Fmt.bac(session.peakBac), "est. bac", Ink.magenta)
                }
            }

            HStack(spacing: 8) {
                Chip(text: "\(session.chaosBand.emoji) \(session.chaosBand.label)",
                     tint: Ink.chaos(session.chaosScore))
                Chip(text: "chaos \(session.chaosScore)", tint: Ink.chaos(session.chaosScore))
                if session.venueCount > 0 {
                    Chip(text: "\(session.venueCount) venues", tint: Ink.violet)
                }
            }
        }
        .glassCard(padding: 22)
    }

    private func readout(_ value: String, _ label: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.readout(28))
                .foregroundStyle(tint)
                .glow(tint, radius: 12)
                .contentTransition(.numericText())
            Text(label).eyebrowStyle()
        }
    }

    private var quickAdd: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Log a drink", subtitle: "tap once, it is already in")

            let presets = Array((store.catalog?.presets ?? []).prefix(8))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 9)], spacing: 9) {
                ForEach(presets) { preset in
                    Button {
                        Task {
                            await store.logDrink(
                                NewDrink(
                                    name: preset.name,
                                    category: preset.category,
                                    volumeMl: preset.volumeMl,
                                    abv: preset.abv,
                                    venue: venue.isEmpty ? nil : venue,
                                    price: nil,
                                    rating: nil
                                )
                            )
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Text(emoji(for: preset.category)).font(.system(size: 22))
                            Text(preset.name)
                                .font(.label(11))
                                .foregroundStyle(Ink.chalk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text("\(Fmt.units(preset.units)) u")
                                .font(.body(10))
                                .foregroundStyle(Ink.ghost)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Ink.category(preset.category).opacity(0.14))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Ink.category(preset.category).opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(PressScale())
                }
            }

            HStack(spacing: 9) {
                GhostButton(title: "Something else", systemImage: "slider.horizontal.below.rectangle", tint: Ink.cyan) {
                    showPicker = true
                }
                PhotoPickButton { data in
                    await store.addSessionPhoto(session.id, jpeg: data)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "camera.fill")
                        Text("Photo").font(.label(15))
                    }
                    .foregroundStyle(Ink.blush)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(Ink.blush.opacity(0.3), lineWidth: 1))
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func emoji(for category: String) -> String {
        store.catalog?.categories.first(where: { $0.id == category })?.emoji ?? "\u{1F37A}"
    }

    private var venueField: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Where are you", subtitle: "changing this starts a new stop")
            HStack(spacing: 9) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(Ink.acid)
                TextField("The Fainting Goat", text: $venue)
                    .textFieldStyle(.plain)
                    .font(.body(14))
                    .foregroundStyle(Ink.chalk)
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 12)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))
        }
        .glassCard(padding: 18)
    }

    private var loggedList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Tonight so far", trailing: "\(session.drinkCount)")

            ForEach(session.drinks.reversed()) { drink in
                HStack(spacing: 10) {
                    Text(drink.emoji).font(.system(size: 17))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(drink.name)
                            .font(.label(13))
                            .foregroundStyle(Ink.chalk)
                        Text("\(Fmt.clock(drink.loggedAt))\(drink.venue.map { " · \($0)" } ?? "")")
                            .font(.body(10))
                            .foregroundStyle(Ink.ghost)
                    }
                    Spacer()
                    Text(Fmt.units(drink.units))
                        .font(.readout(14))
                        .foregroundStyle(Ink.tint(drink.tint))
                    Button {
                        Task { await store.unlogDrink(drink.id) }
                    } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(Ink.ghost)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 5)
            }
        }
        .glassCard(padding: 18)
    }

    private var controls: some View {
        VStack(spacing: 10) {
            NeonButton(title: "Finish session", systemImage: "flag.checkered", gradient: Ink.heat) {
                onFinish()
            }
            GhostButton(title: "Discard", systemImage: "trash", tint: Ink.blush) {
                onDiscard()
            }
        }
    }
}

/// Ticking clock since the session started. Its own view so the whole recorder
/// does not re-render every second.
@MainActor
struct ElapsedClock: View {
    var since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = context.date.timeIntervalSince(since)
            Text(formatted(elapsed))
                .font(.system(size: 46, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Ink.chalk)
                .glow(Ink.violet, radius: 14)
        }
    }

    private func formatted(_ interval: TimeInterval) -> String {
        let total = max(Int(interval), 0)
        return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }
}
