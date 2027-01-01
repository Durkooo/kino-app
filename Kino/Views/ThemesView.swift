import SwiftUI

/// „Stihnem do…“: výber času, dokedy má film skončiť. Na Domove aj nad zoznamom filmov, na telke aj na telefóne.
struct UntilDialog: ViewModifier {
    @Binding var isPresented: Bool
    /// Na iPhone po zrušení času ostanú všetky filmy, na telke sa vráti Domov.
    let keepsList: Bool
    @EnvironmentObject private var model: DiscoverModel

    func body(content: Content) -> some View {
        content.confirmationDialog("Dokedy má film skončiť?", isPresented: $isPresented, titleVisibility: .visible) {
            ForEach(TimeLimit.choices(), id: \.self) { d in
                Button("Do " + TimeLimit.text(d)) { Task { await model.setUntil(d, keepsList: keepsList) } }
            }
            if model.until != nil {
                Button("Bez obmedzenia", role: .destructive) { Task { await model.setUntil(nil, keepsList: keepsList) } }
            }
            Button("Zrušiť", role: .cancel) {}
        }
    }

    /// Nápis na tlačidle.
    static func label(_ until: Date?) -> String { until.map { "Do " + TimeLimit.text($0) } ?? "Stihnem do…" }
}

extension View {
    func untilDialog(isPresented: Binding<Bool>, keepsList: Bool) -> some View { modifier(UntilDialog(isPresented: isPresented, keepsList: keepsList)) }
}

#if os(iOS)
/// Všetky tematické výbery: Vianoce, Oscary a filmové série.
struct ThemesView: View {
    let themes: [ThemeItem]
    @State private var opened: CatalogRow?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(FilmTheme.groups()) { g in
                    Text(g.rawValue)
                        .font(.title3.bold())
                        .padding(.top, 10)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 10)], spacing: 10) {
                        ForEach(themes.filter { $0.theme.group == g }) { t in
                            Button { opened = t.theme.row } label: { ThemeTile(cover: t.cover, title: t.theme.title, caption: [t.theme.note, t.caption].compactMap { $0 }.joined(separator: " · ")) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.edge)
            .padding(.bottom, 20)
        }
        .navigationTitle("Výbery")
        .navigationDestination(item: $opened) { CatalogListView(row: $0) }
    }
}

/// Dlaždica výberu alebo témy.
struct ThemeTile: View {
    /// Film, ktorého obrázok na nej je.
    let cover: MetaItem
    let title: String
    let caption: String?

    private static let height: CGFloat = 112

    var body: some View {
        GeometryReader { geo in
            CardPicture(title: StageTitle(cover), size: CGSize(width: geo.size.width, height: Self.height), name: nil)
        }
        .frame(height: Self.height)
        .overlay {
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8)
                if let caption { Text(caption).font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, caption].compactMap { $0 }.joined(separator: ", "))
    }
}
#endif
