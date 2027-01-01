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
        ConnectionSpeed.Link.watch()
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
    /// Tu, a nie na Domove, aby po prepnutí obrazovky ostalo načítané.
    @StateObject private var discover = DiscoverModel()
    @StateObject private var catalogs = CatalogRowsModel()
    @State private var query = ""

    private struct IdentifyKey: Equatable {
        let credential: String, active: Bool
    }

    var body: some View {
        tabs
        .environmentObject(discover)
        .environmentObject(catalogs)
        .task { watchlist.attach(library: library) }
        .task(id: IdentifyKey(credential: tmdb.credential, active: phase == .active)) {
            // Najprv nech sa načíta, čo je na obrazovke.
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled && phase == .active { await addons.refreshPlans() }
            if !Task.isCancelled && phase == .active { await watchlist.identify(credential: tmdb.credential, addons: addons) }
        }
        .alert("Titul „\(watchlist.failed ?? "")“ sa nepodarilo uložiť. TMDB k nemu nemá IMDb ID alebo práve neodpovedá.",
               isPresented: Binding(get: { watchlist.failed != nil }, set: { if !$0 { watchlist.failed = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    @ViewBuilder private var tabs: some View {
        #if os(tvOS)
        TVTabs(query: $query)
        #else
        TabView {
            HomeView().tabItem { AppTab.home.label }
            SuggestionsView().tabItem { AppTab.suggestions.label }
            SearchView(query: $query).tabItem { AppTab.search.label }
            LibraryView().tabItem { AppTab.library.label }
            SettingsView().tabItem { AppTab.settings.label }
        }
        .tint(.white)
        #endif
    }
}
