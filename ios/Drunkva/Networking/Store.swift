import Observation
import SwiftUI

/// Everything the app knows, in one place.
///
/// Views read from here and call the async methods; nothing else touches the
/// APIClient. Errors surface as `banner` rather than throwing into the view tree,
/// because a feed that half-loads is better than a feed that crashes.
@MainActor
@Observable
final class Store {
    // MARK: - Connection

    var serverURL: String {
        didSet { persist(); reconfigure() }
    }

    /// The bearer token, held in the keychain. Nil means signed out.
    private(set) var token: String? {
        didSet { Keychain.set(token, for: "token"); reconfigure() }
    }

    /// Whoever the token belongs to. Nil until `bootstrap` confirms it.
    var handle: String { me?.handle ?? "" }
    var signedIn: Bool { token != nil }

    private(set) var connected = false
    private(set) var checkedConnection = false

    // MARK: - Content

    var catalog: Catalog?
    var feed: [DrinkSession] = []
    var feedScope: FeedScope = .following {
        didSet { Task { await loadFeed() } }
    }

    var me: Athlete?
    var athletes: [Athlete] = []
    var venues: [Venue] = []
    var crews: [Crew] = []
    var challenges: [Challenge] = []
    var board: [LeaderRow] = []
    var boardMetric = "units" { didSet { Task { await loadBoard() } } }
    var boardPeriod = 7 { didSet { Task { await loadBoard() } } }

    /// The session currently being recorded, if any.
    var liveSession: DrinkSession?

    var loadingFeed = false
    var banner: String?

    // MARK: - Init

    private var client: APIClient

    init() {
        let storedURL = UserDefaults.standard.string(forKey: "drunkva.server") ?? Store.defaultServer
        serverURL = storedURL
        token = Keychain.get("token")
        client = APIClient(
            baseURL: URL(string: storedURL) ?? URL(string: Store.defaultServer)!,
            token: Keychain.get("token")
        )
    }

    /// The simulator shares the Mac's loopback, so this works out of the box.
    /// On a real device, point it at your Mac's LAN address in Settings.
    static let defaultServer = "http://127.0.0.1:7799"

    private func persist() {
        UserDefaults.standard.set(serverURL, forKey: "drunkva.server")
    }

    private func reconfigure() {
        guard let url = URL(string: serverURL) else { return }
        let token = token
        Task { await client.configure(baseURL: url, token: token) }
    }

    // MARK: - Error surface

    private func report(_ error: Error) {
        banner = (error as? APIError)?.errorDescription ?? error.localizedDescription
    }

    func clearBanner() { banner = nil }

    // MARK: - Bootstrap

    func bootstrap() async {
        await checkConnection()
        guard connected else { return }
        await loadCatalog()
        guard token != nil else { return }  // sign-up screen takes it from here
        await loadMe()
        guard me != nil else { return }     // token was rejected; stay signed out
        await loadFeed()
        await restoreLiveSession()
    }

    func checkConnection() async {
        do {
            _ = try await client.health()
            connected = true
            banner = nil
        } catch {
            connected = false
            report(error)
        }
        checkedConnection = true
    }

    func loadCatalog() async {
        do { catalog = try await client.catalog() } catch { report(error) }
    }

    func loadFeed() async {
        loadingFeed = true
        defer { loadingFeed = false }
        do {
            feed = try await client.feed(scope: feedScope)
        } catch {
            report(error)
        }
    }

    /// Resolves the stored token. A 401 means it is dead, so drop it.
    func loadMe() async {
        guard token != nil else { me = nil; return }
        do {
            me = try await client.me()
        } catch {
            if case let APIError.http(status, _) = error, status == 401 {
                signOut()
                banner = "That sign-in expired. Create an account to carry on."
            } else {
                report(error)
            }
        }
    }

    // MARK: - Accounts

