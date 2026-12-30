import CoreGraphics
import Foundation
import ImageIO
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

    @Test func unsafeAddressesAreIgnored() {
        let html = ["file:///etc/passwd", "http://192.168.0.1/admin.png", "data:image/png;base64,AAAA", "javascript:x"]
            .map { "<link rel=\"icon\" sizes=\"512x512\" href=\"\($0)\">" }.joined()
        #expect(found(html).count == 2)
    }

    @Test func hostilePagesStayCheap() {
        #expect(found(String(repeating: "<link ", count: 80_000)).count == 2)
        #expect(found((0..<500).map { "<link rel=icon href=/\($0).png>" }.joined()).count <= SiteIcon.mostTries)
    }

    @Test func privatePartsOfTheAddressAreNotSent() {
        let url = URL(string: "https://me:secret@example.com:8443/a/b?token=abc#part")!
        #expect(SiteIcon.page(for: url)?.absoluteString == "https://example.com:8443/a/b")
        #expect(SiteIcon.page(for: URL(string: "file:///tmp")!) == nil)
    }

    @Test func imagesAreRedrawnAsSmallPNGs() throws {
        let context = try #require(CGContext(data: nil, width: 900, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(file, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(file))
        let icon = try #require(SiteIcon.png(from: data as Data))
        #expect(icon.width == 256)
        #expect(icon.data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(SiteIcon.png(from: Data("<html>Not found</html>".utf8)) == nil)
    }
}
