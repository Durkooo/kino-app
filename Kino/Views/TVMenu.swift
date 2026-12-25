#if os(tvOS)
import SwiftUI
import Observation

/// Hlavná ponuka na telke a to, čo jej obrazovky hlásia.
@MainActor @Observable
final class TVMenu {
    var tab = AppTab.home
    /// Je otvorený detail alebo iná obrazovka nad hlavnou, takže ponuku nevidno.
    var isCovered = false
    /// Zmení sa, keď má výber skočiť do ponuky.
    private(set) var requests = 0

    func takeFocus() { requests += 1 }
}

/// Obrazovky appky na telke. Ponuka je vpravo hore nad nimi, aby celý obraz patril filmu.
struct TVTabs: View {
    @Binding var query: String
    @State private var menu = TVMenu()
    @State private var stage = TVStage()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            TVMenuBar(menu: menu)
                .opacity(menu.isCovered ? 0 : 1)
                .disabled(menu.isCovered)
                .animation(.easeOut(duration: 0.2), value: menu.isCovered)
        }
        .environment(menu)
        .environment(stage)
    }

    @ViewBuilder private var page: some View {
        switch menu.tab {
        case .home: HomeView()
        case .suggestions: SuggestionsView()
        case .search: SearchView(query: $query)
        case .library: LibraryView()
        case .settings: SettingsView()
        }
    }
}

private struct TVMenuBar: View {
    let menu: TVMenu
    @FocusState private var focused: AppTab?
    @State private var left = Date.distantPast

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                Button { menu.tab = tab } label: { Text(tab.title) }
                    .buttonStyle(TVMenuButtonStyle(tab: tab, isSelected: tab == menu.tab))
                    .focused($focused, equals: tab)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(tab == menu.tab ? .isSelected : [])
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 69)
        .background(Color(red: 0.08, green: 0.055, blue: 0.05).opacity(0.52), in: Capsule())
        .animation(.easeOut(duration: 0.18), value: focused)
        // Hore nie je nič iné, preto ponuka „chytá“ výber v celej šírke. Na Domove sú vľavo platformy.
        .frame(maxWidth: menu.tab == .home ? nil : .infinity, alignment: .trailing)
        .focusSection()
        // Bezpečná zóna telky má 80 bodov po stranách a 60 hore, ponuka je 90 a 51 od okraja.
        .padding(.trailing, 10)
        .padding(.top, -9)
        .onChange(of: menu.requests) { _, _ in focused = menu.tab }
        .onChange(of: focused) { old, now in
            guard now != nil else { return left = Date() }
            // Systém dá výber na najbližšiu ikonu; začínať má na obrazovke, ktorá je otvorená.
            if old == nil, now != menu.tab, Date().timeIntervalSince(left) > 0.15 { focused = menu.tab }
        }
    }
}

/// Ikona v ponuke. Tá, na ktorej je výber, je biela aj s názvom.
private struct TVMenuButtonStyle: ButtonStyle {
    let tab: AppTab
    let isSelected: Bool
    @Environment(\.isFocused) private var focused

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            Image(systemName: tab.icon).font(.system(size: 28, weight: .medium))
            if focused { Text(tab.title).font(.system(size: 27, weight: .semibold)).fixedSize() }
        }
        .foregroundStyle(focused ? Color.ink : Color.white)
        .padding(.horizontal, focused ? 24 : 0)
        .frame(minWidth: 57)
        .frame(height: 57)
        .background(focused ? Color.white : Color.white.opacity(isSelected ? 0.24 : 0), in: Capsule())
        .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

/// Nadpis obrazovky, cesta späť do ponuky a miesto pre ňu.
struct TVPage: ViewModifier {
    let title: String
    let isCovered: Bool
    @Environment(TVMenu.self) private var menu

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 50, weight: .bold))
                .frame(height: 62)
                .padding(.leading, Metrics.edge)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .focusSection()
        }
        .onExitCommand { menu.takeFocus() }
        .reportsCover(isCovered)
    }
}

/// Hľadanie má hore klávesnicu cez celú šírku, preto je celé nižšie než ponuka.
struct TVSearchPage: ViewModifier {
    let isCovered: Bool
    @Environment(TVMenu.self) private var menu

    func body(content: Content) -> some View {
        content
            .padding(.top, isCovered ? 0 : 75)
            // Klávesnica nie je súčasťou obsahu, tlačidlo Späť treba zachytiť až nad ním. V detaile vracia o krok späť systém.
            .onExitCommand(perform: isCovered ? nil : { menu.takeFocus() })
            .reportsCover(isCovered)
    }
}

/// O koľko je obsah posunutý. Trieda, aby sa pri posúvaní nič neprekresľovalo.
@MainActor
final class ScrollSpot {
    fileprivate(set) var y: CGFloat = 0

    /// Obsah posúva systém podľa toho, kde je výber. Posúvať ho naraz aj odtiaľto by trhalo, preto sa dorovná až vtedy,
    /// keď sa systém nepohol alebo sa zastavil inde.
    func settle(at goal: CGFloat, scroll: () -> Void) async {
        let start = y
        for (wait, isLast) in [(120, false), (480, true)] {
            try? await Task.sleep(nanoseconds: UInt64(wait) * 1_000_000)
            if Task.isCancelled || abs(y - goal) <= 2 { return }
            if isLast || abs(y - start) < 1 { return scroll() }
        }
    }
}

extension View {
    /// Povie ponuke, či je nad obrazovkou otvorená iná.
    func reportsCover(_ isCovered: Bool) -> some View { modifier(TVCover(isCovered: isCovered)) }

    /// Meria, o koľko je tento obsah posunutý v ScrollView s menom `space`.
    func tracksScroll(_ spot: ScrollSpot, in space: String) -> some View {
        background {
            GeometryReader { geo in
                Color.clear.onChange(of: geo.frame(in: .named(space)).minY, initial: true) { _, y in spot.y = -y }
            }
        }
    }
}

private struct TVCover: ViewModifier {
    let isCovered: Bool
    @Environment(TVMenu.self) private var menu

    func body(content: Content) -> some View {
        content.onChange(of: isCovered, initial: true) { _, now in menu.isCovered = now }
    }
}
#endif
