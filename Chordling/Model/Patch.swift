import Foundation

/// Grundwellenform eines Sounds.
enum Waveform: String, Codable {
    case sine, triangle, saw, square, supersaw, fm, pluck, organ
}

/// Ein kompletter Sound: Oszillator, Hüllkurven, Filter und eigene Effekte.
struct Patch: Codable, Equatable, Identifiable {
    var id: String { name }
    var name: String
    var wave: Waveform
    var detuneCents: Float = 0        // zweiter Oszillator verstimmt (saw/square/triangle), Breite bei supersaw
    var pulseWidth: Float = 0.5       // nur square
    var octave: Int = 0               // Oktav-Verschiebung des ganzen Sounds

    // Lautstärke-Hüllkurve (Sekunden, Sustain 0...1)
    var attack: Float = 0.01
    var decay: Float = 0.3
    var sustain: Float = 0.8
    var release: Float = 0.5

    // Filter (Tiefpass)
    var cutoff: Float = 4000          // Hz
    var resonance: Float = 0.2        // 0...0.95
    var filterEnvAmount: Float = 0    // in Oktaven
    var filterDecay: Float = 0.4
    var lfoRate: Float = 0            // Hz, moduliert den Cutoff
    var lfoDepth: Float = 0           // in Oktaven
    var vibrato: Float = 0            // Tonhöhen-Vibrato in Halbtönen

    // FM
    var fmRatio: Float = 2
    var fmIndex: Float = 2
    var fmDecay: Float = 0.6

    // Pluck
    var pluckDamping: Float = 0.5     // 0 = lang, 1 = kurz

    // Effekte
    var delayMix: Float = 0.15
    var delayBeats: Float = 0.75      // Delay-Zeit in Vierteln
    var delayFeedback: Float = 0.35
    var reverbMix: Float = 0.3
    var reverbSize: Float = 0.8       // 0...1
    var gain: Float = 0.5
}

