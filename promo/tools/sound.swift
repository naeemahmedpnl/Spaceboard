// Synthesizes the reel's soundtrack (music bed + sound effects) to a 48 kHz stereo WAV.
// Every sound is placed on a frame from the film's window.__events (30 fps). Deterministic: same input, same bytes.
// build + run: swiftc -O tools/sound.swift -o tools/sound && tools/sound audio/mix.wav
import Foundation

let SR = 48000.0, DUR = 20.0, N = Int(SR * DUR), FPS = 30.0
var L = [Double](repeating: 0, count: N), R = L, SL = L, SRt = L   // dry and reverb-send buses
func at(_ f: Double) -> Int { Int((f / FPS * SR).rounded()) }
var seed: UInt64 = 0x9E3779B97F4A7C15
func noise() -> Double { seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; return Double(seed % 2_000_001) / 1_000_000 - 1 }
func mtof(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }
func put(_ i: Int, _ v: Double, pan: Double = 0, send: Double = 0) {
    guard i >= 0, i < N else { return }
    let a = (pan + 1) * .pi / 4, gl = cos(a) * 1.4142, gr = sin(a) * 1.4142
    L[i] += v * gl; R[i] += v * gr
    if send > 0 { SL[i] += v * gl * send; SRt[i] += v * gr * send }
}

// ---------- instruments ----------
func kick(_ f: Double, _ g: Double) {
    let s = at(f); var ph = 0.0
    for k in 0..<Int(0.4 * SR) { let t = Double(k) / SR
        ph += 2 * .pi * (44 + 80 * exp(-t / 0.028)) / SR
        put(s + k, g * (sin(ph) * exp(-t / 0.13) + 0.25 * noise() * exp(-t / 0.002))) }
}
func hat(_ f: Double, _ g: Double) {
    let s = at(f); var prev = 0.0
    for k in 0..<Int(0.08 * SR) { let t = Double(k) / SR; let n = noise(); let hp = n - prev; prev = n
        put(s + k, g * hp * exp(-t / 0.016), pan: 0.25) }
}
func tick(_ f: Double, _ hz: Double, _ g: Double, pan: Double = 0) {
    let s = at(f)
    for k in 0..<Int(0.06 * SR) { let t = Double(k) / SR
        put(s + k, g * sin(2 * .pi * hz * t) * exp(-t / 0.011) * min(1, t / 0.0008), pan: pan, send: 0.15) }
}
func bell(_ f: Double, _ m: Double, _ g: Double, pan: Double = 0, send: Double = 0.5, decay: Double = 0.7) {
    let s = at(f), hz = mtof(m)
    let parts: [(Double, Double)] = [(1, 1), (2, 0.28), (2.76, 0.16), (5.4, 0.06)]
    for k in 0..<Int(2.2 * SR) { let t = Double(k) / SR; var v = 0.0
        for (i, p) in parts.enumerated() { v += p.1 * sin(2 * .pi * hz * p.0 * t) * exp(-t / (decay / (1 + Double(i) * 0.9))) }
        put(s + k, g * v * min(1, t / 0.002), pan: pan, send: send) }
}
func tok(_ f: Double, _ g: Double, pan: Double = 0) {
    let s = at(f); var ph = 0.0, lp = 0.0
    for k in 0..<Int(0.25 * SR) { let t = Double(k) / SR
        ph += 2 * .pi * (470 + 260 * exp(-t / 0.012)) / SR
        lp += 0.25 * (noise() - lp)
        put(s + k, g * (sin(ph) * exp(-t / 0.045) + 0.5 * lp * exp(-t / 0.004)), pan: pan, send: 0.25) }
}
func click(_ f: Double, _ g: Double) {
    let s = at(f)
    for k in 0..<Int(0.05 * SR) { let t = Double(k) / SR
        put(s + k, g * (noise() * exp(-t / 0.0015) + 0.6 * sin(2 * .pi * 2100 * t) * exp(-t / 0.008)), send: 0.1) }
}
func thump(_ f: Double, _ g: Double) {
    let s = at(f); var ph = 0.0
    for k in 0..<Int(0.9 * SR) { let t = Double(k) / SR
        ph += 2 * .pi * (38 + 45 * exp(-t / 0.05)) / SR
        put(s + k, g * sin(ph) * exp(-t / 0.28) * min(1, t / 0.003), send: 0.2) }
}
/// Band-passed noise whose centre sweeps f0 -> f1 (exponential) and pan p0 -> p1; the envelope peaks at `peak` (0-1).
func whoosh(_ f0f: Double, _ f1f: Double, _ g: Double, _ hz0: Double, _ hz1: Double, pan0: Double = -0.3, pan1: Double = 0.3, peak: Double = 0.7, q: Double = 1.4) {
    let s = at(f0f), n = at(f1f) - s; var low = 0.0, band = 0.0
    for k in 0..<n { let u = Double(k) / Double(n)
        let fc = hz0 * pow(hz1 / hz0, u), F = 2 * sin(.pi * min(fc, 9000) / SR)
        let x = noise(); low += F * band; let high = x - low - band / q; band += F * high
        let env = u < peak ? pow(u / peak, 2) : pow((1 - u) / (1 - peak), 1.6)
        put(s + k, g * band * env, pan: pan0 + (pan1 - pan0) * u, send: 0.3) }
}
/// A sustained chord voice: sine + soft harmonics, slow attack/release, slight detune for width.
func padNote(_ f0f: Double, _ f1f: Double, _ m: Double, _ g: Double, pan: Double) {
    let s = at(f0f), e = at(f1f), rel = Int(0.9 * SR), hz = mtof(m)
    for k in 0..<(e - s + rel) { let t = Double(k) / SR
        let env = min(1, t / 0.45) * (k > e - s ? exp(-Double(k - (e - s)) / SR / 0.3) : 1)
        let v = sin(2 * .pi * hz * t) + 0.5 * sin(2 * .pi * hz * 1.0035 * t + 1) + 0.22 * sin(4 * .pi * hz * t) + 0.08 * sin(6 * .pi * hz * t)
        put(s + k, g * env * v / 1.8, pan: pan, send: 0.45) }
}

