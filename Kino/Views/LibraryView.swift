import SwiftUI

struct LibraryView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var dubbing: DubbingWatch
    @State private var resume: PlaybackTarget?
    @State private var opened: MetaItem?
    @State private var openedEntry: CalendarEntry?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ResumeRow(onPlay: { resume = $0.target }, onDetail: { opened = $0.meta })
                    if library.watchlist.isEmpty {
                        Text("Zoznam je prázdny. Film alebo seriál doň pridáš podržaním plagátu alebo v detaile.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, Metrics.edge).padding(.top, 100)
                    } else {
                        PosterRow(title: "Môj zoznam", items: library.watchlist,
                                  caption: { Dubbing.caption(dubbing.records[$0.id]) }) { opened = $0 }
                    }
                    SeriesCalendar { openedEntry = $0 }
                }
            }
            .tvPage("Knižnica", isCovered: resume != nil || opened != nil || openedEntry != nil)
            .navigationDestination(item: $resume) { StreamsView(target: $0, autoplay: true) }
            .navigationDestination(item: $opened) { DetailView(item: $0) }
            .navigationDestination(item: $openedEntry) { DetailView(item: $0.meta, part: ($0.season, $0.episode)) }
        }
    }
}
