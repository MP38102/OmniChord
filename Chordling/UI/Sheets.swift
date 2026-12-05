import SwiftUI

/// Das Menü: alles, was man nicht beim Spielen braucht.
struct MenuSheet: View {
    @EnvironmentObject var model: ChordlingModel
    @EnvironmentObject var library: LoopLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var savedName: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Tonart") {
                    Picker("Grundton", selection: $model.key) {
                        ForEach(MusicalKey.allCases) { Text($0.name).tag($0) }
                    }
                    Picker("Tongeschlecht", selection: $model.scale) {
                        ForEach(ScaleMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Stepper("Oktave \(model.octave)", value: $model.octave, in: 2...6)
                }

                Section("Sound") {
                    Picker("Sound", selection: $model.patchIndex) {
                        ForEach(Array(Patch.library.enumerated()), id: \.offset) { i, p in
                            Text(p.name).tag(i)
                        }
                    }
                    Picker("Spielmodus", selection: $model.playMode) {
                        ForEach(PlayMode.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Picker("Arpeggiator", selection: $model.arpRate) {
                        Text("Achtel").tag(0.5)
                        Text("Sechzehntel").tag(0.25)
                        Text("Triolen").tag(1.0 / 3)
                        Text("Zweiunddreißigstel").tag(0.125)
                    }
                }

                Section {
                    HStack {
                        Text("Tempo")
                        Slider(value: $model.bpm, in: 40...220, step: 1).tint(Theme.amber)
                        Text("\(Int(model.bpm))").monospacedDigit().frame(width: 36, alignment: .trailing)
                    }
                    Picker("Länge", selection: $model.bars) {
                        ForEach([1, 2, 4, 8], id: \.self) { Text("\($0) \($0 == 1 ? "Takt" : "Takte")").tag($0) }
                    }
                    .disabled(model.transport.layerCount > 0)
                    Toggle("Metronom", isOn: $model.metronome)
                    Button(savedName.map { "Gespeichert als \($0)" } ?? "Loop speichern") {
                        let name = "Loop \(library.loops.count + 1)"
                        if let loop = model.currentLoop(named: name) {
                            library.add(loop)
                            savedName = name
                        }
                    }
                    .disabled(model.transport.layerCount == 0 || savedName != nil)
                    NavigationLink("Bibliothek (\(library.loops.count))") {
                        LibraryList { dismiss() }
                    }
                } header: {
                    Text("Looper")
                } footer: {
                    if model.transport.layerCount > 0 {
                        Text("Die Länge lässt sich ändern, sobald alle Spuren entfernt sind.")
                    }
                }

                Section {
                    Toggle("MIDI senden", isOn: $model.midiEnabled)
                } header: {
                    Text("MIDI")
                } footer: {
                    Text("Andere Apps finden Chordling als MIDI-Quelle. Angeschlossene Geräte, etwa ein Mac per USB, bekommen die Noten automatisch.")
                }

                Section("Joystick") {
                    LabeledContent("Oben", value: "Septakkord")
                    LabeledContent("Oben rechts", value: "Nonakkord")
                    LabeledContent("Rechts", value: "sus4")
                    LabeledContent("Unten rechts", value: "sus2")
                    LabeledContent("Unten", value: "Power-Chord")
                    LabeledContent("Unten links", value: "Weite Lage")
                    LabeledContent("Links", value: "Dur und Moll tauschen")
                    LabeledContent("Oben links", value: "Eine Oktave höher")
                }
            }
            .navigationTitle("Menü")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .tint(Theme.amber)
    }
}

/// Gespeicherte Loops: antippen lädt, Teilen exportiert eine WAV-Datei.
struct LibraryList: View {
    @EnvironmentObject var model: ChordlingModel
    @EnvironmentObject var library: LoopLibrary
    let onLoad: () -> Void
    @State private var exportURL: URL?
    @State private var exporting: UUID?
    @State private var renaming: SavedLoop?
    @State private var newName = ""
    @State private var errorText: String?

    var body: some View {
        Group {
            if library.loops.isEmpty {
                ContentUnavailableView("Noch keine Loops",
                                       systemImage: "waveform",
                                       description: Text("Nimm eine Spur auf und tippe im Menü auf Loop speichern."))
            } else {
                List {
                    ForEach(library.loops) { loop in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(loop.name).font(.headline)
                                Text("\(loop.key.name) \(loop.mode.label), \(Int(loop.bpm)) BPM, \(loop.bars) \(loop.bars == 1 ? "Takt" : "Takte"), \(loop.layers.count) \(loop.layers.count == 1 ? "Spur" : "Spuren")")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if exporting == loop.id {
                                ProgressView()
                            } else {
                                Button { export(loop) } label: { Image(systemName: "square.and.arrow.up") }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Als WAV teilen")
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            model.load(loop)
                            onLoad()
                        }
                        .contextMenu {
                            Button("Umbenennen") { renaming = loop; newName = loop.name }
                        }
                    }
                    .onDelete { library.delete(at: $0) }
                }
            }
        }
        .navigationTitle("Bibliothek")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { item in
            ShareSheet(items: [item.url])
        }
        .alert("Umbenennen", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Sichern") { if let r = renaming { library.rename(r, to: newName) }; renaming = nil }
            Button("Abbrechen", role: .cancel) { renaming = nil }
        }
        .alert("Export hat nicht geklappt", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button("OK") { errorText = nil }
        } message: { Text(errorText ?? "") }
    }

    private func export(_ loop: SavedLoop) {
        exporting = loop.id
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try WavExporter.export(loop: loop) }
            }.value
            exporting = nil
            switch result {
            case .success(let url): exportURL = url
            case .failure(let error): errorText = error.localizedDescription
            }
        }
    }
}

struct ShareItem: Identifiable {
    let url: URL
    var id: URL { url }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
