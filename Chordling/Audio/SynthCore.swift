import Foundation
import os

enum PlayMode: String, Codable, CaseIterable {
    case chord, mono, arp

    var label: String {
        switch self {
        case .chord: return "Akkord"
        case .mono: return "Mono"
        case .arp: return "Arp"
        }
    }
}

struct LoopEvent: Codable, Equatable {
    var beat: Double
    var note: Int
    var on: Bool
    var velocity: Float
}

struct LoopLayer: Codable, Equatable {
    var patchIndex: Int
    var volume: Float
    var events: [LoopEvent]
}

enum RecordState: Equatable { case idle, armed, recording }

/// Momentaufnahme für die Oberfläche.
struct TransportSnapshot: Equatable {
    var isPlaying = false
    var recordState: RecordState = .idle
    var progress: Double = 0          // 0...1 innerhalb der Schleife
    var seconds: Double = 0           // Zeit seit Start der Wiedergabe
    var layerCount = 0
    var beatInBar = 0
    var liveLevel: Float = 0
}

/// MIDI-Ereignis, das an den MIDI-Ausgang weitergereicht wird.
struct MIDIMessage {
    var on: Bool
    var note: UInt8
    var velocity: UInt8
}

/// Der eigentliche Klangerzeuger: Stimmen, Busse mit Effekten, Takt, Looper, Arpeggiator und Metronom.
/// Alle öffentlichen Methoden sind threadsicher. `render` läuft auf dem Audio-Thread.
final class SynthCore {
    static let maxLayers = 3
    static let maxVoices = 32
    private static let chunk = 32

    let sampleRate: Float
    private let lockPtr: UnsafeMutablePointer<os_unfair_lock>

    // Stimmen und Busse (Bus 0 = live, 1...3 = Loop-Spuren)
    private var voices: [Voice] = []
    private var voiceAge: UInt64 = 0
    private var busPatches: [Patch]
    private var busVolumes: [Float] = [1, 1, 1, 1]
    private var delays: [StereoDelay] = []
    private var reverbs: [Reverb] = []

    // Spielzustand
    private(set) var livePatchIndex = 0
    private var mode: PlayMode = .chord
    private var heldNotes: [Int] = []        // vom Pad gewünschte Noten
    private var soundingLive: [Int] = []     // aktuell klingende Live-Noten (Akkord/Mono)
    private var velocity: Float = 0.85

    // Arpeggiator
    private var arpOrder: [Int] = []
    private var arpIndex = 0
    private var arpNextBeat: Double = 0
    private var arpNote: Int = -1
    private var arpOffBeat: Double = 0
    private var arpRate: Double = 0.25               // in Vierteln (0.25 = Sechzehntel)
    private var rng = FastRandom(state: 0xC0FFEE)

    // Takt
    private var beat: Double = 0
    private(set) var bpm: Double = 90
    private(set) var bars: Int = 2
    private var loopBeats: Double { Double(bars * 4) }
    private var playing = false
    private var loopStart: Double = 0
    private var playStartBeat: Double = 0

    // Looper
    private(set) var layers: [LoopLayer] = []
    private var recordState: RecordState = .idle
    private var recStart: Double = 0
    private var recEvents: [LoopEvent] = []
    private var metronomeOn = true
    private var renderMetronome = true

    // Metronom-Klick
    private var clickPhase: Float = 0
    private var clickEnv: Float = 0
    private var clickFreq: Float = 1000

    // MIDI-Ausgang
    private var midiQueue: [MIDIMessage] = []

    // Pegel für die Anzeige
    private var liveLevel: Float = 0

    // Vorab reservierte Puffer, damit im Audio-Thread nichts alloziert wird
    private let busBuffer: UnsafeMutablePointer<Float>
    private let delayBuffer: UnsafeMutablePointer<Float>

