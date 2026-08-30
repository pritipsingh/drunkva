import Foundation

// The wire format is snake_case; JSONDecoder is configured with
// .convertFromSnakeCase in APIClient, so property names stay Swift-ish here.

// MARK: - People

struct Athlete: Codable, Identifiable, Hashable {
    var id: String
    var handle: String
    var displayName: String
    var avatar: String
    var bio: String
    var city: String
    var bodyWeightKg: Double
    var sex: String
    var following: Bool?
    var isMe: Bool?
    var photoUrl: String?
    var stats: Stats?
    var badges: [Badge]?
}

struct AthleteStub: Codable, Hashable {
    var handle: String
    var displayName: String
    var avatar: String
    var city: String?
    /// Server-relative path to an uploaded face, when there is one. The emoji in
    /// `avatar` stays as the fallback.
    var photoUrl: String?
}

// MARK: - Sessions

struct Drink: Codable, Identifiable, Hashable {
    var id: String
    var sessionId: String
    var name: String
    var category: String
    var emoji: String
    var tint: String
    var volumeMl: Double
    var abv: Double
    var units: Double
    var grams: Double
    var venue: String?
    var venueId: String?
    var price: Double?
    var rating: Int?
    var loggedAt: Date
}

struct VenueStop: Codable, Identifiable, Hashable {
    var order: Int
    var id: String?
    var name: String
    var kind: String
    var lat: Double?
    var lng: Double?
    var arrivedAt: Date
    var pours: Int

    var identity: String { id ?? name }
}

/// A picture from the night, hung off a session.
struct SessionPhoto: Codable, Identifiable, Hashable {
    var id: String
    var sessionId: String
    var filename: String
    var url: String
    var width: Int
    var height: Int
    var caption: String
    var createdAt: Date

    var aspectRatio: Double {
        height > 0 ? Double(width) / Double(height) : 1
    }
}

struct ChaosBand: Codable, Hashable {
    var label: String
    var emoji: String
}

struct BACPoint: Codable, Hashable {
    var minute: Double
    var bac: Double
}

struct Comment: Codable, Identifiable, Hashable {
    var id: String
    var body: String
    var createdAt: Date
    var handle: String
    var displayName: String
    var avatar: String
}

struct DrinkSession: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var note: String
    var vibe: String
    var startedAt: Date
    var endedAt: Date?
    var isLive: Bool
    var city: String
    var visibility: String
    var coachTake: String?
    var user: AthleteStub
    var photos: [SessionPhoto]
    var drinks: [Drink]
    var drinkCount: Int
    var alcoholicCount: Int
    var totalUnits: Double
    var totalVolumeMl: Double
    var totalSpend: Double
    var durationMinutes: Double
    var paceUnitsPerHour: Double
    var venues: [String]
    var venueStops: [VenueStop]
    var venueCount: Int
    var peakBac: Double
    var chaosScore: Int
    var chaosBand: ChaosBand
    var avgRating: Double?
    var cheers: [AthleteStub]
    var cheerCount: Int
    var commentCount: Int
    var viewerCheered: Bool
    var bacCurve: [BACPoint]
}

// MARK: - Stats

struct PeriodSummary: Codable, Hashable {
    var sessions: Int
    var units: Double
    var drinks: Int
    var spend: Double
    var venues: Int
    var avgChaos: Double
}

struct CategoryBreakdown: Codable, Hashable, Identifiable {
    var category: String
    var emoji: String
    var tint: String
    var count: Int
    var units: Double

    var id: String { category }
}

struct TopVenue: Codable, Hashable, Identifiable {
    var name: String
    var pours: Int

    var id: String { name }
}

struct PersonalRound: Codable, Hashable, Identifiable {
    var id: String
    var label: String
    var emoji: String
    var value: String
    var sessionId: String
    var sessionTitle: String
}

struct WeekBar: Codable, Hashable, Identifiable {
    var weekStart: String
    var units: Double
    var sessions: Int

    var id: String { weekStart }
}

struct Stats: Codable, Hashable {
    var sessions: Int
    var totalUnits: Double
    var totalDrinks: Int
    var totalSpend: Double
    var cheersReceived: Int
    var week: PeriodSummary
    var month: PeriodSummary
    var year: PeriodSummary
    var byCategory: [CategoryBreakdown]
    var topVenues: [TopVenue]
    var records: [PersonalRound]
    var weekGrid: [WeekBar]
    var weekStreak: Int
    var followers: Int
    var following: Int
}

// MARK: - Badges, crews, challenges

struct Badge: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var emoji: String
    var description: String
    var earned: Bool
    var progress: Double
    var value: Double
    var target: Double
}

struct CrewMember: Codable, Hashable {
    var handle: String
    var displayName: String
    var avatar: String
}

struct CrewStanding: Codable, Hashable, Identifiable {
    var handle: String
    var displayName: String
    var avatar: String
    var units: Double
    var sessions: Int

    var id: String { handle }
}

struct Crew: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var emoji: String
    var description: String
    var city: String
    var members: [CrewMember]
    var memberCount: Int
    var leaderboard: [CrewStanding]
    var joined: Bool?
}

struct Challenge: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var emoji: String
    var description: String
    var metric: String
    var target: Double
    var periodDays: Int
    var joined: Bool
    var participants: Int
    var value: Double
    var progress: Double
    var complete: Bool
}

struct ChallengeStanding: Codable, Hashable, Identifiable {
    var handle: String
    var displayName: String
    var avatar: String
    var value: Double
    var progress: Double

    var id: String { handle }
}

// MARK: - Venues and boards

struct Venue: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var kind: String
    var city: String
    var emoji: String
    var lat: Double?
    var lng: Double?
    var visitors: Int?
    var pours: Int?
    var leaderboard: [VenueStanding]?
}

struct VenueStanding: Codable, Hashable, Identifiable {
    var handle: String
    var displayName: String
    var avatar: String
    var units: Double
    var pours: Int
    var visits: Int

    var id: String { handle }
}

struct LeaderRow: Codable, Hashable, Identifiable {
    var handle: String
    var displayName: String
    var avatar: String
    var city: String
    var value: Double
    var sessions: Int
    var rank: Int

    var id: String { handle }
}

// MARK: - Catalog

struct DrinkCategory: Codable, Identifiable, Hashable {
    var id: String
    var label: String
    var emoji: String
    var tint: String
}

struct DrinkPreset: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var category: String
    var volumeMl: Double
    var abv: Double

    /// US standard drinks. Mirrors config.standard_drinks on the server so the
    /// picker can show the number before anything is sent.
    var units: Double {
        (volumeMl * (abv / 100) * 0.789 / 14 * 100).rounded() / 100
    }
}

struct Catalog: Codable, Hashable {
    var categories: [DrinkCategory]
    var presets: [DrinkPreset]
    var safetyNote: String
}

// MARK: - Coach

struct CoachTake: Codable, Hashable {
    var headline: String
    var verdict: String
    var highlight: String
    var nudge: String
    var tomorrow: String
    var offline: Bool?
}

struct HomeSafe: Codable, Hashable {
    var estimatedBac: Double
    var hoursToZero: Double
    var safetyNote: String
    var advice: [String]
}

struct Banter: Codable, Hashable {
    var lines: [String]
}

struct TitleIdeas: Codable, Hashable {
    var titles: [String]
}
