import Foundation
import Testing
@testable import DockCore

struct SearchTests {
    func score(_ query: String, _ candidate: String) -> Int { FuzzyMatcher.score(query: query, candidate: candidate) ?? -1 }

    @Test func betterMatchesScoreHigher() {
        let scores = [
            score("mail", "Mail"),                       // exact
            score("mail", "Mail Drop"),                  // prefix
            score("vsc", "Visual Studio Code"),          // initials
            score("code", "Visual Studio Code"),         // word prefix
            score("tudi", "Visual Studio Code"),         // substring
            score("vlsd", "Visual Studio Code"),         // scattered
        ]
        #expect(scores == scores.sorted(by: >))
        #expect(Set(scores).count == scores.count)
        #expect(scores.last! > 0)
    }

    @Test func ignoresCaseAccentsAndOuterSpaces() {
        #expect(score(" CAFE ", "Café") == score("cafe", "cafe"))
    }

    @Test func separateWordsCanMatchInAnyOrder() {
        #expect(score("code visual", "Visual Studio Code") > 0)
        #expect(score("chrome banana", "Google Chrome") == -1)
    }

    @Test func noMatchIsNil() {
        #expect(FuzzyMatcher.score(query: "xyz", candidate: "Mail") == nil)
        #expect(FuzzyMatcher.score(query: "", candidate: "Mail") == nil)
    }

    struct Entry: Searchable, Equatable { var id: String; var title: String; var keywords: [String] = [] }
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func useReordersEqualMatches() {
        let entries = [Entry(id: "a", title: "Notes"), Entry(id: "b", title: "Notion")]
        let usage = ["b": UsageRecord(count: 20, lastUsed: now)]
        #expect(Ranker.rank(entries, query: "not", usage: [:], now: now, limit: 9).map(\.id) == ["a", "b"])
        #expect(Ranker.rank(entries, query: "not", usage: usage, now: now, limit: 9).map(\.id) == ["b", "a"])
    }

    @Test func useNeverBeatsABetterKindOfMatch() {
        let entries = [Entry(id: "often", title: "Submail"), Entry(id: "exact", title: "Mail")]
        let usage = ["often": UsageRecord(count: 1_000_000, lastUsed: now)]
        #expect(Ranker.rank(entries, query: "mail", usage: usage, now: now, limit: 9).first?.id == "exact")
    }

    @Test func keywordsMatchButTitlesWin() {
        let entries = [
            Entry(id: "kw", title: "Network", keywords: ["wifi"]),
            Entry(id: "title", title: "Wifi"),
        ]
        #expect(Ranker.rank(entries, query: "wifi", usage: [:], now: now, limit: 9).map(\.id) == ["title", "kw"])
    }

    @Test func emptyQueryShowsMostUsedThenGivenOrder() {
        let entries = [Entry(id: "a", title: "A"), Entry(id: "b", title: "B"), Entry(id: "c", title: "C")]
        let usage = ["c": UsageRecord(count: 3, lastUsed: now)]
        #expect(Ranker.rank(entries, query: "  ", usage: usage, now: now, limit: 2).map(\.id) == ["c", "a"])
    }

    @Test func recentsComeNewestFirstThenTheBarFillsTheRest() {
        let entries = ["a", "b", "c", "d"].map { Entry(id: $0, title: $0) }
        let bar = ["c", "x", "y"].map { Entry(id: $0, title: $0) }
        let usage = [
            "a": UsageRecord(count: 99, lastUsed: now.addingTimeInterval(-500)),
            "c": UsageRecord(count: 1, lastUsed: now),
        ]
        func ids(_ limit: Int) -> [String] { Ranker.recent(entries, filler: bar, usage: usage, limit: limit).map(\.id) }
        #expect(ids(5) == ["c", "a", "x", "y"])
        #expect(ids(3) == ["c", "a", "x"])
        #expect(ids(1) == ["c"])
        #expect(Ranker.recent(entries, filler: bar, usage: [:], limit: 5).map(\.id) == ["c", "x", "y"])
    }

    @Test func oldUseFades() {
        let recent = UsageRecord(count: 10, lastUsed: now)
        let old = UsageRecord(count: 10, lastUsed: now.addingTimeInterval(-90 * 86_400))
        #expect(recent.boost(now: now) > old.boost(now: now))
        #expect(UsageRecord(count: .max, lastUsed: now).boost(now: now) <= 150)
        // A clock that moved backwards must not inflate the boost.
        #expect(UsageRecord(count: 10, lastUsed: now.addingTimeInterval(1e9)).boost(now: now) == recent.boost(now: now))
    }

    @Test func everySettingsPageExistsOnThisMac() throws {
        let root = URL(filePath: "/System/Library/ExtensionKit/Extensions")
        let installed = Set(try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            .compactMap { Bundle(url: $0)?.bundleIdentifier })
        for pane in SettingsCatalog.panes { #expect(installed.contains(pane.extensionID), "\(pane.title)") }
        #expect(Set(SettingsCatalog.panes.map(\.id)).count == SettingsCatalog.panes.count)
    }

    @Test func shortcutsListIsParsed() {
        let text = "Morning (Home) (09D525F1-7485-4113-AA82-4F7B3B246749)\nbad line\n"
        #expect(ShortcutsList.parse(text) == [
            .init(id: "09D525F1-7485-4113-AA82-4F7B3B246749", name: "Morning (Home)")
        ])
    }
}