// ---------- music: 112.5 bpm = 16 frames per beat, a chord every 4 beats; the beat stops before each hit ----------
let F9 = [53.0, 57, 60, 64, 67], Dm9 = [50.0, 53, 57, 60, 64], Bb9 = [46.0, 50, 53, 57, 60], C9 = [48.0, 55, 58, 62, 64], Csus = [48.0, 53, 55, 60, 65]
let chords: [(Double, Double, [Double], Double)] = [   // start f, end f, notes, bass root
    (0, 64, F9, 41), (64, 128, Dm9, 38), (128, 192, Bb9, 34), (192, 256, C9, 36),
    (256, 320, F9, 41), (320, 384, Dm9, 38), (384, 448, Bb9, 34), (448, 512, C9, 36),
    (512, 546, Csus, 36), (546, 600, F9 + [72], 29)]
func padGain(_ f: Double) -> Double { 1 }
for (a, b, notes, root) in chords {
    for (i, m) in notes.enumerated() {
        padNote(a, b, m, 0.026 * padGain(a) * (a >= 546 ? 1.35 : 1), pan: -0.5 + Double(i) / Double(max(1, notes.count - 1)))
    }
    // bass: on the beat sections it pumps with the kick, otherwise it holds
    let s = at(a), e = at(b), hz = mtof(root + 12)
    for k in 0..<(e - s + Int(0.3 * SR)) { let t = Double(k) / SR, f = a + t * FPS
        if (400..<448).contains(f) { continue }
        let beatOn = (64..<400).contains(f) || (448..<500).contains(f)
        let sinceKick = (f - 64).truncatingRemainder(dividingBy: 16) / FPS
        let duck = beatOn ? 1 - 0.75 * exp(-sinceKick / 0.09) : 1
        let env = min(1, t / 0.03) * (k > e - s ? exp(-Double(k - (e - s)) / SR / 0.08) : 1)
        let g = (a >= 546 ? 0.16 : (a < 64 ? 0.0 : 0.11))
        put(s + k, g * env * duck * (sin(2 * .pi * hz * t) + 0.3 * sin(4 * .pi * hz * t))) }
}
for f in stride(from: 64.0, to: 400, by: 16) { kick(f, 0.42) }
for f in stride(from: 448.0, to: 500, by: 16) { kick(f, 0.42) }
for f in stride(from: 104.0, to: 392, by: 16) { hat(f, 0.05) }
for f in stride(from: 456.0, to: 500, by: 16) { hat(f, 0.05) }