extension Patch {
    /// Die 17 eingebauten Sounds. Alle Werte sind eigene Einstellungen dieser App.
    static let library: [Patch] = [
        Patch(name: "Dämmerung", wave: .saw, detuneCents: 9, attack: 0.6, decay: 1.2, sustain: 0.8, release: 1.8,
              cutoff: 1400, resonance: 0.15, filterEnvAmount: 0.8, filterDecay: 1.5, lfoRate: 0.15, lfoDepth: 0.3,
              delayMix: 0.18, delayBeats: 0.75, delayFeedback: 0.4, reverbMix: 0.45, reverbSize: 0.9, gain: 0.32),
        Patch(name: "Glaswerk", wave: .fm, attack: 0.002, decay: 1.6, sustain: 0.0, release: 1.2,
              cutoff: 9000, resonance: 0.0, fmRatio: 3.5, fmIndex: 3, fmDecay: 0.5,
              delayMix: 0.2, delayBeats: 0.5, delayFeedback: 0.35, reverbMix: 0.4, reverbSize: 0.85, gain: 0.45),
        Patch(name: "Nebelbank", wave: .supersaw, detuneCents: 22, attack: 1.4, decay: 2, sustain: 0.9, release: 3,
              cutoff: 900, resonance: 0.1, lfoRate: 0.08, lfoDepth: 0.6,
              delayMix: 0.1, delayBeats: 1.5, delayFeedback: 0.5, reverbMix: 0.65, reverbSize: 0.97, gain: 0.26),
        Patch(name: "Kupferzupf", wave: .pluck, attack: 0.001, decay: 2, sustain: 0, release: 0.8,
              cutoff: 6000, resonance: 0.1, pluckDamping: 0.45,
              delayMix: 0.22, delayBeats: 0.75, delayFeedback: 0.3, reverbMix: 0.25, reverbSize: 0.7, gain: 0.6),
        Patch(name: "Morgentau", wave: .sine, attack: 0.02, decay: 0.9, sustain: 0.5, release: 1.0,
              cutoff: 8000, vibrato: 0.05,
              delayMix: 0.15, delayBeats: 0.5, delayFeedback: 0.3, reverbMix: 0.35, reverbSize: 0.8, gain: 0.5),
        Patch(name: "Orgelhaus", wave: .organ, attack: 0.01, decay: 0.1, sustain: 1, release: 0.15,
              cutoff: 7000, lfoRate: 6, lfoDepth: 0.05, vibrato: 0.08,
              delayMix: 0.0, reverbMix: 0.3, reverbSize: 0.75, gain: 0.32),
        Patch(name: "Schwebe", wave: .triangle, detuneCents: 12, attack: 0.4, decay: 1, sustain: 0.85, release: 1.5,
              cutoff: 3000, lfoRate: 0.3, lfoDepth: 0.2, vibrato: 0.06,
              delayMix: 0.25, delayBeats: 0.75, delayFeedback: 0.45, reverbMix: 0.5, reverbSize: 0.9, gain: 0.45),
        Patch(name: "Stromlinie", wave: .square, detuneCents: 6, pulseWidth: 0.4, attack: 0.005, decay: 0.4, sustain: 0.6, release: 0.3,
              cutoff: 2200, resonance: 0.45, filterEnvAmount: 2, filterDecay: 0.3,
              delayMix: 0.3, delayBeats: 0.75, delayFeedback: 0.45, reverbMix: 0.25, reverbSize: 0.7, gain: 0.28),
        Patch(name: "Brummbass", wave: .saw, detuneCents: 4, octave: -2, attack: 0.005, decay: 0.5, sustain: 0.7, release: 0.2,
              cutoff: 500, resonance: 0.4, filterEnvAmount: 2.2, filterDecay: 0.25,
              delayMix: 0, reverbMix: 0.08, reverbSize: 0.5, gain: 0.45),
        Patch(name: "Polarlicht", wave: .supersaw, detuneCents: 28, attack: 0.08, decay: 1, sustain: 0.8, release: 1.2,
              cutoff: 5000, resonance: 0.2, filterEnvAmount: 0.6, filterDecay: 0.8,
              delayMix: 0.25, delayBeats: 0.75, delayFeedback: 0.4, reverbMix: 0.4, reverbSize: 0.9, gain: 0.24),
        Patch(name: "Holzflöte", wave: .triangle, attack: 0.08, decay: 0.3, sustain: 0.85, release: 0.35,
              cutoff: 2600, vibrato: 0.15,
              delayMix: 0.12, delayBeats: 0.5, delayFeedback: 0.25, reverbMix: 0.35, reverbSize: 0.75, gain: 0.5),
        Patch(name: "Tiefsee", wave: .saw, detuneCents: 15, octave: -1, attack: 1.0, decay: 2, sustain: 0.9, release: 2.5,
              cutoff: 450, resonance: 0.35, lfoRate: 0.12, lfoDepth: 1.0,
              delayMix: 0.2, delayBeats: 1.0, delayFeedback: 0.5, reverbMix: 0.6, reverbSize: 0.95, gain: 0.35),
        Patch(name: "Spieluhr", wave: .fm, octave: 1, attack: 0.001, decay: 0.8, sustain: 0, release: 0.6,
              cutoff: 10000, fmRatio: 5, fmIndex: 1.5, fmDecay: 0.2,
              delayMix: 0.3, delayBeats: 0.5, delayFeedback: 0.4, reverbMix: 0.45, reverbSize: 0.85, gain: 0.4),
        Patch(name: "Wellenbrecher", wave: .square, detuneCents: 10, pulseWidth: 0.3, attack: 0.15, decay: 0.8, sustain: 0.8, release: 0.9,
              cutoff: 1200, resonance: 0.5, lfoRate: 0.5, lfoDepth: 1.2,
              delayMix: 0.25, delayBeats: 0.75, delayFeedback: 0.5, reverbMix: 0.4, reverbSize: 0.85, gain: 0.28),
        Patch(name: "Mondharfe", wave: .pluck, attack: 0.001, decay: 3, sustain: 0, release: 1.5,
              cutoff: 4500, pluckDamping: 0.2,
              delayMix: 0.3, delayBeats: 1.0, delayFeedback: 0.45, reverbMix: 0.6, reverbSize: 0.95, gain: 0.55),
        Patch(name: "Samtkeys", wave: .fm, attack: 0.003, decay: 1.4, sustain: 0.3, release: 0.7,
              cutoff: 5000, lfoRate: 4.5, lfoDepth: 0.08, fmRatio: 1, fmIndex: 1.8, fmDecay: 0.8,
              delayMix: 0.12, delayBeats: 0.5, delayFeedback: 0.3, reverbMix: 0.3, reverbSize: 0.75, gain: 0.45),
        Patch(name: "Funkenflug", wave: .square, pulseWidth: 0.25, octave: 1, attack: 0.001, decay: 0.18, sustain: 0.0, release: 0.15,
              cutoff: 3500, resonance: 0.3, filterEnvAmount: 1.5, filterDecay: 0.12,
              delayMix: 0.35, delayBeats: 0.75, delayFeedback: 0.5, reverbMix: 0.3, reverbSize: 0.8, gain: 0.32),
    ]
}
