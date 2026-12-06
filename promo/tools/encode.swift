// Encodes a PNG sequence to H.264 MP4 with AVFoundation, and prints simple picture checks:
// flat frames (luma std-dev < 4) and the end hold (trailing frames that do not change).
// usage: swift encode.swift <framesDir> <out.mp4> [fps=30]
import AVFoundation
import AppKit
let args = CommandLine.arguments
let dir = URL(fileURLWithPath: args[1]), outURL = URL(fileURLWithPath: args[2])
let fps = Int32(args.count > 3 ? Int(args[3])! : 30)
let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".png") }.sorted()
try? FileManager.default.removeItem(at: outURL)
let W = 1080, H = 1920
let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
  AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: W, AVVideoHeightKey: H,
  AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 16_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                    AVVideoMaxKeyFrameIntervalKey: 30],
  AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                              AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]])
input.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
  kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H])
writer.add(input); writer.startWriting(); writer.startSession(atSourceTime: .zero)
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
var prevSmall: [UInt8]? = nil, flat: [Int] = [], diffs: [Double] = []
for (i, f) in files.enumerated() {
  autoreleasepool {
    let src = CGImageSourceCreateWithURL(dir.appendingPathComponent(f) as CFURL, nil)!
    let img = CGImageSourceCreateImageAtIndex(src, 0, nil)!
    var pb: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    let buf = pb!; CVPixelBufferLockBaseAddress(buf, [])
    let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buf), width: W, height: H, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buf),
                        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
    CVPixelBufferUnlockBaseAddress(buf, [])
    while !input.isReadyForMoreMediaData { usleep(2000) }
    adaptor.append(buf, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps))
    // 135x240 luma thumbnail for the checks
    var small = [UInt8](repeating: 0, count: 135 * 240)
    let g = CGContext(data: &small, width: 135, height: 240, bitsPerComponent: 8, bytesPerRow: 135, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    g.interpolationQuality = .medium; g.draw(img, in: CGRect(x: 0, y: 0, width: 135, height: 240))
    let mean = small.reduce(0.0) { $0 + Double($1) } / Double(small.count)
    let sd = sqrt(small.reduce(0.0) { $0 + pow(Double($1) - mean, 2) } / Double(small.count))
    if sd < 4 { flat.append(i) }
    if let p = prevSmall { diffs.append(zip(p, small).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(small.count)) }
    prevSmall = small
  }
}
input.markAsFinished()
let sem = DispatchSemaphore(value: 0); writer.finishWriting { sem.signal() }; sem.wait()
var hold = 0; for d in diffs.reversed() { if d < 0.05 { hold += 1 } else { break } }
var longestFlat = 0, run = 0, last = -2
for i in flat { run = (i == last + 1) ? run + 1 : 1; longestFlat = max(longestFlat, run); last = i }
let motion = diffs.sorted()
print("frames \(files.count)  duration \(Double(files.count) / Double(fps)) s  status \(writer.status.rawValue) \(writer.error?.localizedDescription ?? "")")
print("flat frames (luma sd<4): \(flat.count), longest run \(longestFlat)")
print("end hold (trailing unchanged frames): \(hold) = \(String(format: "%.2f", Double(hold) / Double(fps))) s")
print(String(format: "frame-to-frame change (mean abs luma, 0-255): median %.2f  p25 %.2f  p75 %.2f", motion[motion.count / 2], motion[motion.count / 4], motion[motion.count * 3 / 4]))
var still = 0, longestStill = 0, at = 0
for (i, d) in diffs.enumerated() { if d < 0.05 { still += 1; if still > longestStill { longestStill = still; at = i + 1 - still } } else { still = 0 } }
print("longest unchanged run: \(longestStill) frames starting at frame \(at)")
