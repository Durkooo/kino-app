import SwiftUI

struct StreamsView: View {
    let target: PlaybackTarget
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @State private var ranked = RankedStreams()
    @State private var notes: [String] = []
    @State private var loading = true
    @State private var session: PlayerSession?
    @State private var nextDetail: MetaItem?
    @EnvironmentObject var tmdb: TMDBStore
    @Environment(WatchlistManager.self) private var watchlist

    var body: some View {
        List {
            if loading {
                ProgressView("Hľadám zdroje…")
            } else if ranked.items.isEmpty {
                Text("Žiadne zdroje v slovenčine, češtine ani angličtine. Nainštaluj addon so streammi v záložke Addony.")
                    .foregroundStyle(.secondary)
            }

            ForEach(ranked.items) { item in
                Button {
                    session = PlayerSession(stream: item.stream, target: target, lang: item.lang)
                } label: {
                    HStack(alignment: .top, spacing: 14) {
                        badge(item.lang)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.stream.name ?? "Stream").font(.headline)
                            if let t = item.stream.title ?? item.stream.description {
                                Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                            }
                            Text(item.addonName).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            if !loading {
                ForEach(notes, id: \.self) { n in
                    Text(n).font(.caption2).foregroundStyle(.secondary)
                }
            }
            if ranked.hiddenOtherLanguage > 0 || ranked.hiddenUnsupported > 0 {
                Text(hiddenNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle([target.name, target.subtitle].compactMap { $0 }.joined(separator: " "))
        .task {
            loading = true
            let r = await addons.streams(for: target)
            ranked = RankedStreams.build(from: r.groups)
            notes = r.notes
            loading = false
        }
        .fullScreenCover(item: $session) { s in
            PlayerRouter(stream: s.stream, target: s.target, lang: s.lang,
                         subtitleAddons: addons.addons,
                         startAt: library.resumePosition(for: s.target.videoId), library: library,
                         onOpenNext: { meta in
                             // Zavri prehrávač a otvor detail vybraného filmu.
                             session = nil
                             DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { nextDetail = meta }
                         })
                .environmentObject(tmdb)
                .environmentObject(library)
                .environment(watchlist)
                .ignoresSafeArea()
        }
        .navigationDestination(item: $nextDetail) { DetailView(item: $0) }
    }

    private func badge(_ lang: StreamLang) -> some View {
        Text(lang.badge)
            .font(.caption.weight(.bold))
            .frame(minWidth: 34)
            .padding(.vertical, 4)
            .background(lang == .unknown ? Color.gray.opacity(0.35) : Color.blue.opacity(0.35),
                        in: RoundedRectangle(cornerRadius: 6))
    }

    private var hiddenNote: String {
        var parts: [String] = []
        if ranked.hiddenOtherLanguage > 0 { parts.append("\(ranked.hiddenOtherLanguage) v iných jazykoch") }
        if ranked.hiddenUnsupported > 0 { parts.append("\(ranked.hiddenUnsupported) bez priameho odkazu (torrenty)") }
        return "Skryté: " + parts.joined(separator: ", ") + "."
    }
}
