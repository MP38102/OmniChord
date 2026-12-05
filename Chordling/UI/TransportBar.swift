import SwiftUI

/// Untere Leiste: Aufnahme, Wiedergabe, Spuren, Schleifenlänge, Metronom, Speichern.
struct TransportBar: View {
    @EnvironmentObject var model: ChordlingModel
    @EnvironmentObject var library: LoopLibrary
    @State private var savedFlash = false

    var body: some View {
        let t = model.transport
        HStack(spacing: 10) {
            RecordButton(state: t.recordState, disabled: t.layerCount >= SynthCore.maxLayers && t.recordState == .idle) {
                model.record()
            }
            RoundButton(systemName: t.isPlaying ? "pause.fill" : "play.fill", active: t.isPlaying, size: 40) {
                model.togglePlay()
            }
            RoundButton(systemName: "arrow.uturn.backward", size: 40) { model.undo() }

            // Fortschritt und Spuren
            VStack(spacing: 6) {
                ProgressTrack(progress: t.progress, recording: t.recordState == .recording, bars: model.bars, beatInBar: t.beatInBar, playing: t.isPlaying)
                    .frame(height: 8)
                HStack(spacing: 8) {
                    ForEach(0..<SynthCore.maxLayers, id: \.self) { i in
                        LayerChip(index: i, filled: i < t.layerCount, recording: t.recordState != .idle && i == t.layerCount)
                    }
                    Spacer(minLength: 4)
                    Text(timeString(t.seconds))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(Theme.amber.opacity(0.9))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(GlassBackground(cornerRadius: 18))

            Menu {
                ForEach([1, 2, 4, 8], id: \.self) { n in
                    Button("\(n) \(n == 1 ? "Takt" : "Takte")") { model.bars = n }
                }
            } label: {
                Text("\(model.bars)T")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(t.layerCount > 0 ? Theme.mist.opacity(0.35) : Theme.mist)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Material.ultraThinMaterial.opacity(0.6)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.15)))
            }
            .disabled(t.layerCount > 0)

            RoundButton(systemName: "metronome", tint: Theme.amber, active: model.metronome, subtle: true, size: 40) { model.metronome.toggle() }

            RoundButton(systemName: savedFlash ? "checkmark" : "tray.and.arrow.down", active: savedFlash, size: 40) {
                let name = "Loop \(library.loops.count + 1)"
                if let loop = model.currentLoop(named: name) {
                    library.add(loop)
                    withAnimation { savedFlash = true }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { withAnimation { savedFlash = false } }
                }
            }
            .opacity(t.layerCount > 0 ? 1 : 0.4)
            .disabled(t.layerCount == 0)
        }
        .frame(height: 58)
    }

    private func timeString(_ s: Double) -> String {
        let total = Int(s)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct RecordButton: View {
    let state: RecordState
    let disabled: Bool
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Material.ultraThinMaterial.opacity(0.6))
                Circle().strokeBorder(Color.white.opacity(0.15))
                Circle()
                    .fill(Theme.record)
                    .frame(width: state == .idle ? 16 : 20, height: state == .idle ? 16 : 20)
                    .opacity(state == .armed ? (pulse ? 1 : 0.3) : 1)
                    .shadow(color: Theme.record.opacity(state == .recording ? 0.9 : 0), radius: 10)
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .opacity(disabled ? 0.35 : 1)
        .disabled(disabled)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.5).repeatForever()) { pulse = true }
        }
        .accessibilityLabel(state == .recording ? "Aufnahme beenden" : "Aufnahme starten")
    }
}

struct ProgressTrack: View {
    let progress: Double
    let recording: Bool
    let bars: Int
    let beatInBar: Int
    let playing: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                // Taktstriche
                ForEach(1..<max(bars, 1), id: \.self) { b in
                    Rectangle().fill(Color.white.opacity(0.2))
                        .frame(width: 1)
                        .offset(x: geo.size.width * CGFloat(b) / CGFloat(bars))
                }
                Capsule()
                    .fill(recording ? Theme.record : Theme.amber)
                    .frame(width: max(8, geo.size.width * progress))
                    .opacity(playing ? 1 : 0.3)
            }
        }
    }
}

/// Kleiner Punkt für eine Spur. Lange drücken öffnet die Lautstärke.
struct LayerChip: View {
    @EnvironmentObject var model: ChordlingModel
    let index: Int
    let filled: Bool
    let recording: Bool
    @State private var showVolume = false

    var body: some View {
        Button { if filled { showVolume = true } } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(recording ? Theme.record : (filled ? Theme.amber : Color.clear))
                    .overlay(Circle().strokeBorder(Theme.mist.opacity(0.5)))
                    .frame(width: 10, height: 10)
                Text("\(index + 1)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.mist.opacity(filled ? 0.9 : 0.4))
            }
        }
        .buttonStyle(.plain)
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
