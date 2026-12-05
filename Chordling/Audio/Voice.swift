import Foundation

/// Eine Stimme des Synthesizers. Spielt genau eine Note auf einem Bus.
final class Voice {
    static let pluckCapacity = 4096

    var note: Int = -1
    var bus: Int = 0
    var age: UInt64 = 0
    var velocity: Float = 1
    var held = false

    private var sampleRate: Float
    private var patch: Patch = Patch.library[0]
    private var freq: Float = 440
    private var targetFreq: Float = 440
    private var glide: Float = 0
    private var phases: (Float, Float, Float) = (0, 0, 0)
    private var modPhase: Float = 0
    private var lfoPhase: Float = 0
    private var vibPhase: Float = 0
    private var amp = Envelope()
    private var filterEnv = Envelope()
    private var fmEnv = Envelope()
    private var filter = LowpassFilter()
    private var counter = 0
    private var rng = FastRandom()

    // Karplus-Strong-Puffer für Zupfklänge
    private let pluckBuffer: UnsafeMutablePointer<Float>
    private var pluckLength = 100
    private var pluckIndex = 0
    private var pluckLast: Float = 0

    init(sampleRate: Float, seed: UInt32) {
        let buffer = UnsafeMutablePointer<Float>.allocate(capacity: Voice.pluckCapacity)
        buffer.initialize(repeating: 0, count: Voice.pluckCapacity)
        self.sampleRate = sampleRate
        pluckBuffer = buffer
        rng.state = seed | 1
    }

    deinit { pluckBuffer.deallocate() }

    var isActive: Bool { amp.isActive }
    var level: Float { amp.value }

    func start(note: Int, velocity: Float, bus: Int, patch: Patch, age: UInt64, legato: Bool = false) {
        let newFreq = 440 * powf(2, (Float(note + patch.octave * 12) - 69) / 12)
        self.note = note
        self.bus = bus
        self.velocity = velocity
        self.age = age
        self.held = true

        if legato && amp.isActive {
            // Mono-Modus: weich zur neuen Tonhöhe gleiten, Hüllkurve läuft weiter.
            targetFreq = newFreq
            glide = 1 - expf(-1 / (0.04 * sampleRate))
            return
        }

        self.patch = patch
        freq = newFreq
        targetFreq = newFreq
        glide = 0
        phases = (rng.float(), rng.float(), rng.float())
        modPhase = 0
        lfoPhase = rng.float()
        counter = 0
        filter.reset()

        amp.configure(attack: patch.attack, decay: patch.decay, sustain: patch.sustain, release: patch.release, sampleRate: sampleRate)
        filterEnv.configure(attack: 0.002, decay: patch.filterDecay, sustain: 0, release: patch.release, sampleRate: sampleRate)
        fmEnv.configure(attack: 0.001, decay: patch.fmDecay, sustain: 0.15, release: patch.release, sampleRate: sampleRate)
        amp.gate(true)
        filterEnv.gate(true)
        fmEnv.gate(true)

        if patch.wave == .pluck {
            pluckLength = min(max(Int(sampleRate / freq), 2), Voice.pluckCapacity - 1)
            for i in 0..<pluckLength { pluckBuffer[i] = rng.float() * 2 - 1 }
            pluckIndex = 0
            pluckLast = 0
        }
    }

    func release() {
        held = false
        amp.gate(false)
        filterEnv.gate(false)
        fmEnv.gate(false)
    }

    /// Sofort verstummen (beim Stehlen einer Stimme).
    func kill() {
        held = false
        note = -1
        amp = Envelope()
    }

