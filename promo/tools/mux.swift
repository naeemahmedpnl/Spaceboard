// Puts an audio file under a video without re-encoding either (AVFoundation passthrough).
// usage: swift tools/mux.swift <video.mp4> <audio.m4a> <out.mp4>
import AVFoundation
let a = CommandLine.arguments
let video = AVURLAsset(url: URL(fileURLWithPath: a[1])), audio = AVURLAsset(url: URL(fileURLWithPath: a[2]))
let out = URL(fileURLWithPath: a[3]); try? FileManager.default.removeItem(at: out)
let sem = DispatchSemaphore(value: 0)
Task {
    let comp = AVMutableComposition()
    let vt = try await video.loadTracks(withMediaType: .video)[0], at = try await audio.loadTracks(withMediaType: .audio)[0]
    let dur = try await video.load(.duration)
    let cv = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    try cv.insertTimeRange(CMTimeRange(start: .zero, duration: dur), of: vt, at: .zero)
    let ca = comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!
    let adur = try await audio.load(.duration)
    try ca.insertTimeRange(CMTimeRange(start: .zero, duration: CMTimeMinimum(dur, adur)), of: at, at: .zero)
    let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough)!
    try await ex.export(to: out, as: .mp4)
    print("video \(dur.seconds) s, audio \(adur.seconds) s -> \(out.path)")
    sem.signal()
}
sem.wait()
