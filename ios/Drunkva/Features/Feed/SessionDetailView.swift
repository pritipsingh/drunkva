import SwiftUI

/// The full activity screen: crawl map, drink splits, the BAC curve, the coach's
/// take and the comment thread.
@MainActor
struct SessionDetailView: View {
    @Environment(Store.self) private var store

    var sessionId: String
    var preloaded: DrinkSession?

    @State private var session: DrinkSession?
    @State private var comments: [Comment] = []
    @State private var draft = ""
    @State private var take: CoachTake?
    @State private var loadingTake = false
    @State private var suggestions: [String] = []
    @State private var showHomeSafe = false
    @State private var showShare = false

    var body: some View {
        ScrollView {
            if let session {
                VStack(alignment: .leading, spacing: 18) {
                    hero(session)
                    photosBlock(session)
                    coachBlock(session)
                    if !session.venueStops.isEmpty { crawlBlock(session) }
                    splitsBlock(session)
                    if !session.bacCurve.isEmpty { curveBlock(session) }
                    cheersBlock(session)
                    commentsBlock(session)
                    Color.clear.frame(height: 120)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            } else {
                SkeletonCard().padding(.top, 40)
            }
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(intensity: 0.28))
        .navigationTitle("")
        .sheet(isPresented: $showHomeSafe) {
            HomeSafeSheet(sessionId: sessionId).environment(store).phoneSheet()
        }
        .sheet(isPresented: $showShare) {
            if let session {
                ShareSheetView(session: session).environment(store).phoneSheet()
            }
        }
        .task {
            session = preloaded
            await reload()
        }
    }

    private func reload() async {
        comments = await store.comments(sessionId)
        if let fresh = store.feed.first(where: { $0.id == sessionId }) {
            session = fresh
        }
        if session == nil { session = preloaded }
    }

    // MARK: - Blocks

    private func hero(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 11) {
                AvatarBubble(emoji: session.user.avatar, size: 46, photoUrl: session.user.photoUrl)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.user.displayName)
                        .font(.label(15))
                        .foregroundStyle(Ink.chalk)
                    Text("\(Fmt.dayPart(session.startedAt)) · \(Fmt.relative(session.startedAt))")
                        .font(.body(11))
                        .foregroundStyle(Ink.ghost)
                }
                Spacer()
                if session.isLive { Chip(text: "LIVE", tint: Ink.acid, filled: true) }
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(session.vibe) \(session.title)")
                        .font(.readout(24))
                        .foregroundStyle(Ink.chalk)
                    if !session.note.isEmpty {
                        Text(session.note)
                            .font(.body(13))
                            .foregroundStyle(Ink.mist)
                    }
                }
                Spacer(minLength: 0)
                ChaosDial(score: session.chaosScore, band: session.chaosBand, size: 104)
            }

            HStack(spacing: 0) {
                StatTile(value: Fmt.units(session.totalUnits), label: "units", tint: Ink.amber)
                StatTile(value: Fmt.duration(session.durationMinutes), label: "elapsed", tint: Ink.acid)
                StatTile(value: "\(session.venueCount)", label: "venues", tint: Ink.cyan)
                StatTile(value: Fmt.bac(session.peakBac), label: "peak bac", tint: Ink.magenta)
            }

            HStack(spacing: 8) {
                Chip(text: "\(Fmt.units(session.paceUnitsPerHour))/hr pace", tint: Ink.violet)
                if session.totalSpend > 0 {
                    Chip(text: "\(Fmt.money(session.totalSpend)) spent", tint: Ink.blush)
                }
                if let rating = session.avgRating {
                    Chip(text: "\(String(format: "%.1f", rating)) avg", tint: Ink.amber)
                }
            }

            HStack(spacing: 10) {
                NeonButton(title: "Share", systemImage: "square.and.arrow.up") {
                    showShare = true
                }
                GhostButton(title: "Get home safe", systemImage: "figure.walk.motion", tint: Ink.cyan) {
                    showHomeSafe = true
                }
            }
        }
        .glassCard(padding: 20)
    }

    @ViewBuilder
    private func photosBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(
                    title: "Photos",
                    subtitle: session.photos.isEmpty ? "nothing yet" : "\(session.photos.count) from the night"
                )
                Spacer()
                PhotoPickButton { data in
                    await store.addSessionPhoto(session.id, jpeg: data)
                    await refreshFromStore()
                } label: {
                    Chip(text: "Add", tint: Ink.acid, filled: true)
                }
            }

            if !session.photos.isEmpty {
                PhotoStrip(photos: session.photos) { photo in
                    Task {
                        await store.removeSessionPhoto(session.id, photoId: photo.id)
                        await refreshFromStore()
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    /// The store holds the updated session after a photo change; pull it back in.
    private func refreshFromStore() async {
        if let fresh = store.feed.first(where: { $0.id == sessionId }) {
            session = fresh
        }
    }

    private func coachBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Coach's take", subtitle: "post-session analysis")

            if let take {
                VStack(alignment: .leading, spacing: 10) {
                    Text(take.headline)
                        .font(.readout(20))
                        .foregroundStyle(Ink.sweep)
                        .glow(Ink.cyan, radius: 12)

                    Text(take.verdict)
                        .font(.body(14))
                        .foregroundStyle(Ink.chalk)

                    coachRow(icon: "sparkles", tint: Ink.amber, text: take.highlight)
                    coachRow(icon: "arrow.turn.up.right", tint: Ink.acid, text: take.nudge)
                    coachRow(icon: "sunrise.fill", tint: Ink.blush, text: take.tomorrow)

                    if take.offline == true {
                        Text("Offline take. Set OPENAI_API_KEY on the backend for the real thing.")
                            .font(.body(11))
                            .foregroundStyle(Ink.ghost)
                    }
                }
            } else if loadingTake {
                HStack(spacing: 10) {
                    ProgressView().tint(Ink.acid)
                    Text("Reading the damage")
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
            } else {
                NeonButton(title: "Analyse this night", systemImage: "brain.head.profile") {
                    Task {
                        loadingTake = true
                        take = await store.coachTake(session.id)
                        loadingTake = false
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func coachRow(icon: String, tint: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(text)
                .font(.body(13))
                .foregroundStyle(Ink.mist)
        }
    }

    private func crawlBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "The crawl",
                subtitle: "\(session.venueCount) stops",
                trailing: session.city
            )

            CrawlMap(stops: session.venueStops)
                .frame(height: 190)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Ink.hairline, lineWidth: 1)
                )

            VStack(spacing: 0) {
                ForEach(session.venueStops, id: \.identity) { stop in
                    HStack(spacing: 11) {
                        Text("\(stop.order)")
                            .font(.system(size: 11, weight: .black, design: .rounded))
                            .foregroundStyle(Ink.void)
                            .frame(width: 21, height: 21)
                            .background(Circle().fill(Ink.acid))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(stop.name)
                                .font(.label(14))
                                .foregroundStyle(Ink.chalk)
                            Text(stop.kind)
                                .font(.body(11))
                                .foregroundStyle(Ink.ghost)
                        }
                        Spacer()
                        Text("\(stop.pours) \(stop.pours == 1 ? "pour" : "pours")")
                            .font(.body(11))
                            .foregroundStyle(Ink.mist)
                        Text(Fmt.clock(stop.arrivedAt))
                            .font(.label(12))
                            .foregroundStyle(Ink.cyan)
                    }
                    .padding(.vertical, 9)

                    if stop.order != session.venueStops.count {
                        Divider().overlay(Ink.hairline)
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func splitsBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Splits", subtitle: "every pour, in order")

            VStack(spacing: 0) {
                ForEach(Array(session.drinks.enumerated()), id: \.element.id) { index, drink in
                    HStack(spacing: 11) {
                        Text(drink.emoji).font(.system(size: 20))

                        VStack(alignment: .leading, spacing: 1) {
                            Text(drink.name)
                                .font(.label(14))
                                .foregroundStyle(Ink.chalk)
                            HStack(spacing: 5) {
                                Text("\(Int(drink.volumeMl))ml")
                                Text("·")
                                Text("\(Fmt.units(drink.abv))%")
                                if let venue = drink.venue {
                                    Text("·")
                                    Text(venue).lineLimit(1)
                                }
                            }
                            .font(.body(11))
                            .foregroundStyle(Ink.ghost)
                        }

                        Spacer(minLength: 4)

                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Fmt.units(drink.units))
                                .font(.readout(15))
                                .foregroundStyle(Ink.tint(drink.tint))
                            Text(Fmt.clock(drink.loggedAt))
                                .font(.body(10))
                                .foregroundStyle(Ink.ghost)
                        }
                    }
                    .padding(.vertical, 9)

                    if index != session.drinks.count - 1 {
                        Divider().overlay(Ink.hairline)
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func curveBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "Blood alcohol",
                subtitle: "Widmark estimate, entertainment only",
                trailing: "peak \(Fmt.bac(session.peakBac))"
            )
            BACWave(curve: session.bacCurve, tint: Ink.chaos(session.chaosScore), height: 150)
            Text("Never use this to decide whether you can drive.")
                .font(.body(11))
                .foregroundStyle(Ink.ghost)
        }
        .glassCard(padding: 18)
    }

    private func cheersBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: "Cheers", subtitle: "\(session.cheerCount) received")
                Spacer()
                CheersButton(count: session.cheerCount, active: session.viewerCheered) {
                    Task { await store.toggleCheer(session) }
                }
            }
            if session.cheers.isEmpty {
                Text("Nobody yet. Brutal.")
                    .font(.body(12))
                    .foregroundStyle(Ink.ghost)
            } else {
                FlowRow(spacing: 6) {
                    ForEach(session.cheers, id: \.handle) { fan in
                        HStack(spacing: 5) {
                            Text(fan.avatar).font(.system(size: 13))
                            Text(fan.displayName)
                                .font(.body(12))
                                .foregroundStyle(Ink.mist)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(Color.white.opacity(0.05)))
                    }
                }
            }
        }
        .glassCard(padding: 18)
    }

    private func commentsBlock(_ session: DrinkSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Comments", subtitle: "\(comments.count) so far")

            ForEach(comments) { comment in
                HStack(alignment: .top, spacing: 10) {
                    AvatarBubble(emoji: comment.avatar, size: 30, ringed: false)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(comment.displayName)
                                .font(.label(12))
                                .foregroundStyle(Ink.chalk)
                            Text(Fmt.relative(comment.createdAt))
                                .font(.body(10))
                                .foregroundStyle(Ink.ghost)
                        }
                        Text(comment.body)
                            .font(.body(13))
                            .foregroundStyle(Ink.mist)
                    }
                    Spacer(minLength: 0)
                }
            }

            if !suggestions.isEmpty {
                FlowRow(spacing: 6) {
                    ForEach(suggestions, id: \.self) { line in
                        Button {
                            draft = line
                            Haptics.tap()
                        } label: {
                            Chip(text: line, tint: Ink.violet)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                TextField("say something unhelpful", text: $draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.body(13))
                    .foregroundStyle(Ink.chalk)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.white.opacity(0.06)))
                    .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))

                Button {
                    Task {
                        suggestions = await store.banter(session.id)
                    }
                } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.violet)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Ink.violet.opacity(0.14)))
                }
                .buttonStyle(.plain)

                Button {
                    let body = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !body.isEmpty else { return }
                    draft = ""
                    suggestions = []
                    Task { comments = await store.postComment(session.id, body: body) }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Ink.void)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Ink.sweep))
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard(padding: 18)
    }
}

