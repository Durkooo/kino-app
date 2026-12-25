import SwiftUI

/// Hlavné obrazovky appky.
enum AppTab: CaseIterable, Identifiable {
    case home, suggestions, search, library, settings

    var id: Self { self }

    var title: String {
        switch self {
        case .home: return "Domov"
        case .suggestions: return "Návrhy"
        case .search: return "Hľadať"
        case .library: return "Knižnica"
        case .settings: return "Nastavenia"
        }
    }

    var label: some View { Label(title, systemImage: icon) }

    var icon: String {
        switch self {
        case .home: return "house"
        case .suggestions: return "sparkles"
        case .search: return "magnifyingglass"
        case .library: return "books.vertical"
        case .settings: return "gearshape"
        }
    }
}

extension View {
    /// Na iPhone patrí celá obrazovka titulu, spodná lišta sa vráti s Domovom.
    @ViewBuilder func hidesTabBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }

    /// Na telke miesto pre ponuku nad klávesnicou a tlačidlo Späť, ktoré vedie do ponuky. Na iPhone nič.
    @ViewBuilder func tvSearchPage(isCovered: Bool) -> some View {
        #if os(tvOS)
        modifier(TVSearchPage(isCovered: isCovered))
        #else
        self
        #endif
    }

    /// Na telke nadpis vľavo hore a tlačidlo Späť, ktoré vedie do hlavnej ponuky. Na iPhone nič.
    /// - Parameter isCovered: nad touto obrazovkou je otvorená iná, napríklad detail
    @ViewBuilder func tvPage(_ title: String, isCovered: Bool) -> some View {
        #if os(tvOS)
        modifier(TVPage(title: title, isCovered: isCovered))
        #else
        self
        #endif
    }
}
