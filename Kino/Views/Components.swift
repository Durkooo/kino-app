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
    static let mark: CGFloat = 44
    #else
    static let posterW: CGFloat = 120
    static let posterH: CGFloat = 180
    static let edge: CGFloat = 16
    static let spacing: CGFloat = 12
    static let thumbW: CGFloat = 120
    static let thumbH: CGFloat = 68
    static let photo: CGFloat = 84
    static let mark: CGFloat = 26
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
    var marks = PosterMarks()
    var rating: String? = nil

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
            .overlay(alignment: .topLeading) {
                HStack(spacing: 6) {
                    if marks.isWatched { mark("checkmark", .green, "Pozreté") }
                    if marks.isSaved { mark("bookmark.fill", .yellow, "V zozname") }
                }
                .padding(8)
            }
            .overlay(alignment: .bottomTrailing) {
                if let rating {
                    Text("★ \(rating)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(.black.opacity(0.65), in: Capsule())
                        .padding(8)
                        .accessibilityLabel("Hodnotenie \(rating)")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption)
                // Dlhší popis sa radšej trochu zmenší, než oreže.
                if let caption { Text(caption).font(.caption2).foregroundStyle(.secondary).minimumScaleFactor(0.75) }
            }
            .lineLimit(1)
            .frame(width: Metrics.posterW, alignment: .leading)
        }
    }

    private func mark(_ icon: String, _ color: Color, _ label: String) -> some View {
        Image(systemName: icon)
            .font(.caption.weight(.bold))
            .foregroundStyle(color)
            .frame(width: Metrics.mark, height: Metrics.mark)
            .background(.black.opacity(0.7), in: Circle())
            .accessibilityLabel(label)
    }
}

/// Plagát titulu so značkami: ťuknutie otvorí detail, podržanie ponúkne uloženie do zoznamu.
struct TitleCard: View {
    let title: PosterTitle
    var caption: String? = nil
    /// Pri podobných filmoch je na plagáte tlačidlo záložky, druhá značka by bola navyše.
    var showsSaved = true
    var onSave: () -> Void = {}
    let onOpen: () -> Void

    @Environment(WatchlistManager.self) private var watchlist
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore

    var body: some View {
        let marks = watchlist.marks(for: title)
        Button(action: onOpen) {
            PosterView(title: title.name, url: title.poster, caption: caption,
                       marks: PosterMarks(isWatched: marks.isWatched, isSaved: marks.isSaved && showsSaved), rating: title.ratingText)
        }
        .posterButtonStyle()
        .contextMenu {
            Button {
                if !marks.isSaved { onSave() }
                Task { await watchlist.set(title, saved: !marks.isSaved, credential: tmdb.credential, addons: addons) }
            } label: {
                if marks.isSaved {
                    Label("Odstrániť zo zoznamu", systemImage: "bookmark.slash")
                } else {
                    Label("Uložiť do zoznamu", systemImage: "bookmark")
                }
            }
        }
    }
}

/// Mriežka plagátov cez celú šírku.
struct PosterGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.posterW), spacing: Metrics.spacing)],
                  alignment: .leading, spacing: Metrics.spacing) { content }
            .padding(.horizontal, Metrics.edge)
            .padding(.vertical, Metrics.spacing)
    }
}

/// Titul v jednom riadku: malý plagát, názov a podnadpis.
struct TitleRow: View {
    let title: String
    let caption: String
    let poster: String?

    #if os(tvOS)
    private let thumb: CGFloat = 80
    #else
    private let thumb: CGFloat = 44
    #endif

    var body: some View {
        HStack(spacing: 14) {
            AsyncImage(url: poster.flatMap(URL.init(string:))) { phase in
                if case .success(let img) = phase {
                    img.resizable().aspectRatio(contentMode: .fill)
                } else {
                    Color.gray.opacity(0.25)
                }
            }
            .frame(width: thumb, height: thumb * 1.5)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(2)
                Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
    }
}

#if !os(tvOS)
/// Krížik na odstránenie, len na dotyk. Na Apple TV by na plagáte prekážal pri prechádzaní ovládačom.
struct RemoveButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(.black.opacity(0.65), in: Circle())
                .padding(8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
#endif

/// Prepínač v tvare pilulky.
struct Chip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    init(_ title: String, selected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.selected = selected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(selected ? "✓ \(title)" : title)
                .lineLimit(1)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(selected ? Color.blue : Color.gray.opacity(0.35), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
    }
}

struct ChipRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) { content }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, 6)
        }
    }
}

/// Riadok zo zoznamu na neskôr; značka uloženia by v ňom bola na každom plagáte.
struct PosterRow: View {
    let title: String
    let items: [MetaItem]
    var caption: (MetaItem) -> String? = { _ in nil }
    let onOpen: (MetaItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.title3.bold())
                .padding(.leading, Metrics.edge)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(items) { item in
                        TitleCard(title: PosterTitle(item), caption: caption(item), showsSaved: false) { onOpen(item) }
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)
            }
        }
    }
}

/// „Pokračovať v pozeraní“: klik hneď pustí film/epizódu, podržanie ponúkne detail a odstránenie.
/// Na iPhone sa odstraňuje aj krížikom na plagáte.
struct ResumeRow: View {
    let onPlay: (ResumeItem) -> Void
    let onDetail: (ResumeItem) -> Void
    @EnvironmentObject private var library: LibraryStore
    @State private var asked: ResumeItem?

    var body: some View {
        let items = library.continueWatching
        // VStack ostáva aj prázdny, aby otázka nezmizla spolu s posledným titulom.
        VStack(alignment: .leading, spacing: 0) {
            if !items.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 30) {
                    Text("Pokračovať v pozeraní").font(.title3.bold())
                    #if os(tvOS)
                    Text("Film odstrániš podržaním tlačidla").font(.caption).foregroundStyle(.secondary)
                    #endif
                }
                .padding(.leading, Metrics.edge)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(items) { card($0) }
                    }
                    .padding(.horizontal, Metrics.edge)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
        .alert(asked?.target.title ?? "",
               isPresented: Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }),
               presenting: asked) { item in
            Button("Odstrániť", role: .destructive) { remove(item) }
            Button("Zrušiť", role: .cancel) {}
        } message: { _ in
            Text("Zmizne z „Pokračovať v pozeraní“. Miesto, kde sa pozeranie skončilo, si appka pamätá.")
        }
    }

    private func card(_ item: ResumeItem) -> some View {
        ZStack(alignment: .topTrailing) {
            Button { onPlay(item) } label: {
                PosterView(title: item.target.title, url: item.target.poster,
                           progress: item.fraction, caption: item.caption)
            }
            .posterButtonStyle()
            .contextMenu {
                Button { onPlay(item) } label: { Label("Prehrať", systemImage: "play.fill") }
                Button { onDetail(item) } label: { Label("Detail", systemImage: "info.circle") }
                Button(role: .destructive) { remove(item) } label: {
                    Label("Odstrániť z pokračovania", systemImage: "xmark.circle")
                }
            }
            #if !os(tvOS)
            RemoveButton(label: "Odstrániť \(item.target.title) z pokračovania") { asked = item }
            #endif
        }
    }

    private func remove(_ item: ResumeItem) {
        withAnimation { library.dismissFromContinue(metaId: item.target.metaId) }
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
