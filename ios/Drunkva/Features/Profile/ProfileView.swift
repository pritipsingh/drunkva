import SwiftUI

/// The athlete page: totals, training load, personal rounds, badges, history.
@MainActor
struct ProfileView: View {
    @Environment(Store.self) private var store

    var handle: String
    @Binding var showSettings: Bool

    @State private var athlete: Athlete?
    @State private var sessions: [DrinkSession] = []
    @State private var period = "week"
    @State private var showAllBadges = false

    private var isMe: Bool { handle == store.handle }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let athlete {
                        identityCard(athlete)
                        if let stats = athlete.stats {
                            periodCard(stats)
                            loadCard(stats)
                            recordsCard(stats)
                            tasteCard(stats)
                        }
                        badgesCard(athlete)
                        historyCard
                    } else {
                        SkeletonCard().padding(.top, 30)
                    }
                    Color.clear.frame(height: 120)
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            .refreshable { await load() }
            .navigationDestination(for: DrinkSession.self) { session in
                SessionDetailView(sessionId: session.id, preloaded: session)
            }
            .sheet(isPresented: $showAllBadges) {
                if let badges = athlete?.badges {
                    BadgesView(badges: badges).phoneSheet()
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        athlete = await store.athlete(handle)
        sessions = await store.sessions(of: handle)
    }

    // MARK: - Cards

    private func identityCard(_ athlete: Athlete) -> some View {
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                Spacer()
                if isMe {
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                            .font(.system(size: 15))
                            .foregroundStyle(Ink.mist)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.white.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(height: isMe ? 34 : 0)

            AvatarBubble(emoji: athlete.avatar, size: 84, photoUrl: athlete.photoUrl)

            VStack(spacing: 3) {
                Text(athlete.displayName)
                    .font(.readout(24))
                    .foregroundStyle(Ink.chalk)
                Text("@\(athlete.handle)\(athlete.city.isEmpty ? "" : " · \(athlete.city)")")
                    .font(.body(12))
                    .foregroundStyle(Ink.ghost)
                if !athlete.bio.isEmpty {
                    Text(athlete.bio)
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
            }

            if let stats = athlete.stats {
                HStack(spacing: 0) {
                    StatTile(value: "\(stats.sessions)", label: "sessions", tint: Ink.cyan)
                    StatTile(value: Fmt.units(stats.totalUnits), label: "units", tint: Ink.amber)
                    StatTile(value: "\(stats.weekStreak)", label: "wk streak", tint: Ink.acid, emoji: "\u{1F525}")
                    StatTile(value: "\(stats.cheersReceived)", label: "cheers", tint: Ink.magenta)
                }
                HStack(spacing: 18) {
                    Text("\(stats.followers) followers")
                    Text("\(stats.following) following")
                }
                .font(.body(12))
                .foregroundStyle(Ink.ghost)
            }

            if !isMe {
                Button {
                    Task {
                        await store.toggleFollow(handle, currently: athlete.following ?? false)
                        athlete_reload()
                    }
                } label: {
                    Chip(
                        text: (athlete.following ?? false) ? "Following" : "Follow",
                        tint: (athlete.following ?? false) ? Ink.acid : Ink.cyan,
                        filled: athlete.following ?? false
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .glassCard(padding: 20)
        .padding(.horizontal, 16)
    }

    private func athlete_reload() {
        Task { athlete = await store.athlete(handle) }
    }

    private func periodCard(_ stats: Stats) -> some View {
        let summary: PeriodSummary = {
            switch period {
            case "month": return stats.month
            case "year": return stats.year
            default: return stats.week
            }
        }()

        return VStack(spacing: 14) {
            NeonPicker(
                options: [("week", "Week"), ("month", "Month"), ("year", "Year")],
                selection: $period
            )
            HStack(spacing: 0) {
                StatTile(value: "\(summary.sessions)", label: "sessions", tint: Ink.cyan)
                StatTile(value: Fmt.units(summary.units), label: "units", tint: Ink.amber)
                StatTile(value: "\(summary.venues)", label: "venues", tint: Ink.violet)
                StatTile(value: "\(Int(summary.avgChaos))", label: "avg chaos", tint: Ink.magenta)
            }
            if summary.spend > 0 {
                HStack {
                    Text("Spent")
                        .font(.body(12))
                        .foregroundStyle(Ink.ghost)
                    Spacer()
                    Text(Fmt.money(summary.spend))
                        .font(.label(14))
                        .foregroundStyle(Ink.blush)
                }
            }
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }

    private func loadCard(_ stats: Stats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Training load",
                subtitle: "units per week, last twelve",
                trailing: "\(stats.weekStreak) wk streak"
            )
            WeekBars(weeks: stats.weekGrid)
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }

    private func recordsCard(_ stats: Stats) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Personal rounds", subtitle: "your records, such as they are")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 9)], spacing: 9) {
                ForEach(stats.records) { record in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(record.emoji).font(.system(size: 17))
                        Text(record.value)
                            .font(.readout(16))
                            .foregroundStyle(Ink.acid)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(record.label).eyebrowStyle()
                        Text(record.sessionTitle)
                            .font(.body(10))
                            .foregroundStyle(Ink.ghost)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.05))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Ink.hairline, lineWidth: 1)
                    )
                }
            }
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }

