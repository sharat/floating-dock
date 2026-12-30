import Foundation
import Testing
@testable import DockCore

struct LaunchItemTests {
    @Test func onlyAppsCanBeOpen() {
        let running: Set = ["com.google.Chrome", "com.apple.finder"]
        let isOpen = { (target: LaunchItem.Target) in LaunchItem(name: "Item", target: target).isOpen(among: running) }
        #expect(isOpen(.app(bundleID: "com.google.Chrome", path: nil)))
        #expect(isOpen(.app(bundleID: "com.google.Chrome", path: "/Somewhere/Else.app")))
        #expect(!isOpen(.app(bundleID: "com.microsoft.teams2", path: nil)))
        #expect(!isOpen(.website(URL(string: "https://www.google.com/chrome")!)))
        #expect(!isOpen(.file(path: "/Applications/Google Chrome.app")))
    }
}
