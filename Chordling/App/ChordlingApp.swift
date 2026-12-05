import SwiftUI

@main
struct ChordlingApp: App {
    @StateObject private var model = ChordlingModel()
    @StateObject private var library = LoopLibrary()

    var body: some Scene {
        WindowGroup {
            InstrumentView()
                .environmentObject(model)
                .environmentObject(library)
                .preferredColorScheme(.dark)
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
        }
    }
}
