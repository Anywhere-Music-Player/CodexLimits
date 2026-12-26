import Combine
import Foundation

struct PublicReset: Decodable, Equatable {
    struct Source: Decodable, Equatable {
        let type: String
        let author: String?
        let url: String?
    }

    let id: String
    let resetType: String
    let announcedAt: Date
    let text: String
    let source: Source
    let status: String?
    let scheduledFor: Date?

    // Only open a canonical post matching the author and ID, never a URL supplied verbatim.
    var postURL: URL? {
        guard source.type == "x_post", source.author == "thsottiaux",
              !id.isEmpty, id.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        let address = "https://x.com/thsottiaux/status/\(id)"
        return source.url == address ? URL(string: address) : nil
    }

    var isDeadline: Bool {
        text.range(of: #"\b(by|before|within|no later than)\b"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}

enum PublicResetAPI {
    static let website = URL(string: "https://codex-resets.com/")!

    enum Endpoint: String {
        case status = "api/v1/status"
        case history = "api/v1/resets?limit=10&order=desc"

        var request: URLRequest {
            let url = URL(string: rawValue, relativeTo: website)!.absoluteURL
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            return request
        }
    }

    // No shared sessions, cookies, credentials, or disk cache for the public feed.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()

    struct Retry: Error {
        let after: TimeInterval
    }

    static func load(_ endpoint: Endpoint) async throws -> Data {
        let (data, response) = try await session.data(for: endpoint.request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            let retry = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Retry-After")
            throw Retry(after: max(60, retry.flatMap(TimeInterval.init) ?? 60))
        }
        return data
    }

    struct Status: Decodable {
        let latestReset: PublicReset?
        let scheduledReset: PublicReset?

        func upcoming(at now: Date) -> PublicReset? {
            guard let event = scheduledReset, event.status == "scheduled",
                  event.resetType == "regular", event.postURL != nil,
                  event.announcedAt <= now,
                  // A single post can confirm one refill and schedule another.
                  event.id != latestReset?.id || event.scheduledFor != nil,
                  event.scheduledFor.map({ $0 > now }) ?? true else { return nil }
            return event
        }
    }

    private struct Response<Payload: Decodable>: Decodable {
        struct Meta: Decodable { let generatedAt: Date }
        let meta: Meta
        let data: Payload
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> Response<T> {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value) {
                return date
            }
            return try Date.ISO8601FormatStyle().parse(value)
        }
        return try decoder.decode(Response<T>.self, from: data)
    }

    static func status(_ data: Data, now: Date) throws -> Status {
        let response = try decode(Status.self, from: data)
        // A cached status must not keep a retracted announcement alive.
        guard (-60...600).contains(now.timeIntervalSince(response.meta.generatedAt)) else {
            throw URLError(.badServerResponse)
        }
        return response.data
    }

    static func history(_ data: Data, latestID: String?, now: Date) throws -> [PublicReset] {
        let entries = try decode([PublicReset].self, from: data).data
        // History and status can have different CDN lifetimes. Retry a lagging page.
        if let latestID, entries.first?.id != latestID { throw URLError(.badServerResponse) }
        var ids = Set<String>()
        return Array(entries.filter {
            $0.resetType == "regular" && $0.status == nil && $0.announcedAt <= now && ids.insert($0.id).inserted
        }.prefix(3))
    }
}

@MainActor
final class PublicResets {
    enum History: Equatable {
        case idle, loading, ready([PublicReset]), failed
    }

    @Published private(set) var upcoming: PublicReset?
    @Published private(set) var history = History.idle
    private var latestID: String?
    private(set) var decision = "waiting"
    private(set) var checkedAt: Date?
    private(set) var received: PublicReset?
    private var statusTask: Task<Void, Never>?
    private var historyTask: Task<Void, Never>?
    private var expirationTask: Task<Void, Never>?
    private var retryStatusAt = Date.distantPast
    private var retryHistoryAt = Date.distantPast
    private let load: (PublicResetAPI.Endpoint) async throws -> Data

    private let defaults: UserDefaults
    private static let refillKey = "PublicResets.lastFullQuota"
    private(set) var lastRefill: Date?

    init(defaults: UserDefaults = .standard,
         load: @escaping (PublicResetAPI.Endpoint) async throws -> Data = PublicResetAPI.load) {
        self.defaults = defaults
        let timestamp = defaults.double(forKey: Self.refillKey)
        if timestamp > 0, timestamp <= Date().timeIntervalSince1970 {
            lastRefill = Date(timeIntervalSince1970: timestamp)
            // Preserve a confirmed refill supplied on the first launch after an upgrade.
            if defaults.volatileDomain(forName: UserDefaults.argumentDomain)[Self.refillKey] != nil {
                defaults.set(timestamp, forKey: Self.refillKey)
            }
        }
        self.load = load
    }

    // A public deadline can outlive the actual refill. Keep just one local
    // timestamp so a late status response or a relaunch cannot revive it.
    func observe(_ snapshot: UsageSnapshot?, previous: UsageSnapshot?) {
        guard let snapshot else {
            lastRefill = nil
            defaults.removeObject(forKey: Self.refillKey)
            return
        }
        let windows = [snapshot.primaryWindow, snapshot.secondaryWindow].compactMap { $0 }
        guard !windows.isEmpty, windows.allSatisfy({ $0.usedPercent == 0 }),
              snapshot.fetchedAt > (previous?.fetchedAt ?? .distantPast),
              snapshot.fetchedAt > (lastRefill ?? .distantPast) else { return }
        if let previous {
            let prior = [previous.primaryWindow, previous.secondaryWindow].compactMap { $0 }
            guard prior.contains(where: { $0.usedPercent > 0 }),
                  !prior.contains(where: { $0.usedPercent > 0 && $0.resetAt.map { $0 <= snapshot.fetchedAt } == true }),
                  (snapshot.resetCredits?.availableCount ?? 0) >= (previous.resetCredits?.availableCount ?? 0)
            else { return }
        } else if lastRefill != nil {
            return
        }
        lastRefill = snapshot.fetchedAt
        defaults.set(snapshot.fetchedAt.timeIntervalSince1970, forKey: Self.refillKey)
        if let upcoming, upcoming.announcedAt <= snapshot.fetchedAt { setUpcoming(nil, reason: "refilled") }
    }

    func refresh() {
        if let deadline = upcoming?.scheduledFor, deadline <= Date() { setUpcoming(nil, reason: "expired") }
        guard statusTask == nil, Date() >= retryStatusAt else { return }
        statusTask = Task {
            defer { statusTask = nil }
            do {
                let data = try await load(.status)
                try Task.checkCancellation()
                let now = Date()
                let status = try PublicResetAPI.status(data, now: now)
                let event = status.upcoming(at: now)
                checkedAt = now
                received = status.scheduledReset
                if let event {
                    if event.announcedAt <= (lastRefill ?? .distantPast) {
                        setUpcoming(nil, reason: "refilled")
                    } else {
                        setUpcoming(event, reason: "scheduled")
                    }
                } else {
                    setUpcoming(nil, reason: received == nil ? "noSchedule" : "invalidOrExpired")
                }
                if latestID != status.latestReset?.id {
                    latestID = status.latestReset?.id
                    if history != .idle {
                        historyTask?.cancel()
                        historyTask = nil
                        if Date() >= retryHistoryAt { history = .idle }
                        loadHistory()
                    }
                } else if history == .failed {
                    loadHistory()
                }
            } catch {
                if let retry = error as? PublicResetAPI.Retry {
                    retryStatusAt = Date().addingTimeInterval(retry.after)
                }
                checkedAt = Date()
                received = nil
                setUpcoming(nil, reason: "refreshFailed")
            }
        }
    }

    private func setUpcoming(_ event: PublicReset?, reason: String) {
        decision = reason
        expirationTask?.cancel()
        upcoming = event
        guard let event else { return }
        // Also stop showing unverified alerts if refreshes stall, including undated promises.
        let expiry = min(event.scheduledFor ?? .distantFuture, Date().addingTimeInterval(600))
        expirationTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0, expiry.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }
            self?.decision = "expired"
            self?.upcoming = nil
        }
    }

    func loadHistory() {
        guard historyTask == nil, Date() >= retryHistoryAt,
              history == .idle || history == .failed else { return }
        let expectedID = latestID
        history = .loading
        historyTask = Task {
            defer { if !Task.isCancelled { historyTask = nil } }
            do {
                let data = try await load(.history)
                try Task.checkCancellation()
                history = .ready(try PublicResetAPI.history(data, latestID: expectedID, now: Date()))
            } catch {
                guard !Task.isCancelled else { return }
                retryHistoryAt = Date().addingTimeInterval((error as? PublicResetAPI.Retry)?.after ?? 60)
                history = .failed
            }
        }
    }

    func stop() {
        decision = "stopped"
        statusTask?.cancel()
        historyTask?.cancel()
        expirationTask?.cancel()
        upcoming = nil
    }
}