    private func tasteCard(_ stats: Stats) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "What you actually drink")
            CategoryBar(breakdown: stats.byCategory)

            if !stats.topVenues.isEmpty {
                Divider().overlay(Ink.hairline)
                SectionHeader(title: "Locals", subtitle: "where it keeps happening")
                VStack(spacing: 7) {
                    ForEach(stats.topVenues) { venue in
                        HStack {
                            Text(venue.name)
                                .font(.body(13))
                                .foregroundStyle(Ink.mist)
                            Spacer()
                            Text("\(venue.pours)")
                                .font(.label(13))
                                .foregroundStyle(Ink.amber)
                        }
                    }
                }
            }
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }

    private func badgesCard(_ athlete: Athlete) -> some View {
        let badges = athlete.badges ?? []
        let earned = badges.filter(\.earned)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionHeader(title: "Trophies", subtitle: "\(earned.count) of \(badges.count)")
                Spacer()
                Button { showAllBadges = true } label: {
                    Chip(text: "All", tint: Ink.cyan)
                }
                .buttonStyle(.plain)
            }

            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(badges.sorted(by: { ($0.earned ? 1 : 0, $0.progress) > ($1.earned ? 1 : 0, $1.progress) })) { badge in
                        VStack(spacing: 5) {
                            ZStack {
                                Circle()
                                    .fill(badge.earned ? Ink.amber.opacity(0.18) : Color.white.opacity(0.04))
                                    .frame(width: 54, height: 54)
                                Text(badge.emoji)
                                    .font(.system(size: 24))
                                    .grayscale(badge.earned ? 0 : 1)
                                    .opacity(badge.earned ? 1 : 0.4)
                                if !badge.earned {
                                    ProgressRing(progress: badge.progress, tint: Ink.violet, size: 54, lineWidth: 3)
                                }
                            }
                            Text(badge.name)
                                .font(.body(10))
                                .foregroundStyle(badge.earned ? Ink.chalk : Ink.ghost)
                                .lineLimit(1)
                        }
                        .frame(width: 68)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "History", subtitle: "\(sessions.count) sessions")

            ForEach(sessions.prefix(20)) { session in
                NavigationLink(value: session) {
                    HStack(spacing: 11) {
                        Text(session.vibe).font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(session.title)
                                .font(.label(13))
                                .foregroundStyle(Ink.chalk)
                                .lineLimit(1)
                            Text("\(Fmt.relative(session.startedAt)) · \(Fmt.duration(session.durationMinutes))")
                                .font(.body(10))
                                .foregroundStyle(Ink.ghost)
                        }
                        Spacer()
                        Text(Fmt.units(session.totalUnits))
                            .font(.readout(15))
                            .foregroundStyle(Ink.amber)
                        Text("\(session.chaosScore)")
                            .font(.label(11))
                            .foregroundStyle(Ink.chaos(session.chaosScore))
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Ink.chaos(session.chaosScore).opacity(0.15)))
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }

            if sessions.isEmpty {
                Text("No sessions logged yet.")
                    .font(.body(12))
                    .foregroundStyle(Ink.ghost)
            }
        }
        .glassCard(padding: 18)
        .padding(.horizontal, 16)
    }
}

/// The full trophy cabinet.
@MainActor
struct BadgesView: View {
    @Environment(\.dismiss) private var dismiss

    var badges: [Badge]

    var body: some View {
        ZStack {
            AuroraBackground(intensity: 0.3)

            ScrollView {
                VStack(spacing: 14) {
                    Capsule().fill(Ink.hairline).frame(width: 40, height: 4).padding(.top, 10)
                    NeonTitle(text: "TROPHIES", size: 30)

                    ForEach(badges) { badge in
                        HStack(spacing: 14) {
                            ZStack {
                                Circle()
                                    .fill(badge.earned ? Ink.amber.opacity(0.18) : Color.white.opacity(0.04))
                                    .frame(width: 52, height: 52)
                                Text(badge.emoji)
                                    .font(.system(size: 24))
                                    .grayscale(badge.earned ? 0 : 1)
                                    .opacity(badge.earned ? 1 : 0.45)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text(badge.name)
                                    .font(.label(15))
                                    .foregroundStyle(badge.earned ? Ink.chalk : Ink.mist)
                                Text(badge.description)
                                    .font(.body(11))
                                    .foregroundStyle(Ink.ghost)
                                if !badge.earned {
                                    ProgressView(value: badge.progress)
                                        .tint(Ink.violet)
                                        .frame(height: 3)
                                    Text("\(Fmt.units(badge.value)) of \(Fmt.units(badge.target))")
                                        .font(.body(10))
                                        .foregroundStyle(Ink.ghost)
                                }
                            }

                            Spacer(minLength: 0)

                            if badge.earned {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundStyle(Ink.acid)
                                    .glow(Ink.acid, radius: 10)
                            }
                        }
                        .glassCard(padding: 15)
                    }

                    GhostButton(title: "Close", systemImage: nil) { dismiss() }
                    Color.clear.frame(height: 20)
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .preferredColorScheme(.dark)
    }
}
