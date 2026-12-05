import Foundation

// Kleine, allokationsfreie DSP-Bausteine für den Render-Thread.

/// ADSR-Hüllkurve: linearer Attack, exponentielles Decay und Release.
struct Envelope {
    enum Stage { case idle, attack, decay, sustain, release }
    private(set) var stage: Stage = .idle
    private(set) var value: Float = 0
    private var attackStep: Float = 0
    private var decayCoef: Float = 0
    private var releaseCoef: Float = 0
    private var sustainLevel: Float = 0

    mutating func configure(attack: Float, decay: Float, sustain: Float, release: Float, sampleRate: Float) {
        attackStep = 1 / max(attack * sampleRate, 1)
        decayCoef = Envelope.coef(decay, sampleRate)
        releaseCoef = Envelope.coef(release, sampleRate)
        sustainLevel = sustain
    }

    /// Zeitkonstante so, dass nach `time` Sekunden ca. -60 dB erreicht sind.
    private static func coef(_ time: Float, _ sr: Float) -> Float {
        expf(-6.9 / max(time * sr, 1))
    }

    mutating func gate(_ on: Bool) {
        if on { stage = .attack } else if stage != .idle { stage = .release }
    }

    var isActive: Bool { stage != .idle }

    mutating func next() -> Float {
        switch stage {
        case .idle:
            value = 0
        case .attack:
            value += attackStep
            if value >= 1 { value = 1; stage = .decay }
        case .decay:
            value = sustainLevel + (value - sustainLevel) * decayCoef
            if value - sustainLevel < 0.0005 {
                value = sustainLevel
                stage = sustainLevel <= 0.0005 ? .idle : .sustain
            }
        case .sustain:
            value = sustainLevel
        case .release:
            value *= releaseCoef
            if value < 0.0002 { value = 0; stage = .idle }
        }
        return value
    }
}

/// Zustandsvariabler Tiefpass (TPT-Form nach Zavalishin), stabil auch bei schnellen Cutoff-Änderungen.
struct LowpassFilter {
    private var ic1: Float = 0
    private var ic2: Float = 0
    private var g: Float = 0
    private var k: Float = 2
    private var a1: Float = 0, a2: Float = 0, a3: Float = 0

    mutating func set(cutoff: Float, resonance: Float, sampleRate: Float) {
        let fc = min(max(cutoff, 20), sampleRate * 0.45)
        g = tanf(Float.pi * fc / sampleRate)
        k = 2 - 2 * min(max(resonance, 0), 0.97)
        a1 = 1 / (1 + g * (g + k))
        a2 = g * a1
        a3 = g * a2
    }

    mutating func process(_ x: Float) -> Float {
        let v3 = x - ic2
        let v1 = a1 * ic1 + a2 * v3
        let v2 = ic2 + a2 * ic1 + a3 * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        return v2
    }

    mutating func reset() { ic1 = 0; ic2 = 0 }
}

/// PolyBLEP-Korrektur gegen Aliasing an Sprungstellen.
@inline(__always)
func polyBlep(_ t: Float, _ dt: Float) -> Float {
    if t < dt {
        let x = t / dt
        return x + x - x * x - 1
    } else if t > 1 - dt {
        let x = (t - 1) / dt
        return x * x + x + x + 1
    }
    return 0
}

/// Stereo-Delay mit leichtem Ping-Pong.
final class StereoDelay {
    private let size: Int
    private let left: UnsafeMutablePointer<Float>
    private let right: UnsafeMutablePointer<Float>
    private var write = 0
    private var smoothedDelay: Float = 1

    init(maxSeconds: Float, sampleRate: Float) {
        let n = Int(maxSeconds * sampleRate) + 1
        let l = UnsafeMutablePointer<Float>.allocate(capacity: n); l.initialize(repeating: 0, count: n)
        let r = UnsafeMutablePointer<Float>.allocate(capacity: n); r.initialize(repeating: 0, count: n)
        size = n
        left = l
        right = r
    }

    deinit { left.deallocate(); right.deallocate() }

    func clear() {
        left.update(repeating: 0, count: size)
        right.update(repeating: 0, count: size)
    }

