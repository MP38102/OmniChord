import SwiftUI
import UIKit

/// Berührungsfläche auf UIKit-Basis. SwiftUI-Gesten auf Nachbar-Views blockieren sich gegenseitig,
/// UIKit-Views bekommen ihre Finger dagegen unabhängig voneinander. So lassen sich Pads und
/// Joystick gleichzeitig spielen.
struct TouchArea: UIViewRepresentable {
    var onBegan: (CGPoint) -> Void = { _ in }
    var onMoved: (CGPoint) -> Void = { _ in }
    var onEnded: () -> Void = {}

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isMultipleTouchEnabled = false
        view.isExclusiveTouch = false
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onBegan = onBegan
        view.onMoved = onMoved
        view.onEnded = onEnded
    }

    final class TouchView: UIView {
        var onBegan: (CGPoint) -> Void = { _ in }
        var onMoved: (CGPoint) -> Void = { _ in }
        var onEnded: () -> Void = {}
        private weak var activeTouch: UITouch?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard activeTouch == nil, let t = touches.first else { return }
            activeTouch = t
            onBegan(t.location(in: self))
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = activeTouch, touches.contains(t) else { return }
            onMoved(t.location(in: self))
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = activeTouch, touches.contains(t) else { return }
            activeTouch = nil
            onEnded()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            touchesEnded(touches, with: event)
        }
    }
}
