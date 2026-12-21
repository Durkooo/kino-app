import SwiftUI

struct AddonsView: View {
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var tmdb: TMDBStore
    @State private var tmdbKey = ""
    @State private var urlText = ""
    @State private var busy = false
    @State private var message: String?
    @State private var report: [String] = []
    @State private var testing = false

    var body: some View {
        NavigationStack {
            List {
                Section("Pridať addon") {
                    TextField("URL manifestu (https://…/manifest.json)", text: $urlText)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        #endif
                        .autocorrectionDisabled()
                    Button(busy ? "Pridávam…" : "Pridať") { add(urlText) }
                        .disabled(busy || urlText.isEmpty)
                    if addons.addons.isEmpty {
                        Button("Obnoviť predvolený (Cinemeta)") { add(AddonStore.defaultManifest) }
                    }
                    if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
                }
                Section("TMDB (objavovanie podľa žánrov a platforiem)") {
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
                Section("Diagnostika addonov") {
                    Button(testing ? "Testujem…" : "Otestovať addony") {
                        testing = true
                        report = []
                        Task {
                            report = await AddonDiagnostics.run(addons.addons)
                            testing = false
                        }
                    }
                    .disabled(testing)
                    ForEach(Array(report.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption.monospaced()).foregroundStyle(line.hasPrefix("■") ? .primary : .secondary)
                    }
                }
                Section("Nainštalované (synchronizujú sa cez iCloud)") {
                    ForEach(addons.addons) { addon in
                        Button(role: .destructive) { addons.remove(addon) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(addon.manifest.name).font(.headline)
                                    Text([addon.manifest.version.map { "v\($0)" }, addon.manifest.description]
                                        .compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "trash")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Addony")
        }
    }

    private func add(_ text: String) {
        busy = true
        message = nil
        Task {
            do {
                try await addons.install(urlString: text)
                urlText = ""
                message = "Addon pridaný."
            } catch {
                message = "Nepodarilo sa pridať addon: \(error.localizedDescription)"
            }
            busy = false
        }
    }
}
