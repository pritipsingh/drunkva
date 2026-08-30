import SwiftUI

/// Segments and leaderboards. A venue is a segment; the board is who has put the
/// most through it.
@MainActor
struct ExploreView: View {
    @Environment(Store.self) private var store

    @State private var mode = "venues"

    var body: some View {
        @Bindable var store = store

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header

                    NeonPicker(
                        options: [("venues", "Segments"), ("board", "Leaderboard")],
                        selection: $mode
                    )
                    .padding(.horizontal, 16)

                    if mode == "venues" {
                        venuesList
                    } else {
                        boardControls
                        boardList
                    }

                    Color.clear.frame(height: 120)
                }
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                await store.loadVenues()
                await store.loadBoard()
            }
            .navigationDestination(for: Venue.self) { venue in
                VenueDetailView(venue: venue)
            }
            .task {
                if store.venues.isEmpty { await store.loadVenues() }
                if store.board.isEmpty { await store.loadBoard() }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: -2) {
            NeonTitle(text: "EXPLORE", size: 30)
            Text("segments, course records, and who is beating you")
                .font(.body(11))
                .foregroundStyle(Ink.ghost)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
    }

    private var venuesList: some View {
        VStack(spacing: 12) {
            if store.venues.isEmpty {
                EmptyState(
                    emoji: "\u{1F5FA}",
                    title: "No segments yet",
                    message: "Log a drink with a venue name and it shows up here."
                )
            }
            ForEach(store.venues) { venue in
                NavigationLink(value: venue) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Ink.violet.opacity(0.18))
                                .frame(width: 46, height: 46)
                            Image(systemName: icon(for: venue.kind))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(Ink.violet)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(venue.name)
                                .font(.label(15))
                                .foregroundStyle(Ink.chalk)
                            Text("\(venue.kind)\(venue.city.isEmpty ? "" : " · \(venue.city)")")
                                .font(.body(11))
                                .foregroundStyle(Ink.ghost)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 1) {
                            Text("\(venue.pours ?? 0)")
                                .font(.readout(17))
                                .foregroundStyle(Ink.amber)
                            Text("pours").eyebrowStyle()
                        }
                    }
                    .glassCard(padding: 14)
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func icon(for kind: String) -> String {
        switch kind {
        case "club": return "music.note.house.fill"
        case "wine bar": return "wineglass.fill"
        case "cocktail bar": return "waterbottle.fill"
        case "cafe": return "cup.and.saucer.fill"
        default: return "building.2.fill"
        }
    }

    private var boardControls: some View {
        @Bindable var store = store

        return VStack(spacing: 10) {
            NeonPicker(
                options: [("units", "Units"), ("sessions", "Sessions"), ("venues", "Venues"), ("chaos", "Chaos")],
                selection: $store.boardMetric
            )
            NeonPicker(
                options: [(7, "Week"), (30, "Month"), (365, "Year")],
                selection: $store.boardPeriod
            )
        }
        .padding(.horizontal, 16)
    }

    private var boardList: some View {
        VStack(spacing: 8) {
            if store.board.isEmpty {
                EmptyState(
                    emoji: "\u{1F3C6}",
                    title: "Empty board",
                    message: "Nobody has logged anything in this window."
                )
            }
            ForEach(store.board) { row in
                NavigationLink(value: row.handle) {
                    HStack(spacing: 12) {
                        Text("\(row.rank)")
                            .font(.readout(17))
                            .foregroundStyle(medalColor(row.rank))
                            .frame(width: 30)

                        AvatarBubble(emoji: row.avatar, size: 36, ringed: row.rank <= 3)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.displayName)
                                .font(.label(14))
                                .foregroundStyle(Ink.chalk)
                            Text("\(row.sessions) sessions\(row.city.isEmpty ? "" : " · \(row.city)")")
                                .font(.body(11))
                                .foregroundStyle(Ink.ghost)
                        }

                        Spacer()

                        Text(Fmt.units(row.value))
                            .font(.readout(19))
                            .foregroundStyle(Ink.acid)
                            .glow(Ink.acid, radius: 8)
                    }
                    .glassCard(padding: 13)
                    .padding(.horizontal, 16)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func medalColor(_ rank: Int) -> Color {
        switch rank {
        case 1: return Ink.amber
        case 2: return Ink.cyan
        case 3: return Ink.blush
        default: return Ink.ghost
        }
    }
}

/// One venue, with its course record board.
@MainActor
struct VenueDetailView: View {
    @Environment(Store.self) private var store

    var venue: Venue

    @State private var detail: Venue?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(venue.name)
                        .font(.readout(26))
                        .foregroundStyle(Ink.chalk)
                    HStack(spacing: 8) {
                        Chip(text: venue.kind, tint: Ink.violet)
                        if !venue.city.isEmpty { Chip(text: venue.city, tint: Ink.cyan) }
                    }
                    HStack(spacing: 0) {
                        StatTile(value: "\(detail?.pours ?? venue.pours ?? 0)", label: "pours", tint: Ink.amber)
                        StatTile(value: "\(detail?.visitors ?? venue.visitors ?? 0)", label: "regulars", tint: Ink.cyan)
                    }
                }
                .glassCard(padding: 18)
                .padding(.horizontal, 16)

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Course record", subtitle: "most units put through this place")

                    ForEach(Array((detail?.leaderboard ?? []).enumerated()), id: \.element.id) { index, row in
                        HStack(spacing: 11) {
                            Text("\(index + 1)")
                                .font(.readout(15))
                                .foregroundStyle(index == 0 ? Ink.amber : Ink.ghost)
                                .frame(width: 22)
                            AvatarBubble(emoji: row.avatar, size: 32, ringed: index == 0)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(row.displayName)
                                    .font(.label(13))
                                    .foregroundStyle(Ink.chalk)
                                Text("\(row.visits) visits · \(row.pours) pours")
                                    .font(.body(10))
                                    .foregroundStyle(Ink.ghost)
                            }
                            Spacer()
                            Text(Fmt.units(row.units))
                                .font(.readout(16))
                                .foregroundStyle(Ink.acid)
                        }
                        .padding(.vertical, 5)
                    }

                    if (detail?.leaderboard ?? []).isEmpty {
                        Text("Nobody has logged anything here yet.")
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
        .task { detail = await store.venue(venue.id) }
    }
}
