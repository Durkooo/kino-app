import SwiftUI

extension Color {
    /// Text a ikony na bielom.
    static let ink = Color(red: 0.07, green: 0.05, blue: 0.045)
    static let star = Color(red: 1, green: 0.82, blue: 0.34)
    /// Riadok o dabingu a o tom, prečo je titul na Domove.
    static let gold = Color(red: 1, green: 0.88, blue: 0.64)
}

/// Čo je na Domove z histórie a zo zoznamu.
struct HomeContent {
    var resume: [ResumeItem] = []
    var episodes: [NewEpisodeItem] = []
    var dubbed: [DubbedFilm] = []
    var themes: [ThemeItem] = []
}

/// Čo sa dá s titulom na Domove urobiť.
struct HomeActions {
    let play: (StageItem) -> Void
    let open: (StageItem) -> Void
    /// Len pri tituloch, ktoré sa odstrániť dajú.
    let remove: (StageItem) -> Void
    let openCatalog: (CatalogRow) -> Void
    let openTopic: (FilmTopic) -> Void
}

/// Hodnotenie, rok, dĺžka, žánre a vek v jednom riadku. Keď sa nezmestia, hodnotenia a vek sú nad ostatným.
struct StageMeta: View {
    let info: StageInfo
    let isMovie: Bool
    var years: String? = nil
    /// Žáner, podľa ktorého sa práve vyberá.
    var chosen: Int? = nil
    var genres = 2
    let size: CGFloat
    var weight = Font.Weight.semibold

    var body: some View {
        let line = info.line(isMovie: isMovie, years: years, chosen: chosen, limit: genres)
        let extras = info.ratingText != nil || info.imdbText != nil || info.age != nil
        ViewThatFits(in: .horizontal) {
            HStack(spacing: size * 0.85) {
                ratings
                if !line.isEmpty { Text(line) }
                age
            }
            VStack(alignment: .leading, spacing: size * 0.4) {
                if extras {
                    HStack(spacing: size * 0.85) {
                        ratings
                        age
                    }
                }
                Text(line)
            }
        }
        .font(.system(size: size, weight: weight))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(.white)
    }

    @ViewBuilder private var ratings: some View {
        if let rating = info.ratingText {
            HStack(spacing: size * 0.4) {
                Image(systemName: "star.fill").font(.system(size: size * 0.86)).foregroundStyle(Color.star)
                Text(rating)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Hodnotenie \(rating)")
        }
        if let rating = info.imdbText {
            HStack(spacing: size * 0.35) {
                Text("IMDb").font(.system(size: size * 0.86, weight: .heavy)).foregroundStyle(Color.star)
                Text(rating)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Hodnotenie IMDb \(rating)")
        }
    }

    @ViewBuilder private var age: some View {
        if let years = info.age {
            Text(AgeLimit.label(years))
                .font(.system(size: size * 0.82, weight: .bold))
                .padding(.horizontal, size * 0.36)
                .padding(.vertical, size * 0.1)
                .overlay { RoundedRectangle(cornerRadius: size * 0.28).strokeBorder(Color.white.opacity(0.62), lineWidth: max(1, size / 18)) }
                .accessibilityLabel(AgeLimit.spoken(years))
        }
    }
}

/// „Skončí o 22:24“ pri výbere podľa času.
struct StageEnd: View {
    let info: StageInfo
    var size: CGFloat = 15
    @EnvironmentObject private var model: DiscoverModel

    var body: some View {
        if model.until != nil, let minutes = info.runtime {
            TimelineView(.everyMinute) { _ in
                if let text = EndTime.text(remaining: Double(minutes) * 60) {
                    Label(text, systemImage: "clock").font(.system(size: size, weight: .semibold)).foregroundStyle(Color.gold)
                }
            }
        }
    }
}

/// Veľký názov titulu; dlhší je menší, aby sa vošiel.
struct StageName: View {
    let name: String
    /// Veľkosť krátkeho názvu.
    let size: CGFloat
    var lines = 2

    var body: some View {
        let shown = Self.size(name, size)
        Text(name)
            .font(.system(size: shown, weight: .heavy))
            .tracking(-shown * 0.03)
            .lineLimit(lines)
            .minimumScaleFactor(0.6)
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white)
    }

    static func size(_ name: String, _ full: CGFloat) -> CGFloat {
        name.count <= 18 ? full : (name.count <= 30 ? full * 0.8 : full * 0.63)
    }
}

/// Značky na obrázku: pozreté a uložené.
struct MarkRow: View {
    let marks: PosterMarks
    var size = Metrics.mark

    var body: some View {
        HStack(spacing: 6) {
            if marks.isWatched { mark("checkmark", .green, "Pozreté") }
            if marks.isSaved { mark("bookmark.fill", .yellow, "V zozname") }
        }
    }

