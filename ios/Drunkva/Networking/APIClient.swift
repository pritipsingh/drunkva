import Foundation

enum APIError: LocalizedError {
    case badURL
    case http(Int, String)
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "That server address does not look like a URL."
        case let .http(code, detail):
            return detail.isEmpty ? "Server said \(code)." : detail
        case let .decoding(detail):
            return "Could not read the response: \(detail)"
        case let .transport(detail):
            return detail
        }
    }
}

/// Talks to the Drunkva FastAPI backend.
///
/// There is no real auth here on purpose: this is a cookbook app, and the
/// "session" is a handle in a header. Do not ship that.
actor APIClient {
    private var baseURL: URL
    private var token: String?

    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    init(baseURL: URL, token: String?) {
        self.baseURL = baseURL
        self.token = token

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.waitsForConnectivity = true
        session = URLSession(configuration: config)

        decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let raw = try decoder.singleValueContainer().decode(String.self)
            guard let date = Fmt.parseISO(raw) else {
                throw DecodingError.dataCorrupted(
                    .init(codingPath: decoder.codingPath, debugDescription: "Bad date \(raw)")
                )
            }
            return date
        }

        encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
    }

    func configure(baseURL: URL, token: String?) {
        self.baseURL = baseURL
        self.token = token
    }

    // MARK: - Plumbing

    private func request(
        _ method: String,
        _ path: String,
        query: [String: String] = [:],
        body: Encodable? = nil
    ) throws -> URLRequest {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.badURL }

        if !query.isEmpty {
            components.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else { throw APIError.badURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(AnyEncodable(body))
        }
        return request
    }

    private func send<T: Decodable>(_ request: URLRequest, as type: T.Type) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let detail = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.detail ?? ""
            throw APIError.http(http.statusCode, detail)
        }

        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw APIError.decoding(String(describing: error).prefix(240).description)
        }
    }

    private struct ErrorBody: Decodable { let detail: String }

    // MARK: - Meta

    func health() async throws -> HealthReply {
        try await send(request("GET", "api/health"), as: HealthReply.self)
    }

    func catalog() async throws -> Catalog {
        try await send(request("GET", "api/catalog"), as: Catalog.self)
    }

    // MARK: - People

    /// Creates the account and returns the bearer token. Shown by the server once.
    func signUp(_ payload: NewAthlete) async throws -> SignUpReply {
        try await send(request("POST", "api/auth/signup", body: payload), as: SignUpReply.self)
    }

    /// Confirms a stored token still resolves to an account.
    func me() async throws -> Athlete {
        try await send(request("GET", "api/auth/me"), as: Athlete.self)
    }

    func athletes() async throws -> [Athlete] {
        try await send(request("GET", "api/users"), as: [Athlete].self)
    }

    func athlete(_ handle: String) async throws -> Athlete {
        try await send(request("GET", "api/users/\(handle)"), as: Athlete.self)
    }

    func updateAthlete(_ handle: String, _ payload: AthletePatch) async throws -> Athlete {
        try await send(request("PATCH", "api/users/\(handle)", body: payload), as: Athlete.self)
    }

    func sessions(of handle: String) async throws -> [DrinkSession] {
        try await send(request("GET", "api/users/\(handle)/sessions"), as: [DrinkSession].self)
    }

    @discardableResult
    func setFollowing(_ handle: String, _ following: Bool) async throws -> Bool {
        let reply = try await send(
            request(following ? "POST" : "DELETE", "api/users/\(handle)/follow"),
            as: FollowReply.self
        )
        return reply.following
    }

    // MARK: - Feed

    func feed(scope: FeedScope, limit: Int = 40) async throws -> [DrinkSession] {
        try await send(
            request("GET", "api/feed", query: ["scope": scope.rawValue, "limit": "\(limit)"]),
            as: [DrinkSession].self
        )
    }

    // MARK: - Sessions

    func startSession(_ payload: NewSession) async throws -> DrinkSession {
        try await send(request("POST", "api/sessions", body: payload), as: DrinkSession.self)
    }

    func session(_ id: String) async throws -> DrinkSession {
        try await send(request("GET", "api/sessions/\(id)"), as: DrinkSession.self)
    }

    func patchSession(_ id: String, _ payload: SessionPatch) async throws -> DrinkSession {
        try await send(request("PATCH", "api/sessions/\(id)", body: payload), as: DrinkSession.self)
    }

    func finishSession(_ id: String) async throws -> DrinkSession {
        try await send(
            request("POST", "api/sessions/\(id)/finish", body: EmptyBody()),
            as: DrinkSession.self
        )
    }

    func deleteSession(_ id: String) async throws {
        _ = try await send(request("DELETE", "api/sessions/\(id)"), as: DeletedReply.self)
    }

    func logDrink(_ sessionId: String, _ payload: NewDrink) async throws -> DrinkSession {
        try await send(
            request("POST", "api/sessions/\(sessionId)/drinks", body: payload),
            as: DrinkSession.self
        )
    }

    func unlogDrink(_ sessionId: String, _ drinkId: String) async throws -> DrinkSession {
        try await send(
            request("DELETE", "api/sessions/\(sessionId)/drinks/\(drinkId)"),
            as: DrinkSession.self
        )
    }

    // MARK: - Photos

    /// Multipart upload. Written by hand rather than pulled in as a dependency -
    /// it is one boundary and two parts.
    private func multipart(_ path: String, query: [String: String], jpeg: Data) throws -> URLRequest {
        var request = try self.request("POST", path, query: query)
        let boundary = "drunkva.\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append(
            "Content-Disposition: form-data; name=\"file\"; filename=\"upload.jpg\"\r\n"
                .data(using: .utf8)!
        )
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(jpeg)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        request.httpBody = body
        return request
    }

    func uploadSessionPhoto(_ sessionId: String, jpeg: Data, caption: String = "") async throws -> DrinkSession {
        try await send(
            multipart("api/sessions/\(sessionId)/photos", query: ["caption": caption], jpeg: jpeg),
            as: DrinkSession.self
        )
    }

    func deleteSessionPhoto(_ sessionId: String, photoId: String) async throws -> DrinkSession {
        try await send(
            request("DELETE", "api/sessions/\(sessionId)/photos/\(photoId)"),
            as: DrinkSession.self
        )
    }

    func uploadAthletePhoto(_ handle: String, jpeg: Data) async throws -> String? {
        try await send(
            multipart("api/users/\(handle)/photo", query: [:], jpeg: jpeg),
            as: PhotoReply.self
        ).photoUrl
    }

    func clearAthletePhoto(_ handle: String) async throws {
        _ = try await send(request("DELETE", "api/users/\(handle)/photo"), as: PhotoReply.self)
    }

    // MARK: - Reactions

    func setCheer(_ sessionId: String, _ on: Bool) async throws -> DrinkSession {
        try await send(
            request(on ? "POST" : "DELETE", "api/sessions/\(sessionId)/cheers"),
            as: DrinkSession.self
        )
    }

    func comments(_ sessionId: String) async throws -> [Comment] {
        try await send(request("GET", "api/sessions/\(sessionId)/comments"), as: [Comment].self)
    }

    func comment(_ sessionId: String, body: String) async throws -> [Comment] {
        try await send(
            request("POST", "api/sessions/\(sessionId)/comments", body: NewComment(body: body)),
            as: [Comment].self
        )
    }

    // MARK: - Coach

    func coachTake(_ sessionId: String, refresh: Bool = false) async throws -> CoachTake {
        try await send(
            request("POST", "api/sessions/\(sessionId)/coach", query: ["refresh": refresh ? "true" : "false"]),
            as: CoachTake.self
        )
    }

    func banter(_ sessionId: String, count: Int = 3) async throws -> [String] {
        try await send(
            request("POST", "api/sessions/\(sessionId)/banter", query: ["count": "\(count)"]),
            as: Banter.self
        ).lines
    }

    func titleIdeas(_ sessionId: String) async throws -> [String] {
        try await send(request("POST", "api/sessions/\(sessionId)/titles"), as: TitleIdeas.self).titles
    }

    func homeSafe(_ sessionId: String) async throws -> HomeSafe {
        try await send(request("GET", "api/sessions/\(sessionId)/home-safe"), as: HomeSafe.self)
    }

    // MARK: - Venues, boards, crews, challenges

    func venues() async throws -> [Venue] {
        try await send(request("GET", "api/venues"), as: [Venue].self)
    }

    func venue(_ id: String) async throws -> Venue {
        try await send(request("GET", "api/venues/\(id)"), as: Venue.self)
    }

    func leaderboard(periodDays: Int, metric: String, limit: Int = 25) async throws -> [LeaderRow] {
        try await send(
            request(
                "GET",
                "api/leaderboard",
                query: ["period_days": "\(periodDays)", "metric": metric, "limit": "\(limit)"]
            ),
            as: [LeaderRow].self
        )
    }

    func crews() async throws -> [Crew] {
        try await send(request("GET", "api/crews"), as: [Crew].self)
    }

    func setCrewMembership(_ crewId: String, joined: Bool) async throws -> Crew {
        try await send(
            request(joined ? "POST" : "DELETE", "api/crews/\(crewId)/join"),
            as: Crew.self
        )
    }

    func challenges() async throws -> [Challenge] {
        try await send(request("GET", "api/challenges"), as: [Challenge].self)
    }

    @discardableResult
    func setChallengeEntry(_ id: String, joined: Bool) async throws -> Bool {
        try await send(
            request(joined ? "POST" : "DELETE", "api/challenges/\(id)/join"),
            as: JoinReply.self
        ).joined
    }

    func challengeBoard(_ id: String) async throws -> [ChallengeStanding] {
        try await send(
            request("GET", "api/challenges/\(id)/leaderboard"),
            as: [ChallengeStanding].self
        )
    }
}

