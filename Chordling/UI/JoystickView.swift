import SwiftUI

/// Joystick zum Umformen des Akkords. Die acht Richtungen sind leise beschriftet.
struct JoystickView: View {
    @EnvironmentObject var model: ChordlingModel
    @State private var offset: CGSize = .zero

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

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            let knob = size * 0.34
            let travel = radius - knob / 2 - 6

            ZStack {
                // Grundfläche
                Circle().fill(.ultraThinMaterial).opacity(0.5)
                Circle().fill(RadialGradient(colors: [Theme.nightLift.opacity(0.6), Theme.nightDeep.opacity(0.9)],
                                             center: .center, startRadius: 0, endRadius: radius))
                Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                Circle().inset(by: radius * 0.28).strokeBorder(Color.white.opacity(0.05), lineWidth: 1)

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
                    .fill(RadialGradient(colors: [Theme.amber, Theme.amberDeep], center: .init(x: 0.35, y: 0.3),
                                         startRadius: 1, endRadius: knob * 0.7))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                    .frame(width: knob, height: knob)
                    .shadow(color: Theme.amber.opacity(model.shape == .plain ? 0.3 : 0.8), radius: model.shape == .plain ? 8 : 18)
                    .offset(offset)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        var dx = value.location.x - radius
                        var dy = value.location.y - radius
                        let len = (dx * dx + dy * dy).squareRoot()
                        if len > travel { dx *= travel / len; dy *= travel / len }
                        offset = CGSize(width: dx, height: dy)
                        model.joystick(x: dx / travel, y: -dy / travel)
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { offset = .zero }
                        model.joystickReleased()
                    }
            )
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Joystick zum Umformen des Akkords")
    }
}

