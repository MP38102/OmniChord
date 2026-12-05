import SwiftUI
import UIKit
import Combine

/// Zentrale Steuerung zwischen Oberfläche und Audio.
@MainActor
final class ChordlingModel: ObservableObject {
    let audio: AudioEngine
    let midi: MIDIOut

    @Published var key: MusicalKey = .c { didSet { refreshChord(); savePrefs() } }
    @Published var scale: ScaleMode = .major { didSet { refreshChord(); savePrefs() } }
    @Published var octave: Int = 4 { didSet { refreshChord(); savePrefs() } }
    @Published var playMode: PlayMode = .chord { didSet { core.setMode(playMode); refreshChord() } }
    @Published var patchIndex: Int = 0 { didSet { core.setPatch(patchIndex); savePrefs() } }
    @Published var bpm: Double = 90 { didSet { core.setTempo(bpm); savePrefs() } }
    @Published var bars: Int = 2 { didSet { core.setBars(bars) } }
    @Published var metronome = true { didSet { core.setMetronome(metronome) } }
    @Published var arpRate: Double = 0.25 { didSet { core.setArpRate(arpRate) } }
    @Published var midiEnabled = true { didSet { midi.enabled = midiEnabled } }
    @Published var layerVolumes: [Float] = [0.8, 0.8, 0.8]

    @Published private(set) var activeDegree: Int?
    @Published private(set) var shape: ChordShape = .plain
    @Published private(set) var chordName = ""
    @Published private(set) var transport = TransportSnapshot()

    private var pressed: [Int] = []
    private var ticker: AnyCancellable?
    private let haptic = UIImpactFeedbackGenerator(style: .soft)
    private let tick = UISelectionFeedbackGenerator()

    var core: SynthCore { audio.core }
    var patch: Patch { Patch.library[patchIndex] }

    init() {
        let engine = AudioEngine()
        audio = engine
        midi = MIDIOut(core: engine.core)
        loadPrefs()
        core.setPatch(patchIndex)
        core.setTempo(bpm)
        core.setMetronome(metronome)
        core.setBars(bars)
        ticker = Timer.publish(every: 1.0 / 30, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            guard let self else { return }
            let snap = self.core.snapshot()
            if snap != self.transport { self.transport = snap }
        }
    }

    // MARK: - Pads

    func padDown(_ degree: Int) {
        pressed.removeAll { $0 == degree }
        pressed.append(degree)
        haptic.impactOccurred(intensity: 0.7)
        refreshChord()
    }

    func padUp(_ degree: Int) {
        pressed.removeAll { $0 == degree }
        refreshChord()
    }

    func chord(for degree: Int) -> Chord {
        MusicTheory.chord(degree: degree, key: key, mode: scale, shape: activeDegree == degree ? shape : .plain, baseOctave: octave)
    }

    // MARK: - Joystick

    func joystick(x: Double, y: Double) {
        let newShape = ChordShape.from(x: x, y: y)
        guard newShape != shape else { return }
        shape = newShape
        tick.selectionChanged()
        refreshChord()
    }

    func joystickReleased() {
        guard shape != .plain else { return }
        shape = .plain
        refreshChord()
    }

    private func refreshChord() {
        activeDegree = pressed.last
        guard let degree = activeDegree else {
            core.setHeldNotes([])
            return
        }
        let c = MusicTheory.chord(degree: degree, key: key, mode: scale, shape: shape, baseOctave: octave)
        chordName = c.name
        core.setHeldNotes(c.notes)
    }

    // MARK: - Sounds

    func nextPatch(_ step: Int) {
        let n = Patch.library.count
        patchIndex = (patchIndex + step + n) % n
        tick.selectionChanged()
    }

    func cycleMode() {
        let all = PlayMode.allCases
        playMode = all[(all.firstIndex(of: playMode)! + 1) % all.count]
        tick.selectionChanged()
    }

    // MARK: - Looper

    func record() { core.toggleRecord(); haptic.impactOccurred() }
    func togglePlay() { core.togglePlay() }
    func undo() { core.undoLayer() }
    func clear() { core.clearAll() }

    func setLayerVolume(_ i: Int, _ v: Float) {
        guard i < layerVolumes.count else { return }
        layerVolumes[i] = v
        core.setLayerVolume(i, v)
    }

    func currentLoop(named name: String) -> SavedLoop? {
        let layers = core.currentLayers()
        guard !layers.isEmpty else { return nil }
        return SavedLoop(name: name, bpm: bpm, bars: bars, key: key, mode: scale, layers: layers)
    }

    func load(_ loop: SavedLoop) {
        key = loop.key
        scale = loop.mode
        bars = loop.bars
        bpm = loop.bpm
        core.load(layers: loop.layers, bpm: loop.bpm, bars: loop.bars)
        layerVolumes = (0..<3).map { $0 < loop.layers.count ? loop.layers[$0].volume : 0.8 }
    }

    // MARK: - Einstellungen merken

    private func savePrefs() {
        let d = UserDefaults.standard
        d.set(key.rawValue, forKey: "key")
        d.set(scale.rawValue, forKey: "scale")
        d.set(octave, forKey: "octave")
        d.set(patchIndex, forKey: "patch")
        d.set(bpm, forKey: "bpm")
    }

    private func loadPrefs() {
        let d = UserDefaults.standard
        if let k = MusicalKey(rawValue: d.integer(forKey: "key")) { key = k }
        if let s = ScaleMode(rawValue: d.string(forKey: "scale") ?? "") { scale = s }
        if d.object(forKey: "octave") != nil { octave = d.integer(forKey: "octave") }
        let p = d.integer(forKey: "patch")
        if p >= 0 && p < Patch.library.count { patchIndex = p }
        if d.object(forKey: "bpm") != nil { bpm = d.double(forKey: "bpm") }
    }
}