// MARK: - Request and reply shapes

enum FeedScope: String, CaseIterable, Identifiable {
    case following
    case everyone
    case mine

    var id: String { rawValue }

    var label: String {
        switch self {
        case .following: return "Following"
        case .everyone: return "Everyone"
        case .mine: return "You"
        }
    }
}

struct HealthReply: Decodable {
    let ok: Bool
    let app: String
    let safetyNote: String
}

struct FollowReply: Decodable { let following: Bool }
struct SignUpReply: Decodable {
    let token: String
    let user: Athlete
}
struct PhotoReply: Decodable { let photoUrl: String? }
struct JoinReply: Decodable { let joined: Bool }
struct DeletedReply: Decodable { let deleted: Bool }
struct EmptyBody: Encodable {}

struct NewAthlete: Encodable {
    var handle: String
    var displayName: String
    var avatar: String
    var bio: String = ""
    var city: String = ""
    var bodyWeightKg: Double = 75
    var sex: String = "unspecified"
}

struct AthletePatch: Encodable {
    var displayName: String?
    var avatar: String?
    var bio: String?
    var city: String?
    var bodyWeightKg: Double?
    var sex: String?
}

struct NewSession: Encodable {
    var title: String
    var note: String = ""
    var vibe: String
    var city: String = ""
    var visibility: String = "everyone"
    var startedAt: String = Fmt.localISO()
}

struct SessionPatch: Encodable {
    var title: String?
    var note: String?
    var vibe: String?
    var visibility: String?
}

struct NewDrink: Encodable {
    var name: String
    var category: String
    var volumeMl: Double
    var abv: Double
    var venue: String?
    var price: Double?
    var rating: Int?
    /// Local time with offset. The server uses the hour to score how late it got.
    var loggedAt: String = Fmt.localISO()
}

struct NewComment: Encodable { var body: String }

/// Lets `request(body:)` take any Encodable without generics leaking everywhere.
private struct AnyEncodable: Encodable {
    private let encodeImpl: (Encoder) throws -> Void

    init(_ wrapped: Encodable) {
        encodeImpl = wrapped.encode
    }

    func encode(to encoder: Encoder) throws {
        try encodeImpl(encoder)
    }
}
