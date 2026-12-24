import SwiftUI

/// Kedy vyjdú ďalšie časti sledovaných seriálov.
struct SeriesCalendar: View {
    let onOpen: (CalendarEntry) -> Void
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var model: NewEpisodesModel

    #if os(tvOS)
    private let thumb: CGFloat = 80
    #else
    private let thumb: CGFloat = 44
    #endif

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
                        Button { onOpen(e) } label: { row(e) }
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

    private func row(_ e: CalendarEntry) -> some View {
        HStack(spacing: 14) {
            AsyncImage(url: e.meta.poster.flatMap(URL.init(string:))) { phase in
                if case .success(let img) = phase {
                    img.resizable().aspectRatio(contentMode: .fill)
                } else {
                    Color.gray.opacity(0.25)
                }
            }
            .frame(width: thumb, height: thumb * 1.5)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 4) {
                Text(e.meta.name).font(.headline).lineLimit(1)
                Text(e.episodes).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Zistí nové a ohlásené časti, keď je obrazovka viditeľná, appka aktívna alebo sa zmení zoznam seriálov.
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