    /// Verarbeitet ein Sample. Gibt nur das nasse Signal zurück.
    @inline(__always)
    func process(_ inL: Float, _ inR: Float, delaySamples: Float, feedback: Float) -> (Float, Float) {
        smoothedDelay += (min(max(delaySamples, 1), Float(size - 2)) - smoothedDelay) * 0.0005
        var readPos = Float(write) - smoothedDelay
        if readPos < 0 { readPos += Float(size) }
        let i0 = Int(readPos)
        let i1 = (i0 + 1) % size
        let frac = readPos - Float(i0)
        let outL = left[i0] + (left[i1] - left[i0]) * frac
        let outR = right[i0] + (right[i1] - right[i0]) * frac
        // Ping-Pong: Rückkopplung kreuzt die Seiten.
        left[write] = inL + outR * feedback
        right[write] = inR + outL * feedback
        write += 1
        if write >= size { write = 0 }
        return (outL, outR)
    }
}

/// Einfacher Freeverb-artiger Hall: 4 Kammfilter und 2 Allpässe pro Kanal.
final class Reverb {
    private struct Comb {
        let buffer: UnsafeMutablePointer<Float>
        let length: Int
        var index = 0
        var store: Float = 0
    }
    private struct Allpass {
        let buffer: UnsafeMutablePointer<Float>
        let length: Int
        var index = 0
    }

    private var combsL: [Comb] = []
    private var combsR: [Comb] = []
    private var allpassL: [Allpass] = []
    private var allpassR: [Allpass] = []

    init(sampleRate: Float) {
        let scale = sampleRate / 44100
        let combTuning = [1116, 1188, 1277, 1356]
        let allpassTuning = [556, 441]
        let spread = 23
        func makeComb(_ n: Int) -> Comb {
            let len = Int(Float(n) * scale)
            let b = UnsafeMutablePointer<Float>.allocate(capacity: len); b.initialize(repeating: 0, count: len)
            return Comb(buffer: b, length: len)
        }
        func makeAllpass(_ n: Int) -> Allpass {
            let len = Int(Float(n) * scale)
            let b = UnsafeMutablePointer<Float>.allocate(capacity: len); b.initialize(repeating: 0, count: len)
            return Allpass(buffer: b, length: len)
        }
        combsL = combTuning.map { makeComb($0) }
        combsR = combTuning.map { makeComb($0 + spread) }
        allpassL = allpassTuning.map { makeAllpass($0) }
        allpassR = allpassTuning.map { makeAllpass($0 + spread) }
    }

    deinit {
        (combsL + combsR).forEach { $0.buffer.deallocate() }
        (allpassL + allpassR).forEach { $0.buffer.deallocate() }
    }

    func clear() {
        for c in combsL + combsR { c.buffer.update(repeating: 0, count: c.length) }
        for a in allpassL + allpassR { a.buffer.update(repeating: 0, count: a.length) }
    }

    @inline(__always)
    private static func comb(_ c: inout Comb, _ input: Float, feedback: Float, damp: Float) -> Float {
        let out = c.buffer[c.index]
        c.store = out * (1 - damp) + c.store * damp
        c.buffer[c.index] = input + c.store * feedback
        c.index += 1
        if c.index >= c.length { c.index = 0 }
        return out
    }

    @inline(__always)
    private static func allpass(_ a: inout Allpass, _ input: Float) -> Float {
        let buf = a.buffer[a.index]
        let out = buf - input
        a.buffer[a.index] = input + buf * 0.5
        a.index += 1
        if a.index >= a.length { a.index = 0 }
        return out
    }

    /// Gibt nur das nasse Signal zurück.
    func process(_ inL: Float, _ inR: Float, size: Float) -> (Float, Float) {
        let feedback = 0.7 + 0.28 * min(max(size, 0), 1)
        let damp: Float = 0.3
        let input = (inL + inR) * 0.015
        var outL: Float = 0, outR: Float = 0
        for i in 0..<combsL.count {
            outL += Reverb.comb(&combsL[i], input, feedback: feedback, damp: damp)
            outR += Reverb.comb(&combsR[i], input, feedback: feedback, damp: damp)
        }
        for i in 0..<allpassL.count {
            outL = Reverb.allpass(&allpassL[i], outL)
            outR = Reverb.allpass(&allpassR[i], outR)
        }
        return (outL, outR)
    }
}

/// Schneller, deterministischer Zufallsgenerator für den Render-Thread.
struct FastRandom {
    var state: UInt32 = 0x9E3779B9
    mutating func next() -> UInt32 {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return state
    }
    mutating func float() -> Float { Float(next() & 0xFFFFFF) / Float(0xFFFFFF) }
    mutating func int(_ upper: Int) -> Int { Int(next() % UInt32(max(upper, 1))) }
}
