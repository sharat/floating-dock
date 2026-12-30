import Foundation
import Testing
@testable import DockCore

struct SiteIconTests {
    let page = URL(string: "https://example.com/docs/start")!

    func found(_ html: String) -> [String] {
        SiteIcon.candidates(in: html, page: page).map(\.absoluteString)
    }

    @Test func biggestIconComesFirst() {
        let html = """
        <link rel="shortcut icon" href="/small.ico">
        <LINK sizes='192x192' href='big.png' rel='icon'>
        <link href=https://cdn.example.net/touch.png?a=1&amp;b=2 rel=apple-touch-icon>
        """
        #expect(found(html) == [
            "https://example.com/docs/big.png", "https://cdn.example.net/touch.png?a=1&b=2",
            "https://example.com/apple-touch-icon.png", "https://example.com/small.ico", "https://example.com/favicon.ico",
        ])
    }

    @Test func usualPlacesAreTriedWhenThePageNamesNone() {
        let usual = ["https://example.com/apple-touch-icon.png", "https://example.com/favicon.ico"]
        #expect(found("") == usual)
        #expect(found(#"<link rel="stylesheet" href="/icon.css"><link rel="mask-icon" href="/mask.png"><link rel="icon" href="/logo.svg">"#) == usual)
    }

    @Test func oddAddressesAreIgnored() {
        let html = ["file:///etc/passwd", "data:image/png;base64,AAAA", "javascript:x"]
            .map { "<link rel=\"icon\" sizes=\"512x512\" href=\"\($0)\">" }.joined()
        #expect(found(html).count == 2)
    }

    @Test(.timeLimit(.minutes(1))) func hostilePagesStayCheap() {
        let start = ContinuousClock.now
        #expect(found(String(repeating: "<link ", count: 160_000)).count == 2)
        #expect(found(String(repeating: "<link icon " + String(repeating: "a", count: 980) + ">", count: 1000)).count == 2)
        #expect(found(String(repeating: "<link icon " + String(repeating: "a=\"", count: 325) + ">", count: 1000)).count == 2)
        #expect(found(String(repeating: "<link icon a" + String(repeating: " ", count: 980) + ">", count: 1000)).count == 2)
        #expect(found((0..<500).map { "<link rel=icon href=/\($0).png>" }.joined()).count <= SiteIcon.mostTries)
        #expect(ContinuousClock.now - start < .seconds(10))
    }

    @Test func onlyTheFrontPageIsAskedFor() {
        let url = URL(string: "https://me:secret@example.com:8443/confirm/abc?token=abc#part")!
        #expect(SiteIcon.frontPage(of: url)?.absoluteString == "https://example.com:8443/")
        #expect(SiteIcon.frontPage(of: URL(string: "http://[::1]:3000/a")!)?.absoluteString == "http://[::1]:3000/")
        #expect(SiteIcon.frontPage(of: URL(string: "file:///tmp")!) == nil)
    }

    @Test(arguments: [
        "0.0.0.0", "10.1.2.3", "100.100.1.1", "127.0.0.1", "169.254.169.254", "172.31.0.1", "192.168.1.1", "198.18.0.1",
        "224.0.0.1", "255.255.255.255", "::", "::1", "::ffff:192.168.1.1", "fe80::1", "fe80::1%en0", "fd00::1", "ff02::1",
        "2002:c0a8:0101::1", "2001:0:1::1", "64:ff9b::10.0.0.1", "", "example.com",
    ]) func privateAddressesAreRecognised(address: String) {
        #expect(!SiteIcon.isPublic(address: address))
    }

    @Test(arguments: ["1.1.1.1", "100.63.0.1", "172.32.0.1", "192.0.66.1", "2606:4700:4700::1111", "64:ff9b::1.1.1.1"])
    func publicAddressesAreRecognised(address: String) {
        #expect(SiteIcon.isPublic(address: address))
    }

    /// Every one of these is refused without a lookup leaving this Mac.
    @Test(arguments: [
        "https://localhost/a.png", "https://127.0.0.1/", "https://127.1/", "https://2130706433/", "https://0x7f000001/",
        "https://192.168.0.1/admin", "https://[::1]/", "https://[::ffff:10.0.0.1]/", "http://1.1.1.1/a.png",
        "https://1.1.1.1:8443/", "https://user:pass@1.1.1.1/", "http://example.com/a.png", "ftp://example.com/a.png",
    ]) func pagesCannotAimTheAppElsewhere(address: String) async throws {
        #expect(await !SiteIcon.mayContact(try #require(URL(string: address)), for: page))
    }

    @Test func theSiteItselfIsAllowed() async throws {
        #expect(await SiteIcon.mayContact(URL(string: "https://EXAMPLE.com/a.png")!, for: page))
        #expect(await SiteIcon.mayContact(URL(string: "https://1.1.1.1/a.png")!, for: page))
        let local = try #require(URL(string: "http://localhost:3000/"))
        #expect(await SiteIcon.mayContact(URL(string: "http://localhost:3000/a.png")!, for: local))
        #expect(await !SiteIcon.mayContact(URL(string: "http://localhost:631/")!, for: local))
    }

    @Test func onlyCommonImagesAreDecoded() {
        #expect(SiteIcon.isKnownImage(Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0])))
        #expect(SiteIcon.isKnownImage(Data([0xFF, 0xD8, 0xFF, 0xE0])))
        for other in ["", "GIF89a", "RIFF0000WEBP", "II*\0", "%PDF-1.7", "<svg>", "<html>"] {
            #expect(!SiteIcon.isKnownImage(Data(other.utf8)))
        }
    }

    @Test func repliesOfTheWrongSizeAreRefused() {
        #expect(SiteIcon.Pixels(side: 16, bytes: Data(count: 1024)) != nil)
        #expect(SiteIcon.Pixels(side: 16, bytes: Data(count: 1023)) == nil)
        #expect(SiteIcon.Pixels(side: 257, bytes: Data(count: 257 * 257 * 4)) == nil)
        #expect(SiteIcon.Pixels(side: 0, bytes: Data()) == nil)
    }
}
