import SwiftUI

/// Riadok jedného katalógu. Názov aj posledná karta otvoria celý zoznam.
struct CatalogRowView: View {
    let row: CatalogRow
    let onOpen: (MetaItem) -> Void
    let onAll: () -> Void

    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist

    var body: some View {
        let items = watchlist.unwatched(row.items, if: !addons.layout.showsWatched)
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onAll) {
                HStack(spacing: 8) {
                    Text(row.title).font(.title3.bold()).lineLimit(1)
                    Image(systemName: "chevron.right").font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .padding(.horizontal, inset)
                .contentShape(Rectangle())
            }
            .buttonStyle(FocusRingButtonStyle(cornerRadius: 10))
            .padding(.horizontal, Metrics.edge - inset)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                    ForEach(Array(items.prefix(30))) { item in
                        let title = PosterTitle(item)
                        TitleCard(title: title, caption: title.year.map(String.init)) { onOpen(item) }
                    }
                    Button(action: onAll) {
                        VStack(spacing: 12) {
                            Image(systemName: "square.grid.2x2").font(.largeTitle)
                            Text("Celý zoznam").font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                        .frame(width: Metrics.posterW, height: Metrics.posterH)
                        .background(Color.gray.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .posterButtonStyle()
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.vertical, Metrics.spacing)
            }
        }
    }

    /// Okraj okolo názvu, aby biely obrys na Apple TV neprekrýval text.
    private var inset: CGFloat {
        #if os(tvOS)
        16
        #else
        0
        #endif
    }
}

/// Celý katalóg ako mriežka, ďalšie tituly pribúdajú pri rolovaní.
struct CatalogListView: View {
    let title: String
    private let isOrdered: Bool
    /// Zoznam z Domova; v tematických výberoch ostávajú aj pozreté filmy.
    private let canHide: Bool
    @StateObject private var model: CatalogListModel
    @State private var opened: MetaItem?
    @EnvironmentObject private var addons: AddonStore
    @Environment(WatchlistManager.self) private var watchlist

    init(row: CatalogRow) {
        title = row.title
        isOrdered = row.isOrdered
        canHide = row.source != nil
        _model = StateObject(wrappedValue: CatalogListModel(row))
    }

    var body: some View {
        let items = watchlist.unwatched(model.items, if: canHide && !addons.layout.showsWatched)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(tvOS)
                Text(title).font(.title2.bold()).padding(.horizontal, Metrics.edge)
                #endif
                PosterGrid {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        let shown = PosterTitle(item)
                        TitleCard(title: shown, caption: [isOrdered ? "\(i + 1). film" : nil, shown.year.map(String.init)].compactMap { $0 }.joined(separator: " · ")) { opened = item }
                            .onAppear { if i >= items.count - 12 { Task { await model.loadMore() } } }
                    }
                }
                if model.loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.bottom, Metrics.edge)
                } else if model.failed {
                    Button("Ďalšie tituly sa nepodarilo načítať. Skúsiť znova") { Task { await model.loadMore() } }
                        .padding(Metrics.edge)
                }
            }
        }
        #if !os(tvOS)
        .navigationTitle(title)
        #endif
        // Keby boli z načítaných skoro všetky skryté, nebolo by čím posúvať.
        .task(id: model.items.count) { if items.count < 12 { await model.loadMore() } }
        .navigationDestination(item: $opened) { DetailView(item: $0) }
    }
}
