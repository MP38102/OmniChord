import SwiftUI

/// Ein Akkord-Pad. Reagiert sofort beim Berühren. Leuchtet bernsteinfarben, solange es klingt.
struct PadView: View {
    @EnvironmentObject var model: ChordlingModel
    let degree: Int
    @State private var isDown = false

    var body: some View {
        let active = model.activeDegree == degree
        let chord = model.chord(for: degree)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        ZStack(alignment: .topLeading) {
            shape.fill(active ? Theme.amber : Theme.pad)
            shape.strokeBorder(active ? Color.white.opacity(0.35) : Color.white.opacity(0.07), lineWidth: 1)

            Text("\(degree + 1)")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(active ? Theme.nightDeep.opacity(0.6) : Theme.mist.opacity(0.4))
                .padding(10)

            Text(chord.name)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(active ? Theme.nightDeep : Theme.mist)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .shadow(color: Theme.amber.opacity(active ? 0.45 : 0), radius: active ? 14 : 0)
        .scaleEffect(isDown ? 0.97 : 1)
        .animation(.spring(response: 0.2, dampingFraction: 0.65), value: isDown)
        .animation(.easeOut(duration: 0.12), value: active)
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

/// Die sieben Pads: oben 1 bis 4, unten 5 bis 7.
struct PadGrid: View {
    var gap: CGFloat = 10

    var body: some View {
        VStack(spacing: gap) {
            HStack(spacing: gap) { ForEach(0..<4, id: \.self) { PadView(degree: $0) } }
            HStack(spacing: gap) { ForEach(4..<7, id: \.self) { PadView(degree: $0) } }
        }
    }
}
