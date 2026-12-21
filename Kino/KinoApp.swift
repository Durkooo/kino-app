import SwiftUI
import AVFoundation

@main
struct KinoApp: App {
    @StateObject private var addons = AddonStore()
    @StateObject private var library = LibraryStore()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(addons)
                .environmentObject(library)
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Domov", systemImage: "house") }
            SearchView()
                .tabItem { Label("Hľadať", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("Knižnica", systemImage: "books.vertical") }
            AddonsView()
                .tabItem { Label("Addony", systemImage: "puzzlepiece.extension") }
        }
    }
}
