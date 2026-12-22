import SwiftUI
import AVFoundation

@main
struct KinoApp: App {
    @StateObject private var addons = AddonStore()
    @StateObject private var library = LibraryStore()
    @StateObject private var tmdb = TMDBStore()
    @State private var watchlist = WatchlistManager()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(addons)
                .environmentObject(library)
                .environmentObject(tmdb)
                .environment(watchlist)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(WatchlistManager.self) private var watchlist

    var body: some View {
        TabView {
            DiscoverView()
                .tabItem { Label("Objavovať", systemImage: "square.grid.2x2") }
            HomeView()
                .tabItem { Label("Domov", systemImage: "house") }
            SearchView()
                .tabItem { Label("Hľadať", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("Knižnica", systemImage: "books.vertical") }
            AddonsView()
                .tabItem { Label("Addony", systemImage: "puzzlepiece.extension") }
        }
        .task { watchlist.attach(library: library) }
    }
}
