import SwiftUI

/// One night in the feed: who, what, the numbers, the squiggle, the cheers.
@MainActor
struct SessionCard: View {
    @Environment(Store.self) private var store

    var session: DrinkSession
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            athleteRow

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 7) {
                    Text(session.vibe).font(.system(size: 17))
                    Text(session.title)
                        .font(.label(18))
                        .foregroundStyle(Ink.chalk)
                        .lineLimit(2)
                }
                if !session.note.isEmpty {
                    Text(session.note)
                        .font(.body(13))
                        .foregroundStyle(Ink.mist)
                        .lineLimit(2)
                }
            }

            if !session.photos.isEmpty {
                PhotoStrip(photos: session.photos, height: 150)
            }

            statStrip

            if !session.bacCurve.isEmpty && !compact {
                BACWave(curve: session.bacCurve, tint: Ink.chaos(session.chaosScore), height: 108)
                    .padding(.top, 2)
            }

            if !session.venueStops.isEmpty {
                crawlStrip
            }

            if !compact {
                Divider().overlay(Ink.hairline)
                reactionRow
            }
        }
        .glassCard()
        .overlay(alignment: .topTrailing) { chaosBadge }
        .padding(.horizontal, 16)
    }

    private var athleteRow: some View {
        HStack(spacing: 10) {
            AvatarBubble(emoji: session.user.avatar, photoUrl: session.user.photoUrl)
            VStack(alignment: .leading, spacing: 1) {
                Text(session.user.displayName)
                    .font(.label(14))
                    .foregroundStyle(Ink.chalk)
                HStack(spacing: 5) {
                    Text(Fmt.dayPart(session.startedAt))
                    Text("·")
                    Text(Fmt.relative(session.startedAt))
                    if !session.city.isEmpty {
                        Text("·")
                        Text(session.city)
                    }
                }
                .font(.body(11))
                .foregroundStyle(Ink.ghost)
            }
            Spacer()
            if session.isLive {
                Chip(text: "LIVE", tint: Ink.acid, filled: true)
            }
        }
    }

    private var statStrip: some View {
        HStack(spacing: 0) {
            StatTile(value: Fmt.units(session.totalUnits), label: "units", tint: Ink.amber)
            StatTile(value: "\(session.drinkCount)", label: "drinks", tint: Ink.cyan)
            StatTile(value: Fmt.duration(session.durationMinutes), label: "moving", tint: Ink.acid)
            StatTile(value: Fmt.bac(session.peakBac), label: "peak bac", tint: Ink.magenta)
        }
    }

    private var crawlStrip: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(session.venueStops, id: \.identity) { stop in
                    HStack(spacing: 5) {
                        Text("\(stop.order)")
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .foregroundStyle(Ink.void)
                            .frame(width: 15, height: 15)
                            .background(Circle().fill(Ink.acid))
                        Text(stop.name)
                            .font(.body(12))
                            .foregroundStyle(Ink.mist)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.white.opacity(0.05)))

                    if stop.order != session.venueStops.count {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Ink.ghost)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var reactionRow: some View {
        HStack(spacing: 10) {
            CheersButton(count: session.cheerCount, active: session.viewerCheered) {
                Task { await store.toggleCheer(session) }
            }

            HStack(spacing: 6) {
                Image(systemName: "bubble.left.fill").font(.system(size: 12))
                Text("\(session.commentCount)").font(.label(14))
            }
            .foregroundStyle(Ink.mist)
            .padding(.horizontal, 13)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(0.05)))
            .overlay(Capsule().strokeBorder(Ink.hairline, lineWidth: 1))

            Spacer()

            if session.totalSpend > 0 {
                Text("\(Fmt.money(session.totalSpend)) spent")
                    .font(.body(11))
                    .foregroundStyle(Ink.ghost)
            }
        }
    }

    private var chaosBadge: some View {
        VStack(spacing: 0) {
            Text(session.chaosBand.emoji).font(.system(size: 15))
            Text("\(session.chaosScore)")
                .font(.readout(15))
                .foregroundStyle(Ink.chaos(session.chaosScore))
        }
        .frame(width: 44, height: 44)
        .background(Circle().fill(Ink.void.opacity(0.7)))
        .overlay(Circle().strokeBorder(Ink.chaos(session.chaosScore).opacity(0.6), lineWidth: 1.4))
        .glow(Ink.chaos(session.chaosScore), radius: 12)
        .padding(12)
    }
}
