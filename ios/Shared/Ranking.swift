import Foundation

enum Action: String, Codable { case save, skip }

/// The same rules as lib/rank.mjs on the site, run on the device so saves and skips never leave it.
/// Tests/ranking-cases.json is written by the site's code and keeps the two in step.
enum Ranking {
    static let topicBoost = 6.0

    static func features(_ item: Item) -> [String] {
        let journal = item.journal.replacingOccurrences(of: #"\s*\([^)]*\)"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: "").trimmingCharacters(in: .whitespaces).lowercased()
        return ["t:\(item.topic)", "d:\(item.design)", "j:\(journal)"]
    }

    static func learn(_ acts: [(item: Item, action: Action)]) -> [String: Double] {
        var counts: [String: (save: Double, skip: Double)] = [:]
        for act in acts {
            for key in features(act.item) {
                var c = counts[key] ?? (0, 0)
                if act.action == .save { c.save += 1 } else { c.skip += 1 }
                counts[key] = c
            }
        }
        return counts.mapValues { 8 * ($0.save - $0.skip) / ($0.save + $0.skip + 4) }
    }

    static func score(_ item: Item, weights: [String: Double] = [:], topics: Set<String> = []) -> Double {
        let learned = features(item).reduce(0) { $0 + (weights[$1] ?? 0) } + (topics.contains(item.topic) ? topicBoost : 0)
        return min(100, max(0, item.score + min(12, max(-12, learned))))
    }

    static func today(_ items: [Item], score: [String: Double], now: Date, min least: Int = 5, max most: Int = 8, floor: Double = 38, perTopic: Int = 3) -> [Item] {
        func pick(_ window: Int) -> [Item] {
            var used: [String: Int] = [:]
            return items
                .filter { (score[$0.id] ?? 0) >= floor && Day.age($0.entered, now: now) <= window }
                .map { (item: $0, rank: (100 * ((score[$0.id] ?? 0) - 3 * Double(Day.age($0.entered, now: now)))).rounded()) }
                .sorted { ($0.rank, $0.item.id) > ($1.rank, $1.item.id) }
                .map(\.item)
                .filter { used[$0.topic, default: 0] += 1; return used[$0.topic]! <= perTopic }
                .prefix(most).map { $0 }
        }
        let fresh = pick(3)
        return fresh.count >= least ? fresh : pick(7)
    }
}
