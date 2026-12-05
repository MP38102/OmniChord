import SwiftUI

/// Hauptbildschirm im Querformat, aufgebaut wie ein kleines Hardware-Instrument:
/// links Anzeige und Joystick, rechts die sieben Pads, darunter eine schmale Looper-Leiste.
/// Alles Seltene (Tonart, Tempo, Takte, Bibliothek) liegt im Menü.
struct InstrumentView: View {
    @EnvironmentObject var model: ChordlingModel
    @State private var showMenu = false

    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 400
            let gap: CGFloat = compact ? 8 : 12
            let side = min(max(geo.size.width * 0.27, 165), 250)

            HStack(spacing: gap) {
                VStack(spacing: gap) {
                    Readout(showMenu: $showMenu)
                    JoystickView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(width: side)

                VStack(spacing: gap) {
                    PadGrid(gap: gap)
                    TransportBar(compact: compact, showMenu: $showMenu)
                }
            }
            .padding(compact ? 10 : 14)
        }
        .background(Theme.night.ignoresSafeArea())
        .sheet(isPresented: $showMenu) { MenuSheet() }
    }
}

/// Die Anzeige: das einzige Element mit Bernstein-Schrift. Zeigt Akkord, Tonart, Modus und Sound.
struct Readout: View {
    @EnvironmentObject var model: ChordlingModel
    @Binding var showMenu: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center) {
                Text(model.activeDegree == nil ? "Chordling" : model.chordName)
                    .font(.system(size: model.activeDegree == nil ? 20 : 30, weight: .semibold, design: .rounded))
                    .foregroundStyle(model.activeDegree == nil ? Theme.mist.opacity(0.7) : Theme.amber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.12), value: model.chordName)
                    .frame(height: 36, alignment: .leading)
                Spacer(minLength: 4)
                Button { showMenu = true } label: {
                    Text("\(model.key.name) \(model.scale == .major ? "Dur" : "Moll")")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.amber.opacity(0.75))
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tonart \(model.key.name) \(model.scale.label), Menü öffnen")
            }

            HStack(spacing: 0) {
                Button { model.nextPatch(-1) } label: {
                    Image(systemName: "chevron.left").frame(width: 28, height: 28)
                }
                .accessibilityLabel("Vorheriger Sound")
                Text(model.patch.name.uppercased())
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(0.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                Button { model.nextPatch(1) } label: {
                    Image(systemName: "chevron.right").frame(width: 28, height: 28)
                }
                .accessibilityLabel("Nächster Sound")
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Theme.mist)
            .background(Capsule().fill(Theme.nightLift.opacity(0.6)))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.nightDeep)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.amber.opacity(0.18), lineWidth: 1))
        )
    }
}
