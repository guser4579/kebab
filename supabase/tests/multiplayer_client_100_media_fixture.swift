import AppKit
import AVFoundation

guard CommandLine.arguments.count == 2 else {
    fatalError("Pass an empty directory to receive the synthetic media")
}
let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32,
    bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB,
    bytesPerRow: 0, bitsPerPixel: 0)!
for y in 0..<32 {
    for x in 0..<32 {
        image.setColor(x + y < 30 ? NSColor(red: 0.1, green: 0.6, blue: 0.65, alpha: 1) : NSColor(red: 0.9, green: 0.5, blue: 0.15, alpha: 1), atX: x, y: y)
    }
}
try image.representation(using: .jpeg, properties: [.compressionFactor: 0.82])!.write(to: directory.appendingPathComponent("sample.jpg"))
let target = directory.appendingPathComponent("sample.mp4")
let writer = try AVAssetWriter(outputURL: target, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 32, AVVideoHeightKey: 32
])
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
writer.add(input)
guard writer.startWriting() else { fatalError("Could not start the test video") }
writer.startSession(atSourceTime: .zero)
var buffer: CVPixelBuffer?
CVPixelBufferCreate(nil, 32, 32, kCVPixelFormatType_32BGRA, nil, &buffer)
guard let buffer else { fatalError("No pixel buffer") }
CVPixelBufferLockBaseAddress(buffer, [])
let frame = CVPixelBufferGetBaseAddress(buffer)!
memset(frame, 112, CVPixelBufferGetDataSize(buffer))
CVPixelBufferUnlockBaseAddress(buffer, [])
guard adaptor.append(buffer, withPresentationTime: .zero) else { fatalError("Test video frame rejected") }
input.markAsFinished()
writer.endSession(atSourceTime: CMTime(value: 6, timescale: 30))
let finished = DispatchSemaphore(value: 0)
writer.finishWriting { finished.signal() }
finished.wait()
guard writer.status == .completed else { fatalError("Test video incomplete") }
