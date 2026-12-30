import Foundation
import Testing
@testable import DockCore

struct ConfigTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "dock-\(UUID().uuidString)")
    var file: URL { folder.appending(path: "config.json") }

    @Test func firstRunHasTheFourApps() throws {
        let config = ConfigStore(url: file).load().config
        #expect(config.items.map(\.target) == [
            .app(bundleID: "com.microsoft.teams2", path: nil),
            .app(bundleID: "com.microsoft.Outlook", path: nil),
            .app(bundleID: "com.superlogical.rex", path: nil),
            .app(bundleID: "com.google.Chrome", path: nil),
        ])
        #expect(config.placement.edge == .right)
        #expect(config.barVisible)
        #expect(config.hotKey.label == "\\")
    }

    @Test func startingAppsAreOnesThisMacHas() {
        func names(_ installed: Set<String>) -> [String] {
            DockConfig.starting { installed.contains($0) }.items.map(\.name)
        }
        let apple: Set = ["com.apple.Safari", "com.apple.mail", "com.apple.iCal", "com.apple.Notes"]
        #expect(names(apple) == ["Safari", "Mail", "Calendar", "Notes"])
        #expect(names(apple.union(["com.google.Chrome"])) == ["Google Chrome", "Safari", "Mail", "Calendar"])
        let all = apple.union(["com.microsoft.teams2", "com.microsoft.Outlook", "com.superlogical.rex", "com.google.Chrome"])
        #expect(DockConfig.starting { all.contains($0) } == .default)
        #expect(names([]).isEmpty)
    }

    @Test func savesAndLoads() throws {
        var config = DockConfig.default
        config.items = [
            LaunchItem(name: "Site", target: .website(URL(string: "https://example.com/a?b=c")!)),
            LaunchItem(name: "Folder", target: .file(path: "/tmp/with space")),
        ]
        config.placement = Placement(edge: .top, offset: 0.25)
        config.restingOpacity = 0.7
        config.hidesAtRest = false
        try ConfigStore(url: file).save(config)
        #expect(ConfigStore(url: file).load().config == config)
    }

    /// Everything in the folder except the live file.
    func backups() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent != "config.json" }
    }

    func write(_ text: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test func firstRunIsNotAProblem() {
        #expect(ConfigStore(url: file).load().problem == nil)
    }

    @Test func everyBrokenFileIsKept() throws {
        for text in ["{ first", "{ second"] {
            try write(text)
            let result = ConfigStore(url: file).load()
            #expect(result.config == .default)
            guard case .movedAside(let backup) = result.problem else { Issue.record("no backup reported"); return }
            #expect(try String(contentsOf: backup, encoding: .utf8) == text)
        }
        #expect(try backups().count == 2)
    }

    @Test func aFileThatCannotBeOpenedIsKept() throws {
        try write("precious")
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        guard case .movedAside(let backup) = ConfigStore(url: file).load().problem else {
            Issue.record("no backup reported"); return
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: backup.path)
        #expect(try String(contentsOf: backup, encoding: .utf8) == "precious")
    }

    @Test func aFileThatCannotBeMovedIsReportedAndLeftAlone() throws {
        try write("{ stuck")
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path) }
        #expect(ConfigStore(url: file).load().problem == .couldNotPreserve)
        #expect(try String(contentsOf: file, encoding: .utf8) == "{ stuck")
    }

    @Test func theSameAppIsRecognisedWhereverItsPathCameFrom() {
        let app = LaunchItem.Target.app(bundleID: "com.google.Chrome", path: nil)
        #expect(app.isSame(as: .app(bundleID: "com.google.Chrome", path: "/Applications/Google Chrome.app")))
        #expect(!app.isSame(as: .app(bundleID: "com.apple.Safari", path: nil)))
        #expect(LaunchItem.Target.file(path: "/a").isSame(as: .file(path: "/a")))
        #expect(!LaunchItem.Target.file(path: "/a").isSame(as: .file(path: "/b")))
    }

    @Test func missingFieldsFallBackToDefaults() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data(#"{"items": [], "size": "large"}"#.utf8).write(to: file)
        let config = ConfigStore(url: file).load().config
        #expect(config.items.isEmpty)
        #expect(config.size == .large)
        #expect(config.placement == DockConfig.default.placement)
        #expect(config.hidesAtRest)
    }

    @Test(arguments: [(nil, 5), (9, 9), (0, 1), (40, 9)] as [(Int?, Int)])
    func popupLengthDefaultsToFiveAndStaysInRange(saved: Int?, expected: Int) throws {
        try write(saved.map { #"{"popupLength": \#($0)}"# } ?? "{}")
        #expect(ConfigStore(url: file).load().config.popupLength == expected)
    }

    @Test(arguments: ["file://localhost/etc/passwd", "smb://host/share", "shortcuts://run-shortcut?name=x", "javascript://a/%0aalert(1)"])
    func onlyWebAddressesCountAsWebsites(address: String) {
        #expect(LaunchItem.website(from: address) == nil)
        #expect(!URL(string: address)!.isWebLink)
    }

    @Test func onlyThisMacGetsPlainHTTP() {
        #expect(LaunchItem.website(from: "localhost.example.com")?.target == .website(URL(string: "https://localhost.example.com")!))
        #expect(LaunchItem.website(from: "127.0.0.1.nip.io")?.target == .website(URL(string: "https://127.0.0.1.nip.io")!))
        #expect(LaunchItem.website(from: "127.0.0.1:8080/a")?.target == .website(URL(string: "http://127.0.0.1:8080/a")!))
    }

    @Test func aSavedShortcutWithoutAModifierIsIgnored() throws {
        for (modifiers, isKept) in [(0, false), (Int(HotKey.shift), false), (Int(HotKey.option), true)] {
            try write(#"{"hotKey": {"keyCode": 0, "modifiers": \#(modifiers), "label": "a"}}"#)
            #expect((ConfigStore(url: file).load().config.hotKey != DockConfig.default.hotKey) == isKept)
        }
    }

    @Test func fourSizesWithSmallAsTheDefault() {
        #expect(BarSize.allCases == [.tiny, .small, .medium, .large])
        #expect(DockConfig.default.size == .small)
        #expect(BarSize.small.iconSize == 34)
        let sizes = BarSize.allCases.map(\.iconSize)
        #expect(sizes == sizes.sorted() && Set(sizes).count == 4)
    }

    @Test func typedWebsitesAreTidied() {
        #expect(LaunchItem.website(from: "example.com")?.target == .website(URL(string: "https://example.com")!))
        #expect(LaunchItem.website(from: " http://a.dev/x ")?.target == .website(URL(string: "http://a.dev/x")!))
        #expect(LaunchItem.website(from: "localhost:3000")?.target == .website(URL(string: "http://localhost:3000")!))
        #expect(LaunchItem.website(from: "") == nil)
        #expect(LaunchItem.website(from: "two words") == nil)
        #expect(LaunchItem.website(from: "example.com")?.name == "example.com")
    }
}
