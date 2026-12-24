import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @State private var resume: PlaybackTarget?
    @State private var opened: MetaItem?
    @State private var openedEntry: CalendarEntry?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ResumeRow(onPlay: { resume = $0.target }, onDetail: { opened = $0.meta })
                    if library.watchlist.isEmpty {
                        Text("Zoznam je prázdny. Pridaj filmy a seriály z detailu.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 100)
                    } else {
                        PosterRow(title: "Môj zoznam", items: library.watchlist)
                    }
                    SeriesCalendar { openedEntry = $0 }
                }
            }
            .navigationDestination(for: MetaItem.self) { DetailView(item: $0) }
            .navigationDestination(item: $resume) { StreamsView(target: $0, autoplay: true) }
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .navigationDestination(item: $openedEntry) { DetailView(item: $0.meta, initialSeason: $0.season) }
        }
    }
}