    init(sampleRate: Float, renderMetronome: Bool = true) {
        self.sampleRate = sampleRate
        self.renderMetronome = renderMetronome
        let lock = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)
        lock.initialize(to: os_unfair_lock())
        lockPtr = lock
        let buses = SynthCore.maxLayers + 1
        let bus = UnsafeMutablePointer<Float>.allocate(capacity: buses)
        bus.initialize(repeating: 0, count: buses)
        busBuffer = bus
        let del = UnsafeMutablePointer<Float>.allocate(capacity: buses)
        del.initialize(repeating: 0, count: buses)
        delayBuffer = del
        busPatches = Array(repeating: Patch.library[0], count: SynthCore.maxLayers + 1)
        for i in 0..<SynthCore.maxVoices {
            voices.append(Voice(sampleRate: sampleRate, seed: UInt32(i * 7919 + 13)))
        }
        for _ in 0...SynthCore.maxLayers {
            delays.append(StereoDelay(maxSeconds: 3, sampleRate: sampleRate))
            reverbs.append(Reverb(sampleRate: sampleRate))
        }
        recEvents.reserveCapacity(4096)
        midiQueue.reserveCapacity(256)
    }

    deinit {
        lockPtr.deallocate()
        busBuffer.deallocate()
        delayBuffer.deallocate()
    }

    @inline(__always)
    private func locked<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(lockPtr)
        defer { os_unfair_lock_unlock(lockPtr) }
        return body()
    }

    // MARK: - Öffentliche Steuerung

    func setPatch(_ index: Int) {
        locked {
            livePatchIndex = index
            busPatches[0] = Patch.library[index]
        }
    }

    func setMode(_ newMode: PlayMode) {
        locked {
            releaseAllLive()
            mode = newMode
            applyHeldNotes()
        }
    }

    /// Setzt die Noten, die gerade gehalten werden. Leeres Array = loslassen.
    func setHeldNotes(_ notes: [Int]) {
        locked {
            heldNotes = notes
            applyHeldNotes()
        }
    }

    func setTempo(_ newBpm: Double) {
        locked { bpm = min(max(newBpm, 40), 220) }
    }

    func setBars(_ newBars: Int) {
        locked {
            // Länge nur ändern, solange keine Spur aufgenommen ist.
            guard layers.isEmpty, recordState == .idle else { return }
            bars = newBars
        }
    }

    func setMetronome(_ on: Bool) { locked { metronomeOn = on } }

    func setLayerVolume(_ index: Int, _ volume: Float) {
        locked {
            guard index < layers.count else { return }
            layers[index].volume = volume
            busVolumes[index + 1] = volume
        }
    }

    func togglePlay() {
        locked {
            if playing { stopTransport() } else { startTransport() }
        }
    }

    /// Aufnahme-Knopf: startet eine neue Spur oder bricht eine laufende ab.
    func toggleRecord() {
        locked {
            switch recordState {
            case .idle:
                guard layers.count < SynthCore.maxLayers else { return }
                if playing && !layers.isEmpty {
                    recordState = .armed      // beginnt am nächsten Schleifenanfang
                } else {
                    if !playing { startTransport() }
                    beginRecording(at: playing ? loopStartOfCurrentCycle() : beat)
                }
            case .armed:
                recordState = .idle
            case .recording:
                finishRecording()
            }
        }
    }

    /// Entfernt die zuletzt aufgenommene Spur.
    func undoLayer() {
        locked {
            if recordState != .idle { recordState = .idle; recEvents.removeAll(keepingCapacity: true); return }
            guard !layers.isEmpty else { return }
            let bus = layers.count
            layers.removeLast()
            for v in voices where v.bus == bus { v.release() }
            if layers.isEmpty { stopTransport() }
        }
    }

    func clearAll() {
        locked {
            recordState = .idle
            recEvents.removeAll(keepingCapacity: true)
            layers.removeAll()
            stopTransport()
        }
    }

    /// Lädt eine gespeicherte Schleife.
    func load(layers newLayers: [LoopLayer], bpm newBpm: Double, bars newBars: Int) {
        locked {
            stopTransport()
            recordState = .idle
            layers = Array(newLayers.prefix(SynthCore.maxLayers))
            bpm = newBpm
            bars = newBars
            for (i, layer) in layers.enumerated() {
                busPatches[i + 1] = Patch.library[min(layer.patchIndex, Patch.library.count - 1)]
                busVolumes[i + 1] = layer.volume
            }
        }
    }

    /// Für den Offline-Export: Wiedergabe sofort ab Takt 1 starten.
    func startPlaybackForExport() {
        locked { startTransport() }
    }

    func snapshot() -> TransportSnapshot {
        locked {
            var s = TransportSnapshot()
            s.isPlaying = playing
            s.recordState = recordState
            s.layerCount = layers.count
            s.liveLevel = liveLevel
            if playing {
                let pos = (beat - loopStart).truncatingRemainder(dividingBy: loopBeats)
                s.progress = pos / loopBeats
                s.seconds = (beat - playStartBeat) * 60 / bpm
                s.beatInBar = Int(pos) % 4
            }
            return s
        }
    }

    func currentLayers() -> [LoopLayer] { locked { layers } }

    func setArpRate(_ rate: Double) { locked { arpRate = rate } }

    func drainMIDI() -> [MIDIMessage] {
        locked {
            let out = midiQueue
            midiQueue.removeAll(keepingCapacity: true)
            return out
        }
    }

    // MARK: - Transport (nur unter Lock aufrufen)

    private func startTransport() {
        playing = true
        loopStart = beat
        playStartBeat = beat
        clickEnv = 0
    }

    private func stopTransport() {
        playing = false
        if recordState == .recording { finishRecording() }
        recordState = .idle
        for v in voices where v.bus > 0 { v.release() }
    }

    private func loopStartOfCurrentCycle() -> Double {
        let cycles = floor((beat - loopStart) / loopBeats)
        return loopStart + cycles * loopBeats
    }

    private func beginRecording(at start: Double) {
        recordState = .recording
        recStart = start
        recEvents.removeAll(keepingCapacity: true)
        // Was gerade schon klingt, kommt mit auf die Spur.
        for n in soundingLive { recEvents.append(LoopEvent(beat: 0, note: n, on: true, velocity: velocity)) }
        if arpNote >= 0 { recEvents.append(LoopEvent(beat: 0, note: arpNote, on: true, velocity: velocity)) }
    }

    private func finishRecording() {
        guard recordState == .recording else { return }
        // Noten, die noch gehalten werden, am Ende der Spur beenden.
        var open = Set<Int>()
        for e in recEvents { if e.on { open.insert(e.note) } else { open.remove(e.note) } }
        let end = loopBeats - 0.001
        for n in open { recEvents.append(LoopEvent(beat: end, note: n, on: false, velocity: 0)) }
        let layer = LoopLayer(patchIndex: livePatchIndex, volume: 0.8, events: recEvents.sorted { $0.beat < $1.beat })
        layers.append(layer)
        let bus = layers.count
        busPatches[bus] = busPatches[0]
        busVolumes[bus] = layer.volume
        recordState = .idle
        recEvents.removeAll(keepingCapacity: true)
    }

    // MARK: - Live-Spiel (nur unter Lock)

    private func applyHeldNotes() {
        switch mode {
        case .chord:
            let target = heldNotes
            for n in soundingLive where !target.contains(n) { liveOff(n) }
            for n in target where !soundingLive.contains(n) { liveOn(n, legato: false) }
            soundingLive = target
        case .mono:
            let target = heldNotes.first.map { [$0] } ?? []
            if target.isEmpty {
                for n in soundingLive { liveOff(n) }
                soundingLive = []
            } else if soundingLive != target {
                let legato = !soundingLive.isEmpty
                if legato {
                    // Gleitender Wechsel: Stimme behalten, nur Tonhöhe ändern.
                    for n in soundingLive { emitRecord(n, on: false); emitMIDI(n, on: false) }
                    liveOn(target[0], legato: true)
                } else {
                    liveOn(target[0], legato: false)
                }
                soundingLive = target
            }
        case .arp:
            if heldNotes.isEmpty {
                if arpNote >= 0 { liveOff(arpNote); arpNote = -1 }
                arpOrder = []
            } else {
                let wasEmpty = arpOrder.isEmpty
                arpOrder = heldNotes.shuffledWith(&rng)
                arpIndex = 0
                if wasEmpty { arpNextBeat = beat }
            }
        }
    }

    private func releaseAllLive() {
        for n in soundingLive { liveOff(n) }
        soundingLive = []
        if arpNote >= 0 { liveOff(arpNote); arpNote = -1 }
        arpOrder = []
    }

    private func liveOn(_ note: Int, legato: Bool) {
        if legato, let v = voices.first(where: { $0.bus == 0 && $0.held && $0.isActive }) {
            voiceAge &+= 1
            v.start(note: note, velocity: velocity, bus: 0, patch: busPatches[0], age: voiceAge, legato: true)
        } else {
            startVoice(note: note, velocity: velocity, bus: 0)
        }
        emitRecord(note, on: true)
        emitMIDI(note, on: true)
    }

    private func liveOff(_ note: Int) {
        for v in voices where v.bus == 0 && v.note == note && v.held { v.release() }
        emitRecord(note, on: false)
        emitMIDI(note, on: false)
    }

    private func emitRecord(_ note: Int, on: Bool) {
        guard recordState == .recording else { return }
        let pos = beat - recStart
        guard pos >= 0, pos < loopBeats else { return }
        recEvents.append(LoopEvent(beat: pos, note: note, on: on, velocity: on ? velocity : 0))
    }

    private func emitMIDI(_ note: Int, on: Bool) {
        guard midiQueue.count < 1024 else { return }
        midiQueue.append(MIDIMessage(on: on, note: UInt8(clamping: note), velocity: on ? UInt8(velocity * 127) : 0))
    }

    private func startVoice(note: Int, velocity: Float, bus: Int) {
        voiceAge &+= 1
        // Freie Stimme suchen, sonst die älteste stehlen (bevorzugt schon losgelassene).
        var chosen = voices.first(where: { !$0.isActive })
        if chosen == nil {
            chosen = voices.filter { !$0.held }.min(by: { $0.age < $1.age }) ?? voices.min(by: { $0.age < $1.age })
            chosen?.kill()
        }
        chosen?.start(note: note, velocity: velocity, bus: bus, patch: busPatches[bus], age: voiceAge)
    }

    // MARK: - Sequenzer (nur unter Lock, Audio-Thread)

    private func sequence(from b0: Double, to b1: Double) {
        // Arpeggiator läuft immer, auch ohne Wiedergabe.
        if mode == .arp {
            if arpNote >= 0 && b0 >= arpOffBeat {
                liveOff(arpNote); arpNote = -1
            }
            if !arpOrder.isEmpty && b0 >= arpNextBeat {
                if arpIndex >= arpOrder.count {
                    arpOrder = arpOrder.shuffledWith(&rng)
                    arpIndex = 0
                }
                if arpNote >= 0 { liveOff(arpNote) }
                arpNote = arpOrder[arpIndex]
                arpIndex += 1
                startVoice(note: arpNote, velocity: velocity, bus: 0)
                emitRecord(arpNote, on: true)
                emitMIDI(arpNote, on: true)
                arpOffBeat = arpNextBeat + arpRate * 0.8
                arpNextBeat += arpRate
                if arpNextBeat < b0 { arpNextBeat = b0 + arpRate }
            }
        }

        guard playing else { return }
        let L = loopBeats
        let p0 = b0 - loopStart
        let p1 = b1 - loopStart
        let cycle0 = floor(p0 / L)
        let cycle1 = floor(p1 / L)

        // Schleifengrenze überschritten?
        if cycle1 > cycle0 {
            let boundary = loopStart + cycle1 * L
            if recordState == .recording && boundary - recStart >= L - 0.0001 {
                finishRecording()
            } else if recordState == .armed {
                beginRecording(at: boundary)
            }
        }

        // Metronom: jede ganze Viertel
        if (metronomeOn || recordState != .idle) && renderMetronome {
            let q0 = floor(p0), q1 = floor(p1)
            if q1 > q0 {
                let isBarStart = Int(q1) % 4 == 0
                clickFreq = isBarStart ? 1600 : 1000
                clickEnv = isBarStart ? 0.5 : 0.3
                clickPhase = 0
            }
        }

        // Spuren abspielen
        let local0 = p0 - cycle0 * L
        let local1 = p1 - cycle0 * L
        for (i, layer) in layers.enumerated() {
            let bus = i + 1
            for e in layer.events {
                let hit = (e.beat >= local0 && e.beat < local1) || (local1 > L && e.beat < local1 - L)
                guard hit else { continue }
                if e.on {
                    startVoice(note: e.note, velocity: e.velocity, bus: bus)
                } else {
                    for v in voices where v.bus == bus && v.note == e.note && v.held { v.release() }
                }
            }
        }
    }

    // MARK: - Rendern

    /// Füllt zwei nicht verschachtelte Kanäle mit `frames` Samples.
    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        os_unfair_lock_lock(lockPtr)
        defer { os_unfair_lock_unlock(lockPtr) }

        let beatsPerSample = bpm / 60 / Double(sampleRate)
        let dry = busBuffer
        let delaySamples = delayBuffer
        var peak: Float = 0
        var frame = 0

        while frame < frames {
            let n = min(SynthCore.chunk, frames - frame)
            let b1 = beat + Double(n) * beatsPerSample
            sequence(from: beat, to: b1)

            // Werte, die sich innerhalb eines Blocks nicht ändern
            for b in 0...SynthCore.maxLayers {
                delaySamples[b] = Float(Double(busPatches[b].delayBeats) * 60 / bpm) * sampleRate
            }

            for i in 0..<n {
                dry.update(repeating: 0, count: SynthCore.maxLayers + 1)
                for v in voices where v.isActive {
                    let s = v.render()
                    dry[v.bus] += s
                    if v.bus == 0 { peak = max(peak, abs(s)) }
                }
                var outL: Float = 0, outR: Float = 0
                for b in 0...SynthCore.maxLayers {
                    if b > layers.count && b > 0 { continue }
                    let p = busPatches[b]
                    let x = dry[b] * busVolumes[b]
                    let (dl, dr) = delays[b].process(x * p.delayMix, x * p.delayMix, delaySamples: delaySamples[b], feedback: p.delayFeedback)
                    let (rl, rr) = reverbs[b].process(x + dl * 0.5, x + dr * 0.5, size: p.reverbSize)
                    let rv = p.reverbMix * 1.6
                    outL += x * (1 - p.reverbMix * 0.5) + dl + rl * rv
                    outR += x * (1 - p.reverbMix * 0.5) + dr + rr * rv
                }
                if clickEnv > 0.0005 {
                    let c = sinf(2 * .pi * clickPhase) * clickEnv
                    clickPhase += clickFreq / sampleRate
                    if clickPhase >= 1 { clickPhase -= 1 }
                    clickEnv *= 0.9985
                    outL += c; outR += c
                }
                left[frame + i] = tanhf(outL * 0.8)
                right[frame + i] = tanhf(outR * 0.8)
            }
            beat = b1
            frame += n
        }
        liveLevel = max(peak, liveLevel * 0.85)
    }
}

extension Array {
    func shuffledWith(_ rng: inout FastRandom) -> [Element] {
        var a = self
        guard a.count > 1 else { return a }
        for i in stride(from: a.count - 1, to: 0, by: -1) {
            a.swapAt(i, rng.int(i + 1))
        }
        return a
    }
}