/// The "you are not driving" sheet. The single screen in here playing it straight.
@MainActor
struct HomeSafeSheet: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var sessionId: String

    @State private var info: HomeSafe?

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.2, speed: 0.4)

            VStack(alignment: .leading, spacing: 20) {
                Text("Get home safe")
                    .font(.readout(28))
                    .foregroundStyle(Ink.chalk)

                if let info {
                    HStack(spacing: 0) {
                        StatTile(value: Fmt.bac(info.estimatedBac), label: "est. bac", tint: Ink.magenta)
                        StatTile(
                            value: "\(String(format: "%.1f", info.hoursToZero))h",
                            label: "to zero",
                            tint: Ink.cyan
                        )
                    }
                    .glassCard(padding: 16)

                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(info.advice, id: \.self) { line in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Ink.acid)
                                Text(line)
                                    .font(.body(14))
                                    .foregroundStyle(Ink.chalk)
                            }
                        }
                    }
                    .glassCard(padding: 18)

                    Text(info.safetyNote)
                        .font(.body(12))
                        .foregroundStyle(Ink.ghost)
                } else {
                    ProgressView().tint(Ink.acid)
                }

                Spacer()

                NeonButton(title: "Got it", systemImage: nil) { dismiss() }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.clear)
        .task { info = await store.homeSafe(sessionId) }
    }
}