    private func mark(_ icon: String, _ color: Color, _ label: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(.black.opacity(0.7), in: Circle())
            .accessibilityLabel(label)
    }
}

/// Karta na šírku: obrázok, názov, priebeh pozerania a značky.
struct WideCard: View {
    let title: StageTitle
    let size: CGSize
    var progress: Double? = nil
    /// Podrobnosti sa zistia hneď, nielen keď je karta zvolená.
    var asks = false
    /// Názov zvolenej karty je už pri veľkom obrázku.
    var hidesName = false
    var showsMarks = true

    @Environment(WatchlistManager.self) private var watchlist
    @Environment(\.isFocused) private var focused

    var body: some View {
        let marks = watchlist.marks(for: title.title)
        CardPicture(title: title, size: size, asks: asks, name: hidesName && focused ? nil : title.title.name)
            .overlay(alignment: .bottom) {
                if let progress {
                    ProgressLine(value: progress, height: size.height * 0.036)
                        .padding(.horizontal, size.width * 0.065)
                        .padding(.bottom, size.height * 0.09)
                }
            }
            .overlay(alignment: .topLeading) {
                if showsMarks { MarkRow(marks: marks).padding(size.height * 0.07) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title.title.name)
    }
}

struct ProgressLine: View {
    let value: Double
    let height: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.34))
                Capsule().fill(Color.white).frame(width: geo.size.width * min(max(value, 0.02), 1))
            }
        }
        .frame(height: height)
        .accessibilityLabel("Pozreté \(Int(value * 100)) %")
    }
}

/// Plagát bez popisu; čo o ňom treba vedieť, sú značky na ňom.
struct PosterFace: View {
    let title: PosterTitle
    var marks = PosterMarks()
    var showsRating = false

    @Environment(\.displayScale) private var scale
    @State private var picture: Picture?

    /// V bodoch displeja; väčší obrázok by len zaberal pamäť.
    private var height: CGFloat {
        #if os(tvOS)
        360 * scale
        #else
        175 * scale
        #endif
    }
    private var url: URL? {
        title.poster.flatMap { URL(string: height > 560 ? $0.replacingOccurrences(of: "/t/p/w342/", with: "/t/p/w500/") : $0) }
    }

    var body: some View {
        Color(red: 0.13, green: 0.13, blue: 0.15)
            .overlay {
                if let shown = picture ?? url.flatMap({ PictureStore.shared.ready([$0], height: height) }) {
                    Image(uiImage: shown.image).resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                } else {
                    Text(title.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(10)
                }
            }
            .overlay(alignment: .topLeading) { MarkRow(marks: marks).padding(8) }
            .overlay(alignment: .bottomTrailing) {
                if showsRating, let rating = title.ratingText {
                    Text("★ \(rating)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.black.opacity(0.62), in: Capsule())
                        .padding(7)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .task(id: url) {
                guard let url, let p = await PictureStore.shared.first(of: [url], height: height), !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { picture = p }
            }
            // V dlhom zozname by si plagáty mimo obrazovky držali pamäť.
            .onDisappear { picture = nil }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title.name)
    }
}

/// Tlačidlo pri veľkom obrázku. Na telke je biele to, na ktorom je výber, na iPhone to hlavné.
struct StageButtonStyle: ButtonStyle {
    var isMain = false
    /// Cez celú šírku a s vlastnou výškou, oboje len na iPhone.
    var isWide = false
    var height: CGFloat? = nil
    var onFocus: () -> Void = {}
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        #if os(tvOS)
        configuration.label
            .font(.system(size: isMain ? 34 : 30, weight: isMain ? .bold : .semibold))
            .lineLimit(1)
            .foregroundStyle(focused ? Color.ink : Color.white)
            .padding(.leading, isMain ? 39 : 30)
            .padding(.trailing, isMain ? 48 : 36)
            .frame(height: isMain ? 99 : 90)
            .background(focused ? Color.white : Color.white.opacity(0.17), in: Capsule())
            .scaleEffect(focused ? 1.05 : 1)
            .shadow(color: .black.opacity(focused ? 0.45 : 0), radius: 24, y: 16)
            .animation(.easeOut(duration: 0.15), value: focused)
            .onChange(of: focused, initial: true) { _, now in if now { onFocus() } }
        #else
        configuration.label
            .font(.system(size: isMain ? 18 : 15, weight: isMain ? .bold : .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(isMain ? Color.ink : Color.white)
            .padding(.horizontal, 18)
            .frame(maxWidth: isWide ? .infinity : nil)
            .frame(height: height ?? (isMain ? 54 : 46))
            .background(isMain ? Color.white : Color.white.opacity(0.16), in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
        #endif
    }
}

/// Okrúhle tlačidlo s ikonou (iPhone).
struct RoundButtonStyle: ButtonStyle {
    let size: CGFloat
    var background = Color.white.opacity(0.2)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(background, in: Circle())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Circle())
    }
}
