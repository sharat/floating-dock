import Foundation
import ImageIO

/// Finds a website's own icon. Asks only the site and wherever its page says the icon is.
public enum SiteIcon {
    static let mostTries = 6
    private static let mostBytes = 1_000_000

    /// A PNG of at most 256 pixels, or nil if there is no usable icon.
    @concurrent
    public static func download(for address: URL) async -> Data? {
        guard let page = page(for: address) else { return nil }
        let settings = URLSessionConfiguration.ephemeral
        settings.httpCookieStorage = nil
        settings.urlCredentialStorage = nil
        settings.urlCache = nil
        settings.timeoutIntervalForRequest = 10
        settings.timeoutIntervalForResource = 20
        let session = URLSession(configuration: settings, delegate: Guard(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        guard let (html, finalPage) = await load(page, session, cutShort: true) else { return nil }
        var small: (data: Data, width: Int)?
        for url in candidates(in: String(decoding: html, as: UTF8.self), page: finalPage) {
            guard let (data, _) = await load(url, session), let icon = png(from: data) else { continue }
            if icon.width >= 48 { return icon.data }
            if icon.width > small?.width ?? 0 { small = icon }
        }
        return small?.data
    }

    /// The address without anything that could be private: sign-in details, query and fragment.
    static func page(for address: URL) -> URL? {
        guard address.isWebLink, var parts = URLComponents(url: address, resolvingAgainstBaseURL: true) else { return nil }
        (parts.user, parts.password, parts.query, parts.fragment) = (nil, nil, nil, nil)
        return parts.url
    }

    /// Where the icon might be, best first.
    static func candidates(in html: String, page: URL) -> [URL] {
        var found: [(url: URL, size: Int)] = []
        // Stopping at "<" and capping lengths means a broken page can't keep this busy.
        for tag in html.matches(of: /(?i)<link\s[^<>]{1,2000}>/).prefix(200) {
            var values: [String: String] = [:]
            for match in tag.output.matches(of: /([A-Za-z\-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/) {
                values[match.1.lowercased()] = String(match.2 ?? match.3 ?? match.4 ?? "")
            }
            let kinds = (values["rel"] ?? "").lowercased().split(separator: " ")
            let isTouch = kinds.contains { $0.hasPrefix("apple-touch-icon") }
            guard isTouch || kinds.contains("icon"),
                  let link = values["href"]?.replacing("&amp;", with: "&"),
                  let url = URL(string: link, relativeTo: page)?.absoluteURL, isAllowed(url, from: page),
                  url.pathExtension.lowercased() != "svg", values["type"]?.contains("svg") != true else { continue }
            let size = values["sizes"]?.lowercased().split(separator: " ").compactMap { Int($0.prefix { $0 != "x" }) }.max()
            found.append((url, size ?? (isTouch ? 180 : 32)))
        }
        for (path, size) in [("/apple-touch-icon.png", 100), ("/favicon.ico", 0)] {
            if let url = URL(string: path, relativeTo: page)?.absoluteURL { found.append((url, size)) }
        }
        var seen: Set<URL> = []
        return Array(found.enumerated()
            .sorted { ($0.element.size, $1.offset) > ($1.element.size, $0.offset) }
            .map(\.element.url).filter { seen.insert($0).inserted }.prefix(mostTries))
    }

    /// Redraws the image, so what gets saved is never the site's own file.
    static func png(from data: Data) -> (data: Data, width: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        // An .ico holds several sizes.
        let widths = (0..<min(CGImageSourceGetCount(source), 20)).map { index -> Int in
            let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let width = info?[kCGImagePropertyPixelWidth] as? Int ?? 0, height = info?[kCGImagePropertyPixelHeight] as? Int ?? 0
            return max(width, height) <= 4096 ? min(width, height) : 0
        }
        guard let best = widths.indices.max(by: { widths[$0] < widths[$1] }), widths[best] >= 16,
              let image = CGImageSourceCreateThumbnailAtIndex(source, best, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 256,
              ] as CFDictionary) else { return nil }
        let result = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(result, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? (result as Data, image.width) : nil
    }

    /// Plain http only to the site itself, so a page can't point the app at something else on your network.
    private static func isAllowed(_ url: URL, from page: URL) -> Bool {
        url.scheme?.lowercased() == "https" || (url.isWebLink && url.host() == page.host() && url.port == page.port)
    }

    private static func load(_ url: URL, _ session: URLSession, cutShort: Bool = false) async -> (Data, URL)? {
        guard let (bytes, response) = try? await session.bytes(from: url), let final = response.url else { return nil }
        defer { bytes.task.cancel() }
        // A page that wants a sign-in can still have an icon in the usual place.
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return cutShort ? (Data(), final) : nil }
        var data = Data()
        do {
            for try await byte in bytes {
                if data.count == mostBytes {
                    if cutShort { break }
                    return nil
                }
                data.append(byte)
            }
        } catch { return nil }
        return (data, final)
    }

    /// Never signs in anywhere, and follows redirects under the same rule as icon links.
    private final class Guard: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
                ? (.performDefaultHandling, nil) : (.rejectProtectionSpace, nil)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            guard let from = response.url, let to = request.url, isAllowed(to, from: from) else { return nil }
            return request
        }
    }
}
