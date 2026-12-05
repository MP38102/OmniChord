import SwiftUI

/// Hauptbildschirm im Querformat: links Anzeige, Joystick und Sound, rechts Pads und Looper.
struct InstrumentView: View {
    @EnvironmentObject var model: ChordlingModel
    @State private var showSettings = false
    @State private var showLibrary = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            AmbientGlow(level: Double(model.transport.liveLevel))
                .ignoresSafeArea()
                .allowsHitTesting(false)

            HStack(spacing: 18) {
                VStack(spacing: 12) {
                    ChordDisplay()
                    JoystickView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    SoundSelector()
                }
                .frame(width: 230)

                VStack(spacing: 12) {
                    TopBar(showSettings: $showSettings, showLibrary: $showLibrary)
                    PadGrid()
                    TransportBar()
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 20)
            .padding(.top, 12)
            .padding(.bottom, 14)
            .ignoresSafeArea(.container, edges: [.trailing, .bottom])
        }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .sheet(isPresented: $showLibrary) { LibrarySheet() }
    }
}

/// Weiches Bernstein-Leuchten im Hintergrund, das mit der Lautstärke atmet.
struct AmbientGlow: View {
    let level: Double

    var body: some View {
        GeometryReader { geo in
            RadialGradient(colors: [Theme.amber.opacity(0.08 + min(level, 1) * 0.22), .clear],
                           center: .init(x: 0.7, y: 0.55), startRadius: 10, endRadius: geo.size.width * 0.6)
                .animation(.easeOut(duration: 0.2), value: level)
        }
    }
}

/// Große Anzeige des gerade gespielten Akkords.
struct ChordDisplay: View {
    @EnvironmentObject var model: ChordlingModel

    var body: some View {
        VStack(spacing: 2) {
            Text(model.activeDegree == nil ? "Chordling" : model.chordName)
                .font(.system(size: model.activeDegree == nil ? 22 : 34, weight: .semibold, design: .rounded))
                .foregroundStyle(model.activeDegree == nil ? Theme.mist.opacity(0.6) : Theme.amber)
                .contentTransition(.numericText())
                .animation(.snappy(duration: 0.15), value: model.chordName)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("\(model.key.name) \(model.scale.label)  \(model.playMode.label)")
                .font(Theme.mono)
                .foregroundStyle(Theme.mist.opacity(0.55))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(GlassBackground(cornerRadius: 18))
    }
}

/// Soundwahl mit Pfeilen, Name in der Mitte.
struct SoundSelector: View {
    @EnvironmentObject var model: ChordlingModel

    var body: some View {
        HStack {
            RoundButton(systemName: "chevron.left", size: 34) { model.nextPatch(-1) }
            Menu {
                ForEach(Array(Patch.library.enumerated()), id: \.offset) { i, p in
                    Button(p.name) { model.patchIndex = i }
                }
            } label: {
                VStack(spacing: 0) {
                    Text(model.patch.name.uppercased())
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.mist)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(model.patchIndex + 1) / \(Patch.library.count)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(Theme.mist.opacity(0.45))
                }
                .frame(maxWidth: .infinity)
            }
            RoundButton(systemName: "chevron.right", size: 34) { model.nextPatch(1) }
        }
        .padding(6)
        .background(GlassBackground(cornerRadius: 22))
    }
}

/// Obere Leiste: Spielmodus, Tonart, Tempo, Bibliothek und Einstellungen.
struct TopBar: View {
    @EnvironmentObject var model: ChordlingModel
    @Binding var showSettings: Bool
    @Binding var showLibrary: Bool

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(PlayMode.allCases, id: \.self) { mode in
                    Button {
                        model.playMode = mode
                    } label: {
                        Text(mode.label)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .foregroundStyle(model.playMode == mode ? Theme.nightDeep : Theme.mist)
                            .background(Capsule().fill(model.playMode == mode ? Theme.amber : .clear))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(GlassBackground(cornerRadius: 20))
            .layoutPriority(2)

            Menu {
                Picker("Tonart", selection: $model.key) {
                    ForEach(MusicalKey.allCases) { Text($0.name).tag($0) }
                }
                Picker("Tongeschlecht", selection: $model.scale) {
                    ForEach(ScaleMode.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                Text("\(model.key.name) \(model.scale == .major ? "Dur" : "Moll")")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.mist)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(GlassBackground(cornerRadius: 20))
            }

            HStack(spacing: 6) {
                Button { model.bpm -= 1 } label: { Image(systemName: "minus") }
                Text("\(Int(model.bpm)) BPM")
                    .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                    .frame(minWidth: 64)
                Button { model.bpm += 1 } label: { Image(systemName: "plus") }
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.mist)
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(GlassBackground(cornerRadius: 20))

            Spacer(minLength: 0)

            RoundButton(systemName: "square.stack.3d.up", size: 38) { showLibrary = true }
            RoundButton(systemName: "slider.horizontal.3", size: 38) { showSettings = true }
        }
    }
}
