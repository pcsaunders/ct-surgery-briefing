import Foundation

enum Action: String, Codable { case save, skip }

/// The same rules as lib/rank.mjs and lib/heart/rules.mjs on the site, run on the device so saves and skips never leave it.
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
        return counts.mapValues { (c: (save: Double, skip: Double)) -> Double in
            let net: Double = c.save - c.skip
            return 8 * net / (c.save + c.skip + 4)
        }
    }

    static func score(_ item: Item, weights: [String: Double] = [:], topics: Set<String> = []) -> Double {
        var learned: Double = topics.contains(item.topic) ? topicBoost : 0
        for key in features(item) { learned += weights[key] ?? 0 }
        let adjusted: Double = item.score + min(12, max(-12, learned))
        return min(100, max(0, adjusted))
    }

    static func today(_ items: [Item], score: [String: Double], groups: [String: String], now: Date, min least: Int = 5, max most: Int = 8, floor: Double = 38, perTopic: Int = 3,
                      perGroup: Int = 5, perShared: Int = .max) -> [Item] {
        func pick(_ window: Int) -> [Item] {
            var ranked: [(item: Item, rank: Double)] = []
            for item in items {
                let points: Double = score[item.id] ?? 0
                let age: Int = Day.age(item.entered, now: now)
                guard points >= floor, age <= window else { continue }
                let rank: Double = 100 * (points - 3 * Double(age))
                ranked.append((item, rank.rounded()))
            }
            ranked.sort { a, b in a.rank == b.rank ? a.item.id > b.item.id : a.rank > b.rank }
            var used: [String: Int] = [:]
            var picked: [Item] = []
            for (item, _) in ranked where picked.count < most {
                // Surgery journals publish most of the shared papers, so neither side may fill the list.
                let topic = "t:\(item.topic)", group = "g:\(item.shelf.flatMap { groups[$0] } ?? "General")"
                guard used[topic, default: 0] < perTopic, group == "g:General" || used[group, default: 0] < perGroup else { continue }
                let shared = item.audience == Audience.both.rawValue
                guard !shared || used["shared", default: 0] < perShared else { continue }
                if shared { used["shared", default: 0] += 1 }
                used[topic, default: 0] += 1
                used[group, default: 0] += 1
                picked.append(item)
            }
            return picked
        }
        let fresh = pick(3)
        return fresh.count >= least ? fresh : pick(7)
    }

    /// What a list opens with. Cardiac Surgery and Cardiology mix in shared papers, but in at most five of the eight places, so that side's own papers keep room.
    static func today(for audience: Audience, _ items: [Item], score: [String: Double], groups: [String: String], now: Date) -> [Item] {
        let list = items.filter { audience.includes($0) }
        return audience == .both ? today(list, score: score, groups: groups, now: now) : today(list, score: score, groups: groups, now: now, perGroup: .max, perShared: 5)
    }
}
