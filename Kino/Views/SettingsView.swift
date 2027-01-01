import SwiftUI

struct SettingsView: View {
    private enum Page: Hashable { case addons, account(BuiltInSource), speed, projector, lists, report }

    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    @EnvironmentObject private var library: LibraryStore
    @AppStorage(SubtitleSize.key) private var subtitleSize = SubtitleSize.standard
    @AppStorage(SubtitlePlace.key) private var subtitlePlace = SubtitlePlace.normal
    @State private var tmdbKey = ""
    @State private var path: [Page] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Zdroje") {
                    NavigationLink(value: Page.addons) {
                        HStack {
                            Label("Addony", systemImage: "puzzlepiece.extension")
                            Spacer()
                            Text("\(addons.addons.count)").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(BuiltInSource.allCases) { source in
                        NavigationLink(value: Page.account(source)) {
                            HStack {
                                Label(source.name, systemImage: "externaldrive")
                                Spacer()
                                Text(state(of: source)).foregroundStyle(.secondary)
                            }
                        }
                    }
                    NavigationLink(value: Page.speed) { Label("Rýchlosť pripojenia", systemImage: "speedometer") }
                }
                #if os(iOS)
                Section("Samsung televízor alebo projektor") {
                    NavigationLink(value: Page.projector) { Label("Kino na televízore", systemImage: "tv") }
                }
                #endif
                Section("Domov") {
                    NavigationLink(value: Page.lists) {
                        HStack {
                            Label("Zoznamy a pozreté filmy", systemImage: "list.bullet.indent")
                            Spacer()
                            Text("\(addons.homeCatalogs.count)").foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Veľkosť titulkov") {
                    ForEach(SubtitleSize.allCases) { size in
                        Button { subtitleSize = size } label: {
                            HStack {
                                Text(size.label)
                                Spacer()
                                if size == subtitleSize { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                Section {
                    ForEach(SubtitlePlace.allCases.reversed()) { place in
                        Button { subtitlePlace = place } label: {
                            HStack {
                                Text(place.label)
                                Spacer()
                                if place == subtitlePlace { Image(systemName: "checkmark") }
                            }
                        }
                    }
                } header: {
                    Text("Poloha titulkov")
                } footer: {
                    Text("„Celkom dole“ dá titulky z internetu do čierneho pásu pod obrazom. Titulky, ktoré sú priamo v súbore, ostanú na okraji obrazu.")
                }
                #if os(tvOS)
                Section("Plynulý obraz") { SmoothPictureStatus() }
                #endif
                Section("Keď niečo nejde") {
                    NavigationLink(value: Page.report) { Label("Správa o chybe", systemImage: "stethoscope") }
                }
                Section("TMDB (objavovanie, hľadanie a slovenské popisy)") {
                    if tmdb.hasCredential {
                        Label("Kľúč je uložený a synchronizuje sa cez iCloud", systemImage: "checkmark.circle")
                        Button("Odstrániť kľúč", role: .destructive) { tmdb.set("") }
                    } else {
                        TextField("TMDB API kľúč alebo Read Access Token", text: $tmdbKey)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                        Button("Uložiť kľúč") {
                            tmdb.set(tmdbKey)
                            tmdbKey = ""
                        }
                        .disabled(tmdbKey.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    Text("Údaje poskytuje TMDB. Táto appka používa TMDB API, ale nie je ním podporovaná ani certifikovaná.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .tvPage("Nastavenia", isCovered: !path.isEmpty)
            #if !os(tvOS)
            .navigationTitle("Nastavenia")
            #endif
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .addons: AddonsView()
                case .account(let source): AccountView(source: source)
                case .speed: SpeedView()
                case .lists: HomeListsView()
                case .report: ReportView()
                case .projector:
                    #if os(iOS)
                    ProjectorView(addons: addons, tmdb: tmdb, library: library)
                    #else
                    EmptyView()
                    #endif
                }
            }
        }
        #if !os(tvOS)
        // Inde sú ovládacie prvky biele, tu by nebolo poznať, čo je tlačidlo.
        .tint(.blue)
        #endif
    }

    private func state(of source: BuiltInSource) -> String {
        guard addons.accounts[source] != nil else { return "neprihlásené" }
        if let n = PlanNotice(source, source.savedCredit, ends: source.savedPlan?.ends) { return n.short }
        return source.savedCredit?.isEmpty == true ? "nedá sa prehrávať" : "prihlásené"
    }
}

#if os(tvOS)
/// Prepínanie telky povoľuje systém. Appka vie len to, či je prispôsobenie obsahu zapnuté, nie ktorá jeho časť.
private struct SmoothPictureStatus: View {
    @Environment(\.scenePhase) private var phase
    @State private var enabled = false

    var body: some View {
        Group {
            if enabled {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Prispôsobenie obsahu je v Apple TV zapnuté", systemImage: "checkmark.circle")
                    Text("Telka sa filmu prispôsobí, len ak je v ňom zapnutá aj snímková frekvencia (Match Frame Rate).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Text("Vypnuté. Zapni ho v Nastaveniach Apple TV: Video a zvuk → Prispôsobiť obsah (Match Content) → snímková frekvencia (Match Frame Rate).")
                    .foregroundStyle(.secondary)
            }
        }
        // Aj po návrate z Nastavení Apple TV.
        .onChange(of: phase, initial: true) { _, _ in enabled = DisplayMatcher.isEnabled }
    }
}
#endif
