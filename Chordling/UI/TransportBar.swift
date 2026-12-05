import SwiftUI

/// Schmale Leiste unter den Pads: Aufnahme, Wiedergabe, Rückgängig, Schleife mit Spuren, Spielmodus, Menü.
struct TransportBar: View {
    @EnvironmentObject var model: ChordlingModel
    var compact = false
    @Binding var showMenu: Bool

    var body: some View {
        let t = model.transport
        let size: CGFloat = compact ? 40 : 44

        HStack(spacing: compact ? 8 : 10) {
            RecordButton(state: t.recordState,
                         disabled: t.layerCount >= SynthCore.maxLayers && t.recordState == .idle,
                         size: size) { model.record() }
            RoundButton(systemName: t.isPlaying ? "pause.fill" : "play.fill", active: t.isPlaying, size: size,
                        label: t.isPlaying ? "Anhalten" : "Abspielen") { model.togglePlay() }
            RoundButton(systemName: "arrow.uturn.backward", size: size, label: "Letzte Spur entfernen") { model.undo() }
                .opacity(t.layerCount > 0 || t.recordState != .idle ? 1 : 0.45)

            LoopStrip(snapshot: t, bars: model.bars, showTime: !compact)
                .frame(maxWidth: .infinity)
                .frame(height: size)

            Button { model.cycleMode() } label: {
                Text(model.playMode.label)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(model.playMode == .chord ? Theme.mist : Theme.amber)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .frame(height: size)
                    .background(Capsule().fill(Theme.nightLift))
                    .overlay(Capsule().strokeBorder(model.playMode == .chord ? Color.white.opacity(0.08) : Theme.amber.opacity(0.8), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Spielmodus \(model.playMode.label), tippen zum Wechseln")

            RoundButton(systemName: "line.3.horizontal", size: size, label: "Menü") { showMenu = true }
        }
    }
}

/// Fortschritt der Schleife mit Taktstrichen, drei Spur-Punkten und Zeit.
struct LoopStrip: View {
    let snapshot: TransportSnapshot
    let bars: Int
    var showTime = true

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(0..<SynthCore.maxLayers, id: \.self) { i in
                    LayerDot(index: i,
                             filled: i < snapshot.layerCount,
                             recording: snapshot.recordState != .idle && i == snapshot.layerCount)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    ForEach(1..<max(bars, 1), id: \.self) { b in
                        Rectangle().fill(Color.white.opacity(0.18))
                            .frame(width: 1)
                            .offset(x: geo.size.width * CGFloat(b) / CGFloat(bars))
                    }
                    Capsule()
                        .fill(snapshot.recordState == .recording ? Theme.record : Theme.amber)
                        .frame(width: max(6, geo.size.width * snapshot.progress))
                        .opacity(snapshot.isPlaying ? 1 : 0.25)
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity)
            }
            if showTime {
                Text(timeString(snapshot.seconds))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Theme.mist.opacity(0.7))
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .background(Capsule().fill(Theme.nightDeep))
    }

    private func timeString(_ s: Double) -> String {
        let total = Int(s)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct RecordButton: View {
    let state: RecordState
    let disabled: Bool
    var size: CGFloat = 44
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Theme.nightLift)
                Circle().strokeBorder(state == .idle ? Color.white.opacity(0.08) : Theme.record.opacity(0.8), lineWidth: 1.5)
                Group {
                    if state == .recording {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.record).frame(width: size * 0.3, height: size * 0.3)
                    } else {
                        Circle().fill(Theme.record).frame(width: size * 0.36, height: size * 0.36)
                    }
                }
                .opacity(state == .armed ? (pulse ? 1 : 0.3) : 1)
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .opacity(disabled ? 0.35 : 1)
        .disabled(disabled)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.5).repeatForever()) { pulse = true }
        }
        .accessibilityLabel(state == .recording ? "Aufnahme beenden" : (state == .armed ? "Aufnahme abbrechen" : "Aufnahme starten"))
    }
}

/// Punkt für eine Spur. Antippen öffnet die Lautstärke.
struct LayerDot: View {
    @EnvironmentObject var model: ChordlingModel
    let index: Int
    let filled: Bool
    let recording: Bool
    @State private var showVolume = false

    var body: some View {
        Button { if filled { showVolume = true } } label: {
            Circle()
                .fill(recording ? Theme.record : (filled ? Theme.amber : Color.clear))
                .overlay(Circle().strokeBorder(Theme.mist.opacity(filled || recording ? 0 : 0.4), lineWidth: 1.5))
                .frame(width: 10, height: 10)
                .frame(width: 18, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Spur \(index + 1)\(filled ? ", Lautstärke einstellen" : ", leer")")
        .popover(isPresented: $showVolume) {
            VStack(alignment: .leading) {
                Text("Spur \(index + 1)").font(.headline)
                Slider(value: Binding(
                    get: { Double(model.layerVolumes[index]) },
                    set: { model.setLayerVolume(index, Float($0)) }), in: 0...1)
                    .tint(Theme.amber)
                    .frame(width: 200)
            }
            .padding()
            .presentationCompactAdaptation(.popover)
        }
    }
}
