import SwiftUI

/// Kedy vyjdú ďalšie časti sledovaných seriálov.
struct SeriesCalendar: View {
    let onOpen: (CalendarEntry) -> Void
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var model: NewEpisodesModel

    var body: some View {
        let days = NewEpisodes.calendar(from: model.news)
        VStack(alignment: .leading, spacing: 14) {
            if !library.followedSeries.isEmpty {
                Text("Kalendár seriálov").font(.title3.bold())
                if days.isEmpty {
                    Text("Tvoje seriály zatiaľ nemajú ohlásený dátum ďalšej časti.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(days) { d in
                    Text(d.title)
                        .font(.callout.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.top, 6)
                    ForEach(d.entries) { e in
                        Button { onOpen(e) } label: { TitleRow(title: e.meta.name, caption: e.episodes, poster: e.meta.poster) }
                            .buttonStyle(FocusRingButtonStyle())
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.edge)
        .padding(.bottom, Metrics.edge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .refreshesEpisodes()
    }
}

/// Zistí nové a ohlásené časti, keď je obrazovka viditeľná, appka aktívna alebo sa zmení zoznam seriálov.
/// Na Domove patrí na celú obrazovku: riadok „Nové časti“ pri vybranej platforme zmizne.
private struct EpisodesRefresh: ViewModifier {
    @EnvironmentObject private var model: NewEpisodesModel
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var addons: AddonStore
    @Environment(\.scenePhase) private var phase

    private struct Key: Equatable {
        let series: [String], addons: [String], active: Bool
    }

    func body(content: Content) -> some View {
        let series = library.followedSeries
        content.task(id: Key(series: series.map(\.id).sorted(), addons: addons.addons.map(\.id), active: phase == .active)) {
            guard phase == .active else { return }
            await model.refresh(series: series, addons: addons)
        }
    }
}

extension View {
    func refreshesEpisodes() -> some View { modifier(EpisodesRefresh()) }
}
