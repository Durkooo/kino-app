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
