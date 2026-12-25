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
    @EnvironmentObject private var addons: AddonStore
    @EnvironmentObject private var tmdb: TMDBStore
    @Environment(WatchlistManager.self) private var watchlist
    @Environment(\.scenePhase) private var phase

    private struct IdentifyKey: Equatable {
        let credential: String, hasAddons: Bool, active: Bool
    }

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
        .task(id: IdentifyKey(credential: tmdb.credential, hasAddons: !addons.addons.isEmpty, active: phase == .active)) {
            // Najprv nech sa načíta, čo je na obrazovke.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled && phase == .active { await watchlist.identify(credential: tmdb.credential, addons: addons) }
        }
        .alert("Titul „\(watchlist.failed ?? "")“ sa nepodarilo uložiť. TMDB k nemu nemá IMDb ID alebo práve neodpovedá.",
               isPresented: Binding(get: { watchlist.failed != nil }, set: { if !$0 { watchlist.failed = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }
}
