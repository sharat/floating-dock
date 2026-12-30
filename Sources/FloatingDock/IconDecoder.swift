import CoreGraphics
import DockCore
import Foundation
import ImageIO

/// Decodes images from the internet in a separate process that can't reach files, the network or other
/// programs, and is killed if it takes too long. Even an image that takes over the decoder gets nothing,
/// and all it can hand back is a small grid of pixels.
nonisolated enum IconDecoder {
    /// Starts this same app as the helper instead of showing anything.
    static let argument = "--decode-icon"
    private static let reply = 1 + SiteIcon.Pixels.sides.upperBound * SiteIcon.Pixels.sides.upperBound * 4

    @concurrent
    static func decode(_ image: Data) async -> SiteIcon.Pixels? {
        guard let program = Bundle.main.executableURL else { return nil }
        let helper = Process(), input = Pipe(), output = Pipe()
        helper.executableURL = program
        helper.arguments = [argument]
        helper.environment = [:]
        helper.standardInput = input
        helper.standardOutput = output
        helper.standardError = FileHandle.nullDevice
        // If the helper dies early, writing to it should fail rather than end the app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        guard (try? helper.run()) != nil else { return nil }
        let id = helper.processIdentifier
        let limit = DispatchWorkItem { if helper.isRunning { kill(id, SIGKILL) } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: limit)
        defer { limit.cancel() }

        try? input.fileHandleForWriting.write(contentsOf: image)
        try? input.fileHandleForWriting.close()
        var answer = Data()
        while answer.count <= reply, let more = try? output.fileHandleForReading.read(upToCount: reply + 1 - answer.count), !more.isEmpty {
            answer += more
        }
        if answer.count > reply { kill(id, SIGKILL) }
        helper.waitUntilExit()
        guard helper.terminationReason == .exit, helper.terminationStatus == 0, let side = answer.first else { return nil }
        return SiteIcon.Pixels(side: Int(side) + 1, bytes: answer.dropFirst())
    }

    /// The helper's whole life: read, lock down, decode, reply.
    static func runHelper() -> Never {
        guard let image = try? FileHandle.standardInput.read(upToCount: SiteIcon.mostBytes + 1),
              image.count <= SiteIcon.mostBytes else { exit(1) }
        _ = Bundle.main.infoDictionary // ImageIO wants this, and can't read it once locked down.
        guard sandbox_init("(version 1)(deny default)", 0, nil) == 0, let pixels = pixels(from: image) else { exit(1) }
        try? FileHandle.standardOutput.write(contentsOf: [UInt8(pixels.side - 1)] + pixels.bytes)
        exit(0)
    }

    private static func pixels(from data: Data) -> SiteIcon.Pixels? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              ["public.png", "public.jpeg", "com.microsoft.ico"].contains(CGImageSourceGetType(source) as String?) else { return nil }
        // An .ico holds several sizes.
        let sizes = (0..<min(CGImageSourceGetCount(source), 20)).map { index -> Int in
            let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            let width = info?[kCGImagePropertyPixelWidth] as? Int ?? 0, height = info?[kCGImagePropertyPixelHeight] as? Int ?? 0
            return max(width, height) <= 4096 ? min(width, height) : 0
        }
        let most = SiteIcon.Pixels.sides.upperBound
        guard let best = sizes.indices.max(by: { sizes[$0] < sizes[$1] }), sizes[best] >= SiteIcon.Pixels.sides.lowerBound,
              let image = CGImageSourceCreateThumbnailAtIndex(source, best, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: most,
              ] as CFDictionary) else { return nil }
        let side = min(max(image.width, image.height), most)
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.draw(image, in: CGRect(x: (side - image.width) / 2, y: (side - image.height) / 2, width: image.width, height: image.height))
        guard let drawn = context.data else { return nil }
        return SiteIcon.Pixels(side: side, bytes: Data(bytes: drawn, count: side * side * 4))
    }
}

extension SiteIcon.Pixels {
    /// Written by this app from bare pixels, so nothing of the site's file is kept.
    nonisolated var png: Data? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        let result = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(result, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? result as Data : nil
    }
}

/// From libsandbox. Swift can't import it, but it is what browsers use to lock down their own helpers.
@_silgen_name("sandbox_init")
private nonisolated func sandbox_init(_ profile: UnsafePointer<CChar>, _ flags: UInt64,
                                      _ error: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32