    func signUp(handle: String, name: String, avatar: String, city: String, weight: Double) async -> Bool {
        do {
            let reply = try await client.signUp(
                NewAthlete(
                    handle: handle,
                    displayName: name,
                    avatar: avatar,
                    city: city,
                    bodyWeightKg: weight
                )
            )
            token = reply.token
            me = reply.user
            await bootstrap()
            Haptics.success()
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Restore an account on another device by pasting its token.
    func signIn(token candidate: String) async -> Bool {
        let previous = token
        token = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            me = try await client.me()
            await bootstrap()
            Haptics.success()
            return true
        } catch {
            token = previous
            banner = "That token did not match an account."
            return false
        }
    }

    func signOut() {
        token = nil
        me = nil
        feed = []
        liveSession = nil
        athletes = []
    }

    func loadAthletes() async {
        do { athletes = try await client.athletes() } catch { report(error) }
    }

    func loadVenues() async {
        do { venues = try await client.venues() } catch { report(error) }
    }

    func venue(_ id: String) async -> Venue? {
        do { return try await client.venue(id) } catch { report(error); return nil }
    }

    func loadCrews() async {
        do { crews = try await client.crews() } catch { report(error) }
    }

    func loadChallenges() async {
        do { challenges = try await client.challenges() } catch { report(error) }
    }

    func loadBoard() async {
        do {
            board = try await client.leaderboard(periodDays: boardPeriod, metric: boardMetric)
        } catch {
            report(error)
        }
    }

    func athlete(_ handle: String) async -> Athlete? {
        do { return try await client.athlete(handle) } catch { report(error); return nil }
    }

    func sessions(of handle: String) async -> [DrinkSession] {
        do { return try await client.sessions(of: handle) } catch { report(error); return [] }
    }

    // MARK: - Recording

    /// A session started on another device (or before a relaunch) is still live
    /// on the server, so pick the newest unfinished one back up.
    func restoreLiveSession() async {
        do {
            let mine = try await client.feed(scope: .mine, limit: 5)
            liveSession = mine.first(where: { $0.isLive })
        } catch {
            report(error)
        }
    }

    func startSession(title: String, vibe: String, note: String, visibility: String) async {
        do {
            let session = try await client.startSession(
                NewSession(title: title, note: note, vibe: vibe, visibility: visibility)
            )
            liveSession = session
            Haptics.success()
            await loadFeed()
        } catch {
            report(error)
        }
    }

    func logDrink(_ drink: NewDrink) async {
        guard let live = liveSession else { return }
        do {
            liveSession = try await client.logDrink(live.id, drink)
            Haptics.pour()
        } catch {
            report(error)
        }
    }

    func unlogDrink(_ drinkId: String) async {
        guard let live = liveSession else { return }
        do {
            liveSession = try await client.unlogDrink(live.id, drinkId)
        } catch {
            report(error)
        }
    }

    func updateLiveSession(_ patch: SessionPatch) async {
        guard let live = liveSession else { return }
        do { liveSession = try await client.patchSession(live.id, patch) } catch { report(error) }
    }

    /// Ends the session and hands back the finished thing for the summary screen.
    @discardableResult
    func finishSession() async -> DrinkSession? {
        guard let live = liveSession else { return nil }
        do {
            let finished = try await client.finishSession(live.id)
            liveSession = nil
            Haptics.success()
            await loadFeed()
            await loadMe()
            return finished
        } catch {
            report(error)
            return nil
        }
    }

    func discardLiveSession() async {
        guard let live = liveSession else { return }
        do {
            try await client.deleteSession(live.id)
            liveSession = nil
            await loadFeed()
        } catch {
            report(error)
        }
    }

    // MARK: - Photos

    /// Media comes back as a server-relative path like "/media/abc.jpg".
    func mediaURL(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        if path.hasPrefix("http") { return URL(string: path) }
        return URL(string: serverURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path)
    }

    func addSessionPhoto(_ sessionId: String, jpeg: Data, caption: String = "") async {
        do {
            let updated = try await client.uploadSessionPhoto(sessionId, jpeg: jpeg, caption: caption)
            replace(updated)
            Haptics.success()
        } catch {
            report(error)
        }
    }

    func removeSessionPhoto(_ sessionId: String, photoId: String) async {
        do {
            replace(try await client.deleteSessionPhoto(sessionId, photoId: photoId))
        } catch {
            report(error)
        }
    }

    func setMyPhoto(_ jpeg: Data) async {
        guard !handle.isEmpty else { return }
        do {
            _ = try await client.uploadAthletePhoto(handle, jpeg: jpeg)
            await loadMe()
            await loadFeed()
            Haptics.success()
        } catch {
            report(error)
        }
    }

    func clearMyPhoto() async {
        guard !handle.isEmpty else { return }
        do {
            try await client.clearAthletePhoto(handle)
            await loadMe()
            await loadFeed()
        } catch {
            report(error)
        }
    }

    // MARK: - Reactions

    func toggleCheer(_ session: DrinkSession) async {
        // Optimistic: the button should never wait for a round trip.
        apply(sessionId: session.id) { current in
            current.viewerCheered.toggle()
            current.cheerCount += current.viewerCheered ? 1 : -1
        }
        Haptics.tap()
        do {
            let updated = try await client.setCheer(session.id, !session.viewerCheered)
            replace(updated)
        } catch {
            apply(sessionId: session.id) { current in
                current.viewerCheered = session.viewerCheered
                current.cheerCount = session.cheerCount
            }
            report(error)
        }
    }

    func comments(_ sessionId: String) async -> [Comment] {
        do { return try await client.comments(sessionId) } catch { report(error); return [] }
    }

    func postComment(_ sessionId: String, body: String) async -> [Comment] {
        do {
            let comments = try await client.comment(sessionId, body: body)
            apply(sessionId: sessionId) { $0.commentCount = comments.count }
            Haptics.tap()
            return comments
        } catch {
            report(error)
            return []
        }
    }

    // MARK: - Coach

    func coachTake(_ sessionId: String, refresh: Bool = false) async -> CoachTake? {
        do { return try await client.coachTake(sessionId, refresh: refresh) } catch {
            report(error)
            return nil
        }
    }

    func banter(_ sessionId: String) async -> [String] {
        do { return try await client.banter(sessionId) } catch { report(error); return [] }
    }

    func titleIdeas(_ sessionId: String) async -> [String] {
        do { return try await client.titleIdeas(sessionId) } catch { report(error); return [] }
    }

    func homeSafe(_ sessionId: String) async -> HomeSafe? {
        do { return try await client.homeSafe(sessionId) } catch { report(error); return nil }
    }

    // MARK: - Social graph

    func toggleFollow(_ athleteHandle: String, currently following: Bool) async {
        do {
            _ = try await client.setFollowing(athleteHandle, !following)
            await loadAthletes()
            await loadFeed()
        } catch {
            report(error)
        }
    }

    func toggleCrew(_ crew: Crew) async {
        do {
            _ = try await client.setCrewMembership(crew.id, joined: !(crew.joined ?? false))
            Haptics.tap()
            await loadCrews()
        } catch {
            report(error)
        }
    }

    func challengeBoard(_ id: String) async -> [ChallengeStanding] {
        do { return try await client.challengeBoard(id) } catch { report(error); return [] }
    }

    func toggleChallenge(_ challenge: Challenge) async {
        do {
            _ = try await client.setChallengeEntry(challenge.id, joined: !challenge.joined)
            Haptics.tap()
            await loadChallenges()
        } catch {
            report(error)
        }
    }


    // MARK: - Local mutation helpers

    private func apply(sessionId: String, _ change: (inout DrinkSession) -> Void) {
        if let index = feed.firstIndex(where: { $0.id == sessionId }) {
            change(&feed[index])
        }
        if var live = liveSession, live.id == sessionId {
            change(&live)
            liveSession = live
        }
    }

    private func replace(_ session: DrinkSession) {
        if let index = feed.firstIndex(where: { $0.id == session.id }) {
            feed[index] = session
        }
        if liveSession?.id == session.id {
            liveSession = session
        }
    }
}
