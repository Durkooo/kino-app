import SwiftUI

/// Riadok jedného katalógu. Názov aj posledná karta otvoria celý zoznam.
struct CatalogRowView: View {
    let row: CatalogRow
    let onOpen: (MetaItem) -> Void
    let onAll: () -> Void

    var body: some View {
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
                    ForEach(Array(row.items.prefix(30))) { item in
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
    @StateObject private var model: CatalogListModel
    @State private var opened: MetaItem?

    init(row: CatalogRow) {
        title = row.title
        _model = StateObject(wrappedValue: CatalogListModel(row))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                #if os(tvOS)
                Text(title).font(.title2.bold()).padding(.horizontal, Metrics.edge)
                #endif
                PosterGrid {
                    ForEach(model.items) { item in
                        let shown = PosterTitle(item)
                        TitleCard(title: shown, caption: shown.year.map(String.init)) { opened = item }
                            .onAppear { model.loadMoreIfNeeded(current: item) }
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
        .navigationDestination(item: $opened) { DetailView(item: $0) }
    }
}
