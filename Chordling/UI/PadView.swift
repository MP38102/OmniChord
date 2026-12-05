import SwiftUI

/// Ein Akkord-Pad. Reagiert sofort beim Berühren, nicht erst beim Loslassen.
struct PadView: View {
    @EnvironmentObject var model: ChordlingModel
    let degree: Int
    @State private var isDown = false

    var body: some View {
        let active = model.activeDegree == degree
        let chord = model.chord(for: degree)
        let glow = active ? Double(0.55 + min(model.transport.liveLevel * 1.2, 0.45)) : 0

        ZStack(alignment: .bottomLeading) {
            GlassBackground(cornerRadius: 24, glow: glow)
            VStack(alignment: .leading, spacing: 2) {
                Text(MusicTheory.romanNumerals[degree])
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(active ? Theme.nightDeep.opacity(0.7) : Theme.mist.opacity(0.5))
                Text(chord.name)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(active ? Theme.nightDeep : Theme.mist)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
            .padding(14)
        }
        .scaleEffect(isDown ? 0.96 : 1)
        .animation(.spring(response: 0.22, dampingFraction: 0.6), value: isDown)
        .animation(.easeOut(duration: 0.25), value: active)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !isDown { isDown = true; model.padDown(degree) }
                }
                .onEnded { _ in
                    isDown = false
                    model.padUp(degree)
                }
        )
        .accessibilityLabel("Stufe \(degree + 1), \(chord.name)")
        .accessibilityAddTraits(.isButton)
    }
}

/// Die sieben Pads: oben I bis IV, unten V bis VII.
struct PadGrid: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) { ForEach(0..<4, id: \.self) { PadView(degree: $0) } }
            HStack(spacing: 10) { ForEach(4..<7, id: \.self) { PadView(degree: $0) } }
        }
    }
}