    @inline(__always)
    private func oscillator() -> Float {
        let dt = freq / sampleRate
        var out: Float = 0
        switch patch.wave {
        case .sine:
            out = sinf(2 * .pi * phases.0)
            phases.0 += dt; if phases.0 >= 1 { phases.0 -= 1 }

        case .triangle:
            let d = powf(2, patch.detuneCents / 1200)
            func tri(_ p: Float) -> Float { 4 * abs(p - 0.5) - 1 }
            out = (tri(phases.0) + tri(phases.1)) * 0.5
            phases.0 += dt; if phases.0 >= 1 { phases.0 -= 1 }
            phases.1 += dt * d; if phases.1 >= 1 { phases.1 -= 1 }

        case .saw, .supersaw:
            let spread = patch.detuneCents / 1200
            let ratios: (Float, Float, Float) = patch.wave == .supersaw
                ? (powf(2, -spread), 1, powf(2, spread))
                : (1, powf(2, spread), 1)
            let voices = patch.wave == .supersaw ? 3 : 2
            func saw(_ p: Float, _ d: Float) -> Float { 2 * p - 1 - polyBlep(p, d) }
            out = saw(phases.0, dt * ratios.0) + saw(phases.1, dt * ratios.1)
            phases.0 += dt * ratios.0; if phases.0 >= 1 { phases.0 -= 1 }
            phases.1 += dt * ratios.1; if phases.1 >= 1 { phases.1 -= 1 }
            if voices == 3 {
                out += saw(phases.2, dt * ratios.2)
                phases.2 += dt * ratios.2; if phases.2 >= 1 { phases.2 -= 1 }
            }
            out /= Float(voices)

        case .square:
            let d = powf(2, patch.detuneCents / 1200)
            let pw = patch.pulseWidth
            func sq(_ p: Float, _ dt: Float) -> Float {
                var v: Float = p < pw ? 1 : -1
                v += polyBlep(p, dt)
                var q = p - pw; if q < 0 { q += 1 }
                v -= polyBlep(q, dt)
                return v
            }
            out = (sq(phases.0, dt) + sq(phases.1, dt * d)) * 0.5
            phases.0 += dt; if phases.0 >= 1 { phases.0 -= 1 }
            phases.1 += dt * d; if phases.1 >= 1 { phases.1 -= 1 }

        case .fm:
            let index = patch.fmIndex * fmEnv.next()
            let mod = sinf(2 * .pi * modPhase) * index
            out = sinf(2 * .pi * phases.0 + mod)
            phases.0 += dt; if phases.0 >= 1 { phases.0 -= 1 }
            modPhase += dt * patch.fmRatio; if modPhase >= 1 { modPhase -= 1 }

        case .organ:
            let p = 2 * Float.pi * phases.0
            out = (sinf(p) + 0.6 * sinf(2 * p) + 0.35 * sinf(3 * p) + 0.2 * sinf(4 * p)) * 0.5
            phases.0 += dt; if phases.0 >= 1 { phases.0 -= 1 }

        case .pluck:
            let next = (pluckIndex + 1) % pluckLength
            let decay = 0.9995 - 0.008 * patch.pluckDamping
            let v = (pluckBuffer[pluckIndex] + pluckBuffer[next]) * 0.5 * decay
            out = pluckBuffer[pluckIndex]
            pluckBuffer[pluckIndex] = v
            pluckIndex = next
        }
        return out
    }

    /// Rendert ein Sample. Gibt 0 zurück, wenn die Stimme still ist.
    @inline(__always)
    func render() -> Float {
        guard amp.isActive else { return 0 }

        if glide > 0 { freq += (targetFreq - freq) * glide }

        // Langsame Modulationen nur alle 16 Samples neu berechnen.
        if counter & 15 == 0 {
            let lfo = sinf(2 * .pi * lfoPhase)
            lfoPhase += patch.lfoRate * 16 / sampleRate
            if lfoPhase >= 1 { lfoPhase -= 1 }

            if patch.vibrato > 0 {
                vibPhase += 5.5 * 16 / sampleRate
                if vibPhase >= 1 { vibPhase -= 1 }
            }

            let fenv = filterEnv.value
            let octaves = patch.filterEnvAmount * fenv + patch.lfoDepth * lfo
            let keyTrack = powf(freq / 261.6, 0.3)
            filter.set(cutoff: patch.cutoff * powf(2, octaves) * keyTrack, resonance: patch.resonance, sampleRate: sampleRate)
        }
        counter &+= 1
        _ = filterEnv.next()

        let savedFreq = freq
        if patch.vibrato > 0 {
            freq *= powf(2, patch.vibrato * sinf(2 * .pi * vibPhase) / 12)
        }
        let raw = oscillator()
        freq = savedFreq

        let env = amp.next()
        if !amp.isActive { note = -1 }
        return filter.process(raw) * env * velocity * patch.gain
    }
}
