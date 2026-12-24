import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    @AppStorage(SubtitleSize.key) private var subtitleSize = SubtitleSize.standard
    @State private var tmdbKey = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Zdroje") {
                    NavigationLink {
                        AddonsView()
                    } label: {
                        HStack {
                            Label("Addony", systemImage: "puzzlepiece.extension")
                            Spacer()
                            Text("\(addons.addons.count)").foregroundStyle(.secondary)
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
                #if os(tvOS)
                Section("Plynulý obraz") { SmoothPictureStatus() }
                #endif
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
                }
            }
            .navigationTitle("Nastavenia")
        }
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
