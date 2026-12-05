import SwiftUI

/// Joystick zum Umformen des Akkords. Die acht Richtungen sind leise beschriftet.
struct JoystickView: View {
    @EnvironmentObject var model: ChordlingModel
    @State private var offset: CGSize = .zero
    @State private var touchStart: CGPoint?

    private struct Direction: Identifiable {
        let shape: ChordShape
        let angle: Double
        var id: Int { shape.rawValue }
    }

    private let directions: [Direction] = [
        Direction(shape: .sus4, angle: 0), Direction(shape: .ninth, angle: 45),
        Direction(shape: .seventh, angle: 90), Direction(shape: .octaveUp, angle: 135),
        Direction(shape: .flipQuality, angle: 180), Direction(shape: .open, angle: 225),
        Direction(shape: .power, angle: 270), Direction(shape: .sus2, angle: 315),
    ]

    /// Lange Beschriftungen links und rechts weiter nach innen rücken.
    private func labelRadius(_ shape: ChordShape, _ radius: CGFloat) -> CGFloat {
        switch shape {
        case .flipQuality: return radius - 34
        case .sus4: return radius - 26
        default: return radius - 20
        }
    }

    /// Der Knauf folgt dem Finger relativ zur Stelle, an der er aufgesetzt wurde,
    /// wie ein echter Stick. Ein Tippen allein formt den Akkord also nicht um.
    private func move(to point: CGPoint, radius: CGFloat, travel: CGFloat) {
        if touchStart == nil { touchStart = point }
        let start = touchStart ?? point
        var dx = (point.x - start.x) * 1.3
        var dy = (point.y - start.y) * 1.3
        let len = (dx * dx + dy * dy).squareRoot()
        if len > travel { dx *= travel / len; dy *= travel / len }
        offset = CGSize(width: dx, height: dy)
        model.joystick(x: dx / travel, y: -dy / travel)
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let knob = size * 0.34
            let travel = radius - knob / 2 - 6

            ZStack {
                // Grundfläche
                Circle().fill(Theme.nightDeep)
                Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                Circle().inset(by: radius * 0.3).strokeBorder(Color.white.opacity(0.04), lineWidth: 1)

                // Beschriftung der Richtungen
                ForEach(directions) { item in
                    let rad = item.angle * .pi / 180
                    let active = model.shape == item.shape
                    Text(item.shape.label)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(active ? Theme.amber : Theme.mist.opacity(0.35))
                        .position(x: radius + cos(rad) * labelRadius(item.shape, radius), y: radius - sin(rad) * labelRadius(item.shape, radius))
                }

                // Knauf
                Circle()
                    .fill(model.shape == .plain ? Theme.nightLift : Theme.amber)
                    .overlay(Circle().strokeBorder(model.shape == .plain ? Color.white.opacity(0.15) : Color.white.opacity(0.4), lineWidth: 1.5))
                    .overlay(Text(model.shape.label)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.nightDeep)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(4))
                    .frame(width: knob, height: knob)
                    .animation(.easeOut(duration: 0.1), value: model.shape)
                    .offset(offset)
            }
            .frame(width: size, height: size)
            .overlay(
                TouchArea(
                    onBegan: { point in move(to: point, radius: radius, travel: travel) },
                    onMoved: { point in move(to: point, radius: radius, travel: travel) },
                    onEnded: {
                        touchStart = nil
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { offset = .zero }
                        model.joystickReleased()
                    })
            )
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Joystick zum Umformen des Akkords")
    }
}

