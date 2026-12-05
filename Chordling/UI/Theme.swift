import SwiftUI

/// Farben von Chordling: Nachtblau mit warmem Bernstein. Bernstein heißt immer "klingt gerade" oder "Anzeige".
enum Theme {
    static let night = Color(red: 0.047, green: 0.075, blue: 0.145)       // #0C1325, Grund
    static let nightDeep = Color(red: 0.020, green: 0.035, blue: 0.082)   // #050915, Anzeige
    static let nightLift = Color(red: 0.110, green: 0.157, blue: 0.267)   // #1C2844, Knöpfe
    static let pad = Color(red: 0.086, green: 0.125, blue: 0.220)         // #162038, Pads
    static let amber = Color(red: 1.0, green: 0.71, blue: 0.28)           // #FFB547
    static let mist = Color(red: 0.80, green: 0.85, blue: 0.94)           // #CCD9F0, Text
    static let record = Color(red: 1.0, green: 0.38, blue: 0.33)
}

/// Runder Funktionsknopf. Aktiv = Symbol in Farbe, Rand in Farbe. Nie vollflächig gefüllt,
/// damit nur die Pads leuchten.
struct RoundButton: View {
    let systemName: String
    var tint: Color = Theme.amber
    var active = false
    var size: CGFloat = 40
    var label: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(active ? tint : Theme.mist)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.nightLift))
                .overlay(Circle().strokeBorder(active ? tint.opacity(0.8) : Color.white.opacity(0.08), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
