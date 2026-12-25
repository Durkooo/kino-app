import SwiftUI
import AVFoundation

@main
struct KinoApp: App {
    #if os(iOS)
    @UIApplicationDelegateAdaptor(OrientationDelegate.self) private var orientationDelegate
    #endif
    @StateObject private var addons = AddonStore()
    @StateObject private var library = LibraryStore()
    @StateObject private var tmdb = TMDBStore()
    @StateObject private var episodes = NewEpisodesModel()
    @StateObject private var dubbing = DubbingWatch()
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
                .environmentObject(episodes)
                .environmentObject(dubbing)
                .environment(watchlist)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(WatchlistManager.self) private var watchlist

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Domov", systemImage: "house") }
            SuggestionsView()
                .tabItem { Label("Návrhy", systemImage: "sparkles") }
            SearchView()
                .tabItem { Label("Hľadať", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("Knižnica", systemImage: "books.vertical") }
            SettingsView()
                .tabItem { Label("Nastavenia", systemImage: "gearshape") }
        }
        .task { watchlist.attach(library: library) }
    }
}
