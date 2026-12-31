import AVFoundation
import CoreImage
import Foundation
import Vision

// Inspect native simulator recordings with the seeded 138 startup fixture.
// Arguments after the movie are approximate launch offsets in video time.
// Output is relative to the first full-screen launch surface, independently
// of XCTest accessibility queries or application diagnostic clocks.
guard CommandLine.arguments.count > 2 else {
    print("Usage: swift measure_startup_frames.swift Interaction.mp4 launchOffset...")
    exit(1)
}
let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let readerContext = CIContext(options: [.cacheIntermediates: false])

func recordedFrames(near offset: Double, inspect: (CGImage, Double) -> Bool) async throws {
    guard let track = try await asset.loadTracks(withMediaType: .video).first else { return }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
    output.alwaysCopiesSampleData = false
    reader.add(output)
    reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, offset - 1.2), preferredTimescale: 600),
                                  duration: CMTime(seconds: 4.9, preferredTimescale: 600))
    guard reader.startReading() else { return }
    defer { reader.cancelReading() }
    var last = -Double.infinity
    while let sample = output.copyNextSampleBuffer() {
        let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
        if time < max(0, offset - 1.2) || time - last < 0.045 { continue }
        guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
        let image = CIImage(cvPixelBuffer: buffer)
        let scale = 525 / image.extent.width
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let frame = readerContext.createCGImage(scaled, from: scaled.extent) else { continue }
        last = time
        if !inspect(frame, time) { break }
    }
}

func likelyAppSurface(_ frame: CGImage) -> Bool {
    // The neutral full-screen launch surface covers all four edges.
    // Sample away from the status bar and primary feed content.
    let samples = [(0.035, 0.17), (0.965, 0.18), (0.04, 0.58), (0.965, 0.57)]
    return samples.filter { x, y in
        let point = CGRect(x: Int(Double(frame.width) * x), y: Int(Double(frame.height) * y), width: 2, height: 2)
        guard let corner = frame.cropping(to: point),
              let pixel = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
        pixel.draw(corner, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        guard let data = pixel.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let colors = [Int(data[0]), Int(data[1]), Int(data[2])]
        return colors.min()! > 202 && colors.max()! - colors.min()! < 19
    }.count >= 3
}

func feedText(_ frame: CGImage) -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .fast
    request.usesLanguageCorrection = false
    request.regionOfInterest = CGRect(x: 0.145, y: 0.48, width: 0.80, height: 0.34)
    do {
        try VNImageRequestHandler(cgImage: frame).perform([request])
        return request.results?.compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: " ").lowercased() ?? ""
    } catch {
        return ""
    }
}

func milliseconds(_ end: Double?, from start: Double) -> Int? {
    end.map { Int((($0 - start) * 1000).rounded()) }
}

for offset in CommandLine.arguments.dropFirst(2).compactMap(Double.init) {
    var launch: Double?
    var cached: Double?
    var shared: Double?
    try await recordedFrames(near: offset) { frame, time in
        guard likelyAppSurface(frame) else {
            if cached != nil { return false }
            launch = nil
            return true
        }
        let text = feedText(frame)
        let showsCached = text.contains("newer personal entry")
        if launch == nil && !showsCached { launch = time }
        if launch != nil && cached == nil && showsCached { cached = time }
        if cached != nil && text.contains("shared conversation") {
            shared = time
            return false
        }
        return true
    }
    if let launch, let cached, let cachedMs = milliseconds(cached, from: launch) {
        let sharedMs = milliseconds(shared, from: launch).map(String.init) ?? "unmeasured"
        print(String(format: "%.3f\t%.3f\t%d\t%@", launch, cached, cachedMs, sharedMs))
    } else {
        print("unmeasured\tunmeasured\tunmeasured\tunmeasured")
    }
}
