import Foundation

/// Finds a website's own icon. Everything a site sends is treated as hostile: see SECURITY.md.
public enum SiteIcon {
    /// Square, premultiplied RGBA, four bytes a pixel.
    public struct Pixels: Equatable, Sendable {
        public static let sides = 16...256
        public let side: Int
        public let bytes: Data

        /// Nil unless there are exactly enough bytes for a sensible size.
        public init?(side: Int, bytes: Data) {
            guard Self.sides.contains(side), bytes.count == side * side * 4 else { return nil }
            self.side = side
            self.bytes = bytes
        }
    }

    public static let mostBytes = 1_000_000
    static let mostTries = 6

    /// `decode` gets bytes straight from the internet, so it must be isolated.
    public static func download(for address: URL, decode: @escaping @Sendable (Data) async -> Pixels?) async -> Pixels? {
        let work = Task { await find(address, decode) }
        let deadline = Task {
            try await Task.sleep(for: .seconds(30))
            work.cancel()
        }
        defer { deadline.cancel() }
        return await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }

    @concurrent
    private static func find(_ address: URL, _ decode: @Sendable (Data) async -> Pixels?) async -> Pixels? {
        guard let page = frontPage(of: address) else { return nil }
        let settings = URLSessionConfiguration.ephemeral
        settings.httpCookieAcceptPolicy = .never
        settings.httpShouldSetCookies = false
        settings.httpCookieStorage = nil
        settings.urlCredentialStorage = nil
        settings.urlCache = nil
        settings.timeoutIntervalForRequest = 10
        settings.timeoutIntervalForResource = 15
        let session = URLSession(configuration: settings, delegate: Guard(page: page), delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        guard let (html, finalPage) = await load(page, session, isPage: true) else { return nil }
        var best: Pixels?
        for url in candidates(in: String(decoding: html, as: UTF8.self), page: finalPage) {
            guard !Task.isCancelled else { break }
            guard await mayContact(url, for: page), let (data, _) = await load(url, session, isPage: false),
                  isKnownImage(data), let icon = await decode(data) else { continue }
            if icon.side > best?.side ?? 0 { best = icon }
            if icon.side >= 48 { break }
        }
        return best
    }

    // MARK: What is asked for

    /// Only ever the front page. The full address could hold a token, or do something when it is opened.
    static func frontPage(of address: URL) -> URL? {
        guard address.isWebLink, let host = address.host(), !host.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = address.scheme?.lowercased()
        parts.percentEncodedHost = URLComponents(url: address, resolvingAgainstBaseURL: true)?.percentEncodedHost
        parts.port = address.port
        parts.path = "/"
        return parts.url
    }

    /// Where the icon might be, best first.
    static func candidates(in html: String, page: URL) -> [URL] {
        var found: [(url: URL, size: Int)] = []
        // Stopping at "<" and capping lengths means a broken page can't keep this busy.
        let tags = html.matches(of: /(?i)<link\s[^<>]{1,1000}>/).lazy
            .map(\.output).filter { $0.range(of: "icon", options: .caseInsensitive) != nil }.prefix(20)
        for tag in tags {
            var values: [String: String] = [:]
            for match in tag.matches(of: /\b([A-Za-z\-]{1,20})\s{0,5}=\s{0,5}(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/) {
                values[match.1.lowercased()] = String(match.2 ?? match.3 ?? match.4 ?? "")
            }
            let kinds = (values["rel"] ?? "").lowercased().split(separator: " ")
            let isTouch = kinds.contains { $0.hasPrefix("apple-touch-icon") }
            guard isTouch || kinds.contains("icon"),
                  let link = values["href"]?.replacing("&amp;", with: "&"),
                  let url = URL(string: link, relativeTo: page)?.absoluteURL, url.isWebLink,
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

    /// PNG, JPEG and ICO only. Rarer formats have had the worst decoder bugs.
    static func isKnownImage(_ data: Data) -> Bool {
        [[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A], [0xFF, 0xD8, 0xFF], [0, 0, 1, 0]].contains { data.starts(with: $0) }
    }

    // MARK: Who is asked

    /// The site itself, or a public server over https. A page can't aim the app at your own network.
    static func mayContact(_ url: URL, for page: URL) async -> Bool {
        guard url.isWebLink, url.user == nil, url.password == nil, let host = url.host()?.lowercased() else { return false }
        let isSecure = url.scheme?.lowercased() == "https"
        if host == page.host()?.lowercased() {
            return isSecure || (page.scheme == "http" && url.port == page.port)
        }
        guard isSecure, url.port == nil || url.port == 443 else { return false }
        return await isPublic(host: host)
    }

    /// Checked before connecting. If the name then moved to a private address, that server would still
    /// need a valid certificate for the name, so the connection would fail.
    @concurrent
    private static func isPublic(host: String) async -> Bool {
        var hints = addrinfo(), list: UnsafeMutablePointer<addrinfo>?
        hints.ai_socktype = SOCK_STREAM
        guard getaddrinfo(host, "443", &hints, &list) == 0 else { return false }
        defer { freeaddrinfo(list) }
        let addresses = sequence(first: list, next: { $0?.pointee.ai_next }).compactMap { $0?.pointee }.map { info -> String in
            var name = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(info.ai_addr, info.ai_addrlen, &name, socklen_t(name.count), nil, 0, NI_NUMERICHOST) == 0 else { return "" }
            return String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
        }
        return !addresses.isEmpty && addresses.allSatisfy(isPublic(address:))
    }

    /// Whether a numeric address is on the open internet. Anything unusual counts as private.
    static func isPublic(address: String) -> Bool {
        var four = in_addr(), six = in6_addr()
        if inet_pton(AF_INET, address, &four) == 1 {
            let part = withUnsafeBytes(of: four) { Array($0) }
            return switch (part[0], part[1]) {
            case (0, _), (10, _), (127, _), (224..., _): false
            case (100, 64...127), (169, 254), (172, 16...31), (192, 168), (198, 18...19): false
            case (192, 0): part[2] != 0
            default: true
            }
        }
        guard inet_pton(AF_INET6, address, &six) == 1 else { return false }
        let part = withUnsafeBytes(of: six) { Array($0) }
        // How networks without IPv4 reach IPv4 addresses.
        if part.starts(with: [0, 0x64, 0xFF, 0x9B, 0, 0, 0, 0, 0, 0, 0, 0]) {
            return isPublic(address: part[12...].map(String.init).joined(separator: "."))
        }
        // Global addresses, less two kinds that can wrap a private one.
        return part[0] & 0xE0 == 0x20 && !part.starts(with: [0x20, 0x02]) && !part.starts(with: [0x20, 0x01, 0, 0])
    }

    // MARK: Asking

    private static func load(_ url: URL, _ session: URLSession, isPage: Bool) async -> (Data, URL)? {
        guard let (bytes, response) = try? await session.bytes(from: url), let final = response.url else { return nil }
        defer { bytes.task.cancel() }
        // A page that wants a sign-in can still have an icon in the usual place.
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return isPage ? (Data(), final) : nil }
        var data = Data()
        do {
            for try await byte in bytes {
                if data.count == mostBytes {
                    if isPage { break }
                    return nil
                }
                data.append(byte)
            }
        } catch { return nil }
        return (data, final)
    }

    private final class Guard: NSObject, URLSessionTaskDelegate {
        private let page: URL
        init(page: URL) { self.page = page }

        /// Never signs in, to a site or a proxy.
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        didReceive challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
                ? (.performDefaultHandling, nil) : (.cancelAuthenticationChallenge, nil)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? {
            guard let url = request.url, await mayContact(url, for: page) else { return nil }
            return request
        }
    }
}
