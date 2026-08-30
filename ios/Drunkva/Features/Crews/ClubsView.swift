import SwiftUI

/// Crews and challenges: Strava's clubs and monthly goals, with worse goals.
@MainActor
struct ClubsView: View {
    @Environment(Store.self) private var store

    @State private var mode = "crews"

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header

                    NeonPicker(
                        options: [("crews", "Crews"), ("challenges", "Challenges"), ("people", "People")],
                        selection: $mode
                    )
                    .padding(.horizontal, 16)

                    switch mode {
                    case "challenges": challengeList
                    case "people": peopleList
                    default: crewList
                    }

                    Color.clear.frame(height: 120)
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            .refreshable { await loadAll() }
            .navigationDestination(for: Challenge.self) { challenge in
                ChallengeDetailView(challenge: challenge)
            }
            .task { await loadAll() }
        }
    }

    private func loadAll() async {
        await store.loadCrews()
        await store.loadChallenges()
        await store.loadAthletes()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: -2) {
            NeonTitle(text: "CLUBS", size: 30)
            Text("your people, and the things you promised them")
                .font(.body(11))
                .foregroundStyle(Ink.ghost)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    // MARK: - Crews

    private var crewList: some View {
        VStack(spacing: 14) {
            if store.crews.isEmpty {
                EmptyState(
                    emoji: "\u{1F465}",
                    title: "No crews",
                    message: "Crews are shared leaderboards. Start one on the backend or join a seeded one."
                )
            }
            ForEach(store.crews) { crew in
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Text(crew.emoji).font(.system(size: 26))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(crew.name)
                                .font(.label(16))
                                .foregroundStyle(Ink.chalk)
                            Text(crew.description)
                                .font(.body(11))
                                .foregroundStyle(Ink.ghost)
                                .lineLimit(2)
                        }
                        Spacer()
                        Button {
                            Task { await store.toggleCrew(crew) }
                        } label: {
                            Chip(
                                text: (crew.joined ?? false) ? "Joined" : "Join",
                                tint: (crew.joined ?? false) ? Ink.acid : Ink.cyan,
                                filled: crew.joined ?? false
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: -8) {
                        ForEach(crew.members.prefix(6), id: \.handle) { member in
                            AvatarBubble(emoji: member.avatar, size: 28, ringed: false)
                        }
                        if crew.memberCount > 6 {
                            Text("+\(crew.memberCount - 6)")
                                .font(.body(11))
                                .foregroundStyle(Ink.ghost)
                                .padding(.leading, 14)
                        }
                        Spacer()
                    }

                    if !crew.leaderboard.isEmpty {
                        Divider().overlay(Ink.hairline)
                        VStack(spacing: 7) {
                            ForEach(Array(crew.leaderboard.prefix(3).enumerated()), id: \.element.id) { index, row in
                                HStack(spacing: 10) {
                                    Text("\(index + 1)")
                                        .font(.readout(13))
                                        .foregroundStyle(index == 0 ? Ink.amber : Ink.ghost)
                                        .frame(width: 16)
                                    Text(row.avatar).font(.system(size: 14))
                                    Text(row.displayName)
                                        .font(.body(12))
                                        .foregroundStyle(Ink.mist)
                                    Spacer()
                                    Text("\(Fmt.units(row.units)) u")
                                        .font(.label(12))
                                        .foregroundStyle(Ink.acid)
                                }
                            }
                        }
                        Text("This month").eyebrowStyle()
                    }
                }
                .glassCard(padding: 16)
                .padding(.horizontal, 16)
            }
        }
    }

    // MARK: - Challenges

    private var challengeList: some View {
        VStack(spacing: 14) {
            ForEach(store.challenges) { challenge in
                NavigationLink(value: challenge) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            ProgressRing(
                                progress: challenge.progress,
                                tint: challenge.complete ? Ink.acid : Ink.magenta,
                                size: 54,
                                lineWidth: 6,
                                label: challenge.emoji
                            )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(challenge.name)
                                    .font(.label(16))
                                    .foregroundStyle(Ink.chalk)
                                Text(challenge.description)
                                    .font(.body(11))
                                    .foregroundStyle(Ink.ghost)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }

                        HStack(spacing: 8) {
                            Chip(
                                text: "\(Fmt.units(challenge.value)) / \(Fmt.units(challenge.target))",
                                tint: challenge.complete ? Ink.acid : Ink.amber
                            )
                            Chip(text: "\(challenge.participants) in", tint: Ink.violet)
                            Chip(text: "\(challenge.periodDays)d", tint: Ink.cyan)
                            Spacer()
                            Button {
                                Task { await store.toggleChallenge(challenge) }
                            } label: {
                                Chip(
                                    text: challenge.joined ? "Joined" : "Join",
                                    tint: challenge.joined ? Ink.acid : Ink.cyan,
                                    filled: challenge.joined
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .glassCard(padding: 16)
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - People

    private var peopleList: some View {
        VStack(spacing: 10) {
            ForEach(store.athletes) { athlete in
                HStack(spacing: 12) {
                    AvatarBubble(emoji: athlete.avatar, size: 42, photoUrl: athlete.photoUrl)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(athlete.displayName)
                            .font(.label(14))
                            .foregroundStyle(Ink.chalk)
                        Text(athlete.bio.isEmpty ? "@\(athlete.handle)" : athlete.bio)
                            .font(.body(11))
                            .foregroundStyle(Ink.ghost)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button {
                        Task {
                            await store.toggleFollow(athlete.handle, currently: athlete.following ?? false)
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
                .glassCard(padding: 14)
                .padding(.horizontal, 16)
            }
        }
    }
}

/// One challenge, with its standings.
@MainActor
struct ChallengeDetailView: View {
    @Environment(Store.self) private var store

    var challenge: Challenge

    @State private var board: [ChallengeStanding] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 14) {
                    ProgressRing(
                        progress: challenge.progress,
                        tint: challenge.complete ? Ink.acid : Ink.magenta,
                        size: 120,
                        lineWidth: 11,
                        label: challenge.emoji
                    )
                    Text(challenge.name)
                        .font(.readout(24))
                        .foregroundStyle(Ink.chalk)
                    Text(challenge.description)
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 0) {
                        StatTile(value: Fmt.units(challenge.value), label: "you", tint: Ink.acid)
                        StatTile(value: Fmt.units(challenge.target), label: "target", tint: Ink.amber)
                        StatTile(value: "\(challenge.participants)", label: "entered", tint: Ink.violet)
                    }
                }
                .glassCard(padding: 20)
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Standings")
                    ForEach(Array(board.enumerated()), id: \.element.id) { index, row in
                        HStack(spacing: 11) {
                            Text("\(index + 1)")
                                .font(.readout(14))
                                .foregroundStyle(index == 0 ? Ink.amber : Ink.ghost)
                                .frame(width: 20)
                            AvatarBubble(emoji: row.avatar, size: 30, ringed: index == 0)
                            Text(row.displayName)
                                .font(.body(13))
                                .foregroundStyle(Ink.mist)
                            Spacer()
                            ProgressRing(progress: row.progress, tint: Ink.cyan, size: 26, lineWidth: 3)
                            Text(Fmt.units(row.value))
                                .font(.label(13))
                                .foregroundStyle(Ink.acid)
                                .frame(width: 38, alignment: .trailing)
                        }
                    }
                    if board.isEmpty {
                        Text("Nobody has entered yet.")
                            .font(.body(12))
                            .foregroundStyle(Ink.ghost)
                    }
                }
                .glassCard(padding: 18)
                .padding(.horizontal, 16)

                Color.clear.frame(height: 120)
            }
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
        .background(AuroraBackground(intensity: 0.25))
        .navigationTitle("")
        .task { board = await store.challengeBoard(challenge.id) }
    }
}
