import Foundation

public protocol Searchable {
    var id: String { get }
    var title: String { get }
    var keywords: [String] { get }
}

public enum FuzzyMatcher {
    /// Kinds of match, best first. Gaps are wider than any usage boost plus length penalty.
    private enum Tier {
        static let exact = 2000, prefix = 1700, initials = 1400, wordPrefix = 1100, substring = 800, scattered = 500
    }

    public static func score(query: String, candidate: String) -> Int? {
        let query = fold(query), candidate = fold(candidate)
        guard !query.isEmpty, !candidate.isEmpty else { return nil }
        if let whole = scoreWhole(query, candidate) { return whole }
        let words = query.split(separator: " ").map(String.init)
        guard words.count > 1 else { return nil }
        var lowest = Int.max
        for word in words {
            guard let score = scoreWhole(word, candidate) else { return nil }
            lowest = min(lowest, score)
        }
        return max(lowest - 100, 1)
    }

    private static func scoreWhole(_ query: String, _ candidate: String) -> Int? {
        let penalty = min(max(candidate.count - query.count, 0), 49)
        if candidate == query { return Tier.exact }
        if candidate.hasPrefix(query) { return Tier.prefix - penalty }
        let words = candidate.split { !$0.isLetter && !$0.isNumber }
        if query.count > 1, String(words.compactMap(\.first)).hasPrefix(query) { return Tier.initials - penalty }
        if candidate.contains(" " + query) { return Tier.wordPrefix - penalty }
        if candidate.contains(query) { return Tier.substring - penalty }
        // Scattered letters must begin at the start of a word, or nearly everything matches.
        for word in words where word.first == query.first {
            var rest = query[...]
            for character in candidate[word.startIndex...] where character == rest.first { rest.removeFirst() }
            if rest.isEmpty { return Tier.scattered - penalty }
        }
        return nil
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacing("-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct UsageRecord: Codable, Equatable, Sendable {
    public var count: Int
    public var lastUsed: Date
    public init(count: Int, lastUsed: Date) {
        self.count = count
        self.lastUsed = lastUsed
    }

    /// 0...150. Grows slowly with use and halves for every 30 days without it.
    public func boost(now: Date) -> Double {
        let days = max(now.timeIntervalSince(lastUsed), 0) / 86_400
        return min(30 * log2(1 + Double(max(count, 0))), 150) * pow(0.5, days / 30)
    }
}

public enum Ranker {
    private static let keywordScore = 650

    public static func rank<Entry: Searchable>(
        _ entries: [Entry], query: String, usage: [String: UsageRecord], now: Date, limit: Int
    ) -> [Entry] {
        let isBlank = query.allSatisfy(\.isWhitespace)
        let scored: [(entry: Entry, score: Double, order: Int)] = entries.enumerated().compactMap { order, entry in
            guard let match = isBlank ? 0 : score(entry, query) else { return nil }
            return (entry, Double(match) + (usage[entry.id]?.boost(now: now) ?? 0), order)
        }
        return scored
            .sorted { ($0.score, $1.order) > ($1.score, $0.order) }
            .prefix(limit).map(\.entry)
    }

    /// What was opened last, newest first, topped up from `filler`.
    public static func recent<Entry: Searchable>(
        _ entries: [Entry], filler: [Entry], usage: [String: UsageRecord], limit: Int
    ) -> [Entry] {
        let used = entries.compactMap { entry in usage[entry.id].map { (entry, $0.lastUsed) } }
            .sorted { $0.1 > $1.1 }.map(\.0)
        var seen = Set<String>()
        return Array((used + filler).filter { seen.insert($0.id).inserted }.prefix(limit))
    }

    private static func score(_ entry: some Searchable, _ query: String) -> Int? {
        let title = FuzzyMatcher.score(query: query, candidate: entry.title)
        let isKeyword = entry.keywords.contains { (FuzzyMatcher.score(query: query, candidate: $0) ?? 0) > 1600 }
        return isKeyword ? max(title ?? 0, keywordScore) : title
    }
}

/// How often each popup result has been picked.
public struct UsageStore: Sendable {
    public private(set) var records: [String: UsageRecord]
    private let url: URL

    public init(url: URL) {
        self.url = url
        records = (try? JSONDecoder().decode([String: UsageRecord].self, from: Data(contentsOf: url))) ?? [:]
    }

    public mutating func record(_ id: String, now: Date = .now) {
        records[id] = UsageRecord(count: min(records[id]?.count ?? 0, 9_999) + 1, lastUsed: now)
        try? writeJSON(records, to: url)
    }
}

public enum ShortcutsList {
    public struct Entry: Equatable, Sendable {
        public var id: String
        public var name: String
    }

    /// Parses `shortcuts list --show-identifiers`: one "Name (UUID)" per line.
    public static func parse(_ text: String) -> [Entry] {
        text.split(separator: "\n").compactMap { line in
            guard line.hasSuffix(")"), let open = line.lastIndex(of: "(") else { return nil }
            let id = String(line[line.index(after: open)...].dropLast())
            let name = line[..<open].trimmingCharacters(in: .whitespaces)
            guard UUID(uuidString: id) != nil, !name.isEmpty else { return nil }
            return Entry(id: id, name: name)
        }
    }
}