// ---------- sound effects on the picture's events ----------
thump(0, 0.22)                                                  // hook: the film starts mid-move
for f in stride(from: 16.0, to: 64, by: 16) { kick(f, 0.2) }     // a soft pulse under the question
for (i, f) in [4.0, 8, 12, 16, 22].enumerated() { tick(f, 1400 + Double(i) * 120, 0.05) }   // one tick per word
whoosh(58, 102, 0.22, 3500, 500, pan0: 0.2, pan1: -0.2)          // camera pulls out to the board
let items = [104.0, 106, 108, 110, 112, 114, 116, 118, 120, 122, 124, 126, 128, 130, 132, 134, 136, 138, 140, 142, 144, 146, 148]
for (i, f) in items.enumerated() { tick(f, 1900 + Double(i) * 55, 0.045, pan: i % 2 == 0 ? -0.35 : 0.35) }
for (k, f) in [186.0, 212, 238].enumerated() {                   // project files: rise, fly, land with "In use"
    whoosh(f + 8, f + 24, 0.09, 600, 2600, pan0: 0, pan1: 0.2)
    tok(f + 24, 0.26, pan: 0.1)
    bell(f + 24, [84.0, 88, 91][k], 0.05, pan: 0.2)
}
tok(282, 0.2, pan: -0.2); bell(282, 93, 0.045, pan: -0.2)        // the newest iOS runtime is kept
for (i, f) in [290.0, 292, 294, 296, 298, 300, 302, 304, 306, 308].enumerated() { tick(f, 2500 + Double(i) * 40, 0.035, pan: i % 2 == 0 ? 0.3 : -0.3) }
let pent = [77.0, 79, 81, 84, 86, 89, 91, 93, 96]                // checkmarks climb a pentatonic scale
for (i, f) in [336.0, 339, 342, 345, 348, 351, 354, 357, 360].enumerated() { bell(f, pent[i], 0.075, pan: -0.3 + 0.075 * Double(i), decay: 0.5) }
whoosh(338, 354, 0.07, 250, 1100)                                // the button rises
whoosh(372, 398, 0.045, 1800, 700, pan0: 0.5, pan1: 0)           // the cursor arrives
click(404, 0.32); click(407, 0.12)                               // press (after 4 frames of no beat) and release
whoosh(406, 440, 0.55, 2600, 260, pan0: 0, pan1: 0, peak: 0.85)  // tiles are pulled into the button
for (i, f) in [408.0, 410, 412, 414, 416, 418, 420, 422, 424].enumerated() { tick(f + 11, 1700 - Double(i) * 90, 0.07) }
thump(437, 0.38)
whoosh(441, 455, 0.06, 300, 1400)                                // the menu-bar item rises
for f in stride(from: 456.0, to: 482, by: 1) where f < 470 || Int(f) % 2 == 0 { tick(f, 3100, 0.022, pan: 0.15) }
bell(482, 81, 0.11); bell(483, 84, 0.1, pan: 0.15); bell(484, 89, 0.09, pan: -0.15)   // the count lands
whoosh(506, 520, 0.05, 1200, 400)
for f in stride(from: 512.0, to: 521, by: 1) { tick(f, 1500, 0.014, pan: Int(f) % 2 == 0 ? -0.4 : 0.4) }
whoosh(500, 546, 0.2, 300, 7000, pan0: 0, pan1: 0, peak: 0.97, q: 2.2)   // riser into the mark
thump(546, 0.5)
for (i, m) in [77.0, 81, 84, 88, 91].enumerated() { bell(546 + Double(i) * 2, m, 0.08, pan: -0.4 + 0.2 * Double(i), send: 0.6, decay: 1.0) }

// ---------- reverb (Schroeder: 4 combs + 2 allpasses per side) ----------
func reverb(_ x: [Double], _ off: Int) -> [Double] {
    var y = [Double](repeating: 0, count: N)
    for d in [1557, 1617, 1491, 1422].map({ $0 + off }) {
        var buf = [Double](repeating: 0, count: d), i = 0, lp = 0.0
        for n in 0..<N { let o = buf[i]; lp = o * 0.7 + lp * 0.3; buf[i] = x[n] + lp * 0.8; i = (i + 1) % d; y[n] += o * 0.25 }
    }
    for d in [556, 441].map({ $0 + off / 2 }) {
        var buf = [Double](repeating: 0, count: d), i = 0
        for n in 0..<N { let b = buf[i]; let v = y[n] + b * 0.5; buf[i] = v; y[n] = b - v * 0.5; i = (i + 1) % d }
    }
    return y
}
let wl = reverb(SL, 0), wr = reverb(SRt, 23)
var outL = [Double](repeating: 0, count: N), outR = outL
for n in 0..<N { outL[n] = L[n] + 0.32 * wl[n]; outR[n] = R[n] + 0.32 * wr[n] }
// master: gentle saturation, short fade on the last 10 frames, normalise to -1 dBFS peak
let fadeStart = at(590)
var peak = 0.0
for n in 0..<N {
    let fade = n > fadeStart ? 1 - Double(n - fadeStart) / Double(N - fadeStart) : 1
    outL[n] = tanh(outL[n] * 1.6) / 1.6 * fade; outR[n] = tanh(outR[n] * 1.6) / 1.6 * fade
    peak = max(peak, abs(outL[n]), abs(outR[n]))
}
let norm = 0.891 / peak
var sq = 0.0
for n in 0..<N { outL[n] *= norm; outR[n] *= norm; sq += outL[n] * outL[n] + outR[n] * outR[n] }
print(String(format: "peak -1.0 dBFS (gain %.2f), RMS %.1f dBFS", norm, 10 * log10(sq / Double(2 * N))))

// ---------- write 16-bit WAV ----------
var data = Data()
func le<T: FixedWidthInteger>(_ v: T) { var x = v.littleEndian; withUnsafeBytes(of: &x) { data.append(contentsOf: $0) } }
data.append(contentsOf: Array("RIFF".utf8)); le(UInt32(36 + N * 4)); data.append(contentsOf: Array("WAVEfmt ".utf8))
le(UInt32(16)); le(UInt16(1)); le(UInt16(2)); le(UInt32(48000)); le(UInt32(48000 * 4)); le(UInt16(4)); le(UInt16(16))
data.append(contentsOf: Array("data".utf8)); le(UInt32(N * 4))
for n in 0..<N { le(Int16(max(-32767, min(32767, outL[n] * 32767)))); le(Int16(max(-32767, min(32767, outR[n] * 32767)))) }
try! data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
print("wrote", CommandLine.arguments[1])
