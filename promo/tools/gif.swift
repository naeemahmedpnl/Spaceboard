// Makes an animated GIF preview from a video (AVFoundation + ImageIO, no ffmpeg).
// usage: swift promo/tools/gif.swift <in.mp4> <out.gif> [width=360] [fps=12]
import AVFoundation
import ImageIO
import UniformTypeIdentifiers
let a = CommandLine.arguments
let width = a.count > 3 ? Double(a[3])! : 360, fps = a.count > 4 ? Double(a[4])! : 12
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let gen = AVAssetImageGenerator(asset: asset)
gen.maximumSize = CGSize(width: width, height: width * 16 / 9)
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
let sem = DispatchSemaphore(value: 0)
Task {
    let dur = try! await asset.load(.duration).seconds
    let n = Int(dur * fps)
    let out = URL(fileURLWithPath: a[2])
    let dst = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, n, nil)!
    CGImageDestinationSetProperties(dst, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    let frameProps = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps, kCGImagePropertyGIFUnclampedDelayTime: 1 / fps]] as CFDictionary
    for i in 0..<n {
        let img = try! await gen.image(at: CMTime(seconds: Double(i) / fps, preferredTimescale: 600)).image
        CGImageDestinationAddImage(dst, img, frameProps)
    }
    print(CGImageDestinationFinalize(dst) ? "wrote \(n) frames to \(out.path)" : "failed")
    sem.signal()
}
sem.wait()
