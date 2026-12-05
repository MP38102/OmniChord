import SwiftUI

/// Farben und Formen von Chordling: Nachtblau mit warmem Bernstein.
enum Theme {
    static let night = Color(red: 0.035, green: 0.067, blue: 0.137)        // #091123
    static let nightDeep = Color(red: 0.016, green: 0.031, blue: 0.075)
    static let nightLift = Color(red: 0.086, green: 0.137, blue: 0.247)
    static let amber = Color(red: 1.0, green: 0.71, blue: 0.28)            // #FFB547
    static let amberDeep = Color(red: 0.93, green: 0.48, blue: 0.13)
    static let mist = Color(red: 0.74, green: 0.80, blue: 0.92)
    static let record = Color(red: 1.0, green: 0.38, blue: 0.33)

    static let background = LinearGradient(
        colors: [nightLift, night, nightDeep],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    static let mono = Font.system(.caption, design: .rounded).weight(.semibold)
}

/// Glasige Fläche mit feinem Rand, auf Wunsch mit Bernstein-Leuchten.
struct GlassBackground: View {
    var cornerRadius: CGFloat = 22
    var glow: Double = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape.fill(.ultraThinMaterial).opacity(0.55)
            shape.fill(Color.white.opacity(0.035))
            shape.fill(
                RadialGradient(colors: [Theme.amber.opacity(0.85 * glow), Theme.amberDeep.opacity(0.35 * glow), .clear],
                               center: .center, startRadius: 2, endRadius: 140))
            shape.strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.22 + 0.4 * glow), Color.white.opacity(0.04)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: 1)
        }
        .shadow(color: Theme.amber.opacity(0.55 * glow), radius: 18 * glow)
    }
}

/// Runder Glas-Knopf für die Bedienleiste.
struct RoundButton: View {
    let systemName: String
    var tint: Color = Theme.mist
    var active = false
    /// Aktiv nur durch farbiges Symbol zeigen, ohne gefüllten Kreis.
    var subtle = false
    var size: CGFloat = 40
    let action: () -> Void

    var body: some View {
        let filled = active && !subtle
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(filled ? Theme.nightDeep : (subtle && !active ? Theme.mist.opacity(0.5) : tint))
                .frame(width: size, height: size)
                .background {
                    Circle().fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(Material.ultraThinMaterial.opacity(0.6)))
                    Circle().strokeBorder(subtle && active ? tint.opacity(0.5) : Color.white.opacity(0.15), lineWidth: 1)
                }
                .shadow(color: filled ? tint.opacity(0.6) : .clear, radius: 8)
        }
        .buttonStyle(.plain)
    }
}
