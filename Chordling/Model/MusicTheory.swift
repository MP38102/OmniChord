import Foundation

/// Die zwölf Tonarten. rawValue = Halbtöne über C.
enum MusicalKey: Int, CaseIterable, Codable, Identifiable {
    case c = 0, cSharp, d, eFlat, e, f, fSharp, g, aFlat, a, bFlat, b
    var id: Int { rawValue }

    var name: String {
        ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"][rawValue]
    }
}

enum ScaleMode: String, CaseIterable, Codable {
    case major, minor

    var label: String { self == .major ? "Dur" : "Moll" }

    /// Halbton-Abstände der sieben Stufen vom Grundton.
    var steps: [Int] {
        switch self {
        case .major: return [0, 2, 4, 5, 7, 9, 11]
        case .minor: return [0, 2, 3, 5, 7, 8, 10]
        }
    }
}

/// Richtung, in die der Joystick gedrückt wird. Jede Richtung formt den Akkord anders um.
enum ChordShape: Int, CaseIterable, Codable {
    case plain        // Mitte: Dreiklang der Stufe
    case seventh      // oben
    case ninth        // oben rechts
    case sus4         // rechts
    case sus2         // unten rechts
    case power        // unten
    case open         // unten links: weite Lage
    case flipQuality  // links: Dur <-> Moll tauschen
    case octaveUp     // oben links: eine Oktave höher

    /// Kurzer Text für die Anzeige am Joystick.
    var label: String {
        switch self {
        case .plain: return ""
        case .seventh: return "7"
        case .ninth: return "9"
        case .sus4: return "sus4"
        case .sus2: return "sus2"
        case .power: return "5"
        case .open: return "weit"
        case .flipQuality: return "Dur/Moll"
        case .octaveUp: return "+8va"
        }
    }

    /// Ordnet einen Joystick-Ausschlag (x nach rechts, y nach oben, je -1...1) einer Form zu.
    static func from(x: Double, y: Double, deadZone: Double = 0.35) -> ChordShape {
        let r = (x * x + y * y).squareRoot()
        guard r > deadZone else { return .plain }
        // Winkel 0 = rechts, gegen den Uhrzeigersinn. In 8 Sektoren à 45 Grad teilen.
        var angle = atan2(y, x) * 180 / .pi
        if angle < 0 { angle += 360 }
        let sector = Int(((angle + 22.5).truncatingRemainder(dividingBy: 360)) / 45)
        switch sector {
        case 0: return .sus4
        case 1: return .ninth
        case 2: return .seventh
        case 3: return .octaveUp
        case 4: return .flipQuality
        case 5: return .open
        case 6: return .power
        default: return .sus2
        }
    }
}

struct Chord: Equatable {
    var notes: [Int]   // MIDI-Notennummern, aufsteigend
    var name: String
}

enum MusicTheory {
    static let romanNumerals = ["I", "II", "III", "IV", "V", "VI", "VII"]

    /// Baut den Akkord für eine Stufe (0...6) in der gewählten Tonart.
    /// - Parameter baseOctave: MIDI-Oktave des Grundtons (4 -> C4 = 60).
    static func chord(degree: Int, key: MusicalKey, mode: ScaleMode, shape: ChordShape, baseOctave: Int = 4) -> Chord {
        let steps = mode.steps
        func scaleNote(_ index: Int) -> Int {
            // Ton der Tonleiter, beliebig weit über die Oktave hinaus.
            let octave = index / 7
            return steps[index % 7] + 12 * octave
        }
        let rootOffset = steps[degree]
        let rootMidi = 12 * (baseOctave + 1) + key.rawValue + rootOffset

        // Intervalle relativ zum Grundton aus der Tonleiter ableiten (leitereigen).
        let third = scaleNote(degree + 2) - rootOffset
        let fifth = scaleNote(degree + 4) - rootOffset
        let seventh = scaleNote(degree + 6) - rootOffset
        let ninth = scaleNote(degree + 8) - rootOffset

        var intervals: [Int]
        var thirdInterval = third
        switch shape {
        case .plain, .octaveUp, .open:
            intervals = [0, third, fifth]
        case .seventh:
            intervals = [0, third, fifth, seventh]
        case .ninth:
            intervals = [0, third, fifth, seventh, ninth]
        case .sus4:
            intervals = [0, 5, fifth]
        case .sus2:
            intervals = [0, 2, fifth]
        case .power:
            intervals = [0, 7, 12]
        case .flipQuality:
            thirdInterval = third == 4 ? 3 : 4
            intervals = [0, thirdInterval, fifth]
        }

        if shape == .open {
            // Terz eine Oktave hoch, Grundton zusätzlich eine Oktave tiefer.
            intervals = [-12, 0, fifth, third + 12]
        }
        if shape == .octaveUp {
            intervals = intervals.map { $0 + 12 }
        }

        let notes = intervals.map { rootMidi + $0 }.sorted()
        return Chord(notes: notes, name: chordName(rootMidi: rootMidi, third: thirdInterval, fifth: fifth, shape: shape, seventh: seventh))
    }

    static func noteName(_ midi: Int) -> String {
        MusicalKey(rawValue: ((midi % 12) + 12) % 12)!.name
    }

    private static func chordName(rootMidi: Int, third: Int, fifth: Int, shape: ChordShape, seventh: Int) -> String {
        let root = noteName(rootMidi)
        let minor = third == 3
        let diminished = fifth == 6
        var quality = diminished ? "dim" : (minor ? "m" : "")
        switch shape {
        case .seventh, .ninth:
            let ext = shape == .seventh ? "7" : "9"
            if diminished { quality = "m"; return root + quality + ext + "b5" }
            if !minor && seventh == 11 { return root + "maj" + ext }
            return root + quality + ext
        case .sus4: return root + "sus4"
        case .sus2: return root + "sus2"
        case .power: return root + "5"
        default: return root + quality
        }
    }
}
