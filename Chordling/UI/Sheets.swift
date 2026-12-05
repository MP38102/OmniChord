import SwiftUI

struct SettingsSheet: View {
    @EnvironmentObject var model: ChordlingModel
    @Environment(\.dismiss) private var dismiss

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
                    Stepper("Oktave: \(model.octave)", value: $model.octave, in: 2...6)
                }
                Section("Takt") {
                    HStack {
                        Text("Tempo")
                        Slider(value: $model.bpm, in: 40...220, step: 1).tint(Theme.amber)
                        Text("\(Int(model.bpm))").monospacedDigit().frame(width: 36)
                    }
                    Picker("Arpeggiator", selection: $model.arpRate) {
                        Text("Achtel").tag(0.5)
                        Text("Sechzehntel").tag(0.25)
                        Text("Triolen").tag(1.0 / 3)
                        Text("Zweiunddreißigstel").tag(0.125)
                    }
                    Toggle("Metronom", isOn: $model.metronome)
                }
                Section {
                    Toggle("MIDI senden", isOn: $model.midiEnabled)
                } header: {
                    Text("MIDI")
                } footer: {
                    Text("Chordling erscheint in anderen Apps als MIDI-Quelle \"Chordling\" und sendet außerdem an alle verbundenen Geräte, etwa einen Computer per USB.")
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
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .tint(Theme.amber)
    }
}

struct LibrarySheet: View {
    @EnvironmentObject var model: ChordlingModel
    @EnvironmentObject var library: LoopLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var exportURL: URL?
    @State private var exporting: UUID?
    @State private var renaming: SavedLoop?
    @State private var newName = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if library.loops.isEmpty {
                    ContentUnavailableView("Noch keine Loops",
                                           systemImage: "waveform",
                                           description: Text("Nimm eine Spur auf und tippe auf Speichern."))
                } else {
                    List {
                        ForEach(library.loops) { loop in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(loop.name).font(.headline)
                                    Text("\(loop.key.name) \(loop.mode.label), \(Int(loop.bpm)) BPM, \(loop.bars) Takte, \(loop.layers.count) Spuren")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if exporting == loop.id {
                                    ProgressView()
                                } else {
                                    Button { export(loop) } label: { Image(systemName: "square.and.arrow.up") }
                                        .buttonStyle(.borderless)
                                }
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                model.load(loop)
                                dismiss()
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
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .sheet(item: Binding(get: { exportURL.map(ShareItem.init) }, set: { exportURL = $0?.url })) { item in
                ShareSheet(items: [item.url])
            }
            .alert("Umbenennen", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $newName)
                Button("Sichern") { if let r = renaming { library.rename(r, to: newName) }; renaming = nil }
                Button("Abbrechen", role: .cancel) { renaming = nil }
            }
            .alert("Export fehlgeschlagen", isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button("OK") { errorText = nil }
            } message: { Text(errorText ?? "") }
        }
        .tint(Theme.amber)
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
