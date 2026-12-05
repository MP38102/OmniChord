import Foundation

/// Eine gespeicherte Schleife mit allen Spuren.
struct SavedLoop: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var date = Date()
    var bpm: Double
    var bars: Int
    var key: MusicalKey
    var mode: ScaleMode
    var layers: [LoopLayer]
}

/// Speichert Schleifen als JSON im Dokumente-Ordner der App.
@MainActor
final class LoopLibrary: ObservableObject {
    @Published private(set) var loops: [SavedLoop] = []

    private let fileURL: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("loops.json")
    }()

    init() { load() }

    func add(_ loop: SavedLoop) {
        loops.insert(loop, at: 0)
        persist()
    }

    func delete(at offsets: IndexSet) {
        loops.remove(atOffsets: offsets)
        persist()
    }

    func rename(_ loop: SavedLoop, to name: String) {
        guard let i = loops.firstIndex(where: { $0.id == loop.id }) else { return }
        loops[i].name = name
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([SavedLoop].self, from: data) else { return }
        loops = decoded
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(loops) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
