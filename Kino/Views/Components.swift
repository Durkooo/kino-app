import SwiftUI

enum Metrics {
    #if os(tvOS)
    static let posterW: CGFloat = 240
    static let posterH: CGFloat = 360
    static let edge: CGFloat = 80
    static let spacing: CGFloat = 40
    static let thumbW: CGFloat = 256
    static let thumbH: CGFloat = 144
    static let photo: CGFloat = 170
    #else
    static let posterW: CGFloat = 120
    static let posterH: CGFloat = 180
    static let edge: CGFloat = 16
    static let spacing: CGFloat = 12
    static let thumbW: CGFloat = 120
    static let thumbH: CGFloat = 68
    static let photo: CGFloat = 84
    #endif
}

extension View {
    @ViewBuilder func posterButtonStyle() -> some View {
        #if os(tvOS)
        self.buttonStyle(.borderless)
        #else
        self.buttonStyle(.plain)
        #endif
    }
}

/// Výrazný fokus na Apple TV: biely obrys, zväčšenie a tieň. Na iOS sa správa ako obyčajné tlačidlo.
struct FocusRingButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 14
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(Color.white, lineWidth: focused ? 6 : 0))
            .scaleEffect(focused ? 1.08 : (configuration.isPressed ? 0.97 : 1))
            .shadow(color: .black.opacity(focused ? 0.6 : 0), radius: 18, y: 10)
            .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// Riadok v bočnom paneli prehrávača: pri fokuse biely podklad s tmavým textom.
struct PanelRowStyle: ButtonStyle {
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 18).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(focused ? Color.black : Color.white)
            .background(focused ? Color.white : Color.white.opacity(0.0), in: RoundedRectangle(cornerRadius: 14))
            .scaleEffect(focused ? 1.03 : 1)
            .animation(.easeOut(duration: 0.12), value: focused)
    }
}

struct PosterView: View {
    let title: String
    let url: String?
    var progress: Double? = nil
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottom) {
                AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    default:
                        ZStack {
                            Color.gray.opacity(0.25)
                            Image(systemName: "film").font(.largeTitle).foregroundStyle(.secondary)
                        }
                    }
                }
                if let progress {
                    ProgressView(value: progress)
                        .tint(.white)
                        .padding(12)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                }
            }
            .frame(width: Metrics.posterW, height: Metrics.posterH)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption)
                if let caption { Text(caption).font(.caption2).foregroundStyle(.secondary) }
            }
            .lineLimit(1)
            .frame(width: Metrics.posterW, alignment: .leading)
        }
    }
}

struct PosterRow: View {
    let title: String
    let items: [MetaItem]
    var caption: (MetaItem) -> String? = { _ in nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.title3.bold())
                .padding(.leading, Metrics.edge)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(items) { item in
                        NavigationLink(value: item) {
                            PosterView(title: item.name, url: item.poster, caption: caption(item))
                        }
                        .posterButtonStyle()
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)
            }
        }
    }
}

/// „Pokračovať v pozeraní“: klik hneď pustí film/epizódu, podržanie ponúkne detail a odstránenie.
struct ResumeRow: View {
    let onPlay: (ResumeItem) -> Void
    let onDetail: (ResumeItem) -> Void
    @EnvironmentObject private var library: LibraryStore

    var body: some View {
        let items = library.continueWatching
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Pokračovať v pozeraní")
                    .font(.title3.bold())
                    .padding(.leading, Metrics.edge)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(items) { item in
                            Button { onPlay(item) } label: {
                                PosterView(title: item.target.title, url: item.target.poster,
                                           progress: item.fraction, caption: item.caption)
                            }
                            .posterButtonStyle()
                            .contextMenu {
                                Button { onPlay(item) } label: { Label("Prehrať", systemImage: "play.fill") }
                                Button { onDetail(item) } label: { Label("Detail", systemImage: "info.circle") }
                                Button(role: .destructive) {
                                    library.dismissFromContinue(metaId: item.target.metaId)
                                } label: { Label("Odstrániť z pokračovania", systemImage: "xmark.circle") }
                            }
                        }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
    }
}

/// „Nové časti“ seriálov zo zoznamu a tých, ktoré pozeráš.
struct NewEpisodesRow: View {
    let onOpen: (NewEpisodeItem) -> Void
    @EnvironmentObject private var model: NewEpisodesModel
    @EnvironmentObject private var library: LibraryStore

    private var items: [NewEpisodeItem] {
        NewEpisodes.items(from: model.news, watched: library.watchedIDs.union(model.hidden),
                          offered: Set(library.continueWatching.map(\.target.videoId)))
    }

    var body: some View {
        let items = items
        // VStack ostáva aj prázdny, aby hľadanie nových častí bežalo vždy.
        VStack(alignment: .leading, spacing: 0) {
            if !items.isEmpty {
                Text("Nové časti")
                    .font(.title3.bold())
                    .padding(.leading, Metrics.edge)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(items) { item in
                            Button { onOpen(item) } label: {
                                PosterView(title: item.meta.name, url: item.meta.poster, caption: item.caption)
                            }
                            .posterButtonStyle()
                            .contextMenu {
                                Button { onOpen(item) } label: { Label("Detail", systemImage: "info.circle") }
                                Button(role: .destructive) { model.hide(item) } label: {
                                    Label("Skryť tieto časti", systemImage: "eye.slash")
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
        .refreshesEpisodes()
    }
}

/// „Pribudol dabing“: filmy z Môjho zoznamu, ktoré sa medzičasom objavili po slovensky alebo česky.
struct DubbedRow: View {
    let onOpen: (MetaItem) -> Void
    @EnvironmentObject private var watch: DubbingWatch
    @EnvironmentObject private var library: LibraryStore

    var body: some View {
        let films = Dubbing.news(library.watchlist, records: watch.records, watched: library.watchedIDs)
        if !films.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Pribudol dabing")
                    .font(.title3.bold())
                    .padding(.leading, Metrics.edge)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(films) { f in
                            Button { onOpen(f.meta) } label: {
                                PosterView(title: f.meta.name, url: f.meta.poster, caption: f.caption)
                            }
                            .posterButtonStyle()
                            .contextMenu {
                                Button { onOpen(f.meta) } label: { Label("Detail", systemImage: "info.circle") }
                                Button(role: .destructive) { watch.hide(f.id) } label: { Label("Skryť", systemImage: "eye.slash") }
                            }
                        }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
    }
}

/// Kým je otvorený Domov, zisťuje dabing nepozretých filmov z Môjho zoznamu. Patrí na celú obrazovku:
/// samotný riadok systém pri rolovaní nadol uvoľní a hľadanie by sa prerušilo.
private struct DubbingRefresh: ViewModifier {
    @EnvironmentObject private var watch: DubbingWatch
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var addons: AddonStore
    @Environment(\.scenePhase) private var phase

    private struct Key: Equatable {
        let films: [String], addons: [String], active: Bool
    }

    func body(content: Content) -> some View {
        let watched = library.watchedIDs
        let films = library.watchlist.filter { $0.type == "movie" && !watched.contains($0.id) }
        content.task(id: Key(films: films.map(\.id).sorted(), addons: addons.addons.map(\.id), active: phase == .active)) {
            guard phase == .active else { return }
            await watch.refresh(films: films, addons: addons.addons)
        }
    }
}

extension View {
    func refreshesDubbing() -> some View { modifier(DubbingRefresh()) }
}
