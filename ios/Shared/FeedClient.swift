import Foundation

enum FeedError: LocalizedError {
    case unavailable, newer

    var errorDescription: String? {
        switch self {
        case .unavailable: "The brief is not available right now. Try again in a few minutes."
        case .newer: "This version of the app is too old to read the brief. Update it in the App Store."
        }
    }
}

/// Downloads the brief and keeps the last good copy for offline reading.
struct FeedClient {
    var url: URL? = (Bundle.main.object(forInfoDictionaryKey: "FeedURL") as? String).flatMap(URL.init(string:))
    var cache = URL.applicationSupportDirectory.appending(path: "feed.json")
    var session = URLSession.shared

    func cached() -> Feed? { (try? Data(contentsOf: cache)).flatMap { try? Self.decode($0) } }

    func fetch() async throws -> Feed {
        guard let url else { throw FeedError.unavailable }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw FeedError.unavailable }
        let feed = try Self.decode(data)
        try? FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cache, options: .atomic)
        return feed
    }

    static func decode(_ data: Data) throws -> Feed {
        struct Version: Decodable { var version: Int }
        guard let v = try? JSONDecoder().decode(Version.self, from: data) else { throw FeedError.unavailable }
        guard v.version >= 2 else { throw FeedError.unavailable } // a copy cached by the surgery-only version
        guard v.version == 2 else { throw FeedError.newer }
        do { return try JSONDecoder().decode(Feed.self, from: data) } catch { throw FeedError.unavailable }
    }
}
