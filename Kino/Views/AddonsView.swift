import SwiftUI

struct AddonsView: View {
    @EnvironmentObject var addons: AddonStore
    @State private var urlText = ""
    @State private var busy = false
    @State private var message: String?
    @State private var report: [String] = []
    @State private var testing = false
    /// Stav podľa id addonu; kým chýba, ešte sa zisťuje.
    @State private var status: [String: AddonStatus] = [:]
    @State private var subtitles: AddonStatus?
    @State private var checking = false
    @State private var removing: InstalledAddon?
    @State private var returning: InstalledAddon?

    var body: some View {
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
                if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            Section("Nainštalované (synchronizujú sa cez iCloud)") {
                ForEach(addons.addons) { addon in
                    Button { removing = addon } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(addon.manifest.name).font(.headline)
                                Text([addon.manifest.version.map { "v\($0)" }, addon.manifest.description]
                                    .compactMap { $0 }.joined(separator: " · "))
                                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                StatusLine(status[addon.id])
                            }
                            Spacer()
                            Image(systemName: "trash").foregroundStyle(.red)
                        }
                    }
                    .tint(Color.primary)
                }
                if addons.usesOwnCinemeta { builtIn("Cinemeta (zoznamy a časti seriálov, vstavaná)", status[Cinemeta.addon.id]) }
                builtIn("Titulky (OpenSubtitles, vstavané)", subtitles)
                Button(checking ? "Zisťujem stav…" : "Zistiť stav znova") { Task { await check() } }
                    .disabled(checking)
            }
            if !addons.removed.isEmpty {
                Section {
                    ForEach(addons.removed) { addon in
                        Button { returning = addon } label: {
                            HStack {
                                Text(addon.manifest.name).font(.headline)
                                Spacer()
                                Image(systemName: "arrow.uturn.backward")
                            }
                        }
                        .tint(Color.primary)
                    }
                } header: {
                    Text("Odstránené")
                } footer: {
                    Text("Adresy aj s nastavením ostávajú uložené v tomto zariadení, addon sa dá kedykoľvek vrátiť.")
                }
            }
            Section("Podrobný technický výpis") {
                Button(testing ? "Testujem…" : "Vypísať podrobnosti") {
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
        }
        .navigationTitle("Addony")
        .task(id: addons.addons.map(\.id)) { await check() }
        .alert("Odstrániť addon \(removing?.manifest.name ?? "")?",
               isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
               presenting: removing) { addon in
            Button("Odstrániť", role: .destructive) { addons.remove(addon) }
            Button("Zrušiť", role: .cancel) {}
        } message: { _ in
            Text("Odstráni sa aj z ostatných zariadení s iCloudom. V tomto ostane medzi odstránenými, odkiaľ sa dá vrátiť.")
        }
        .alert("Vrátiť addon \(returning?.manifest.name ?? "")?",
               isPresented: Binding(get: { returning != nil }, set: { if !$0 { returning = nil } }),
               presenting: returning) { addon in
            Button("Vrátiť") { addons.restore(addon) }
            Button("Zabudnúť adresu", role: .destructive) { addons.forget(addon) }
            Button("Zrušiť", role: .cancel) {}
        }
    }

    private func builtIn(_ name: String, _ status: AddonStatus?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline)
            StatusLine(status)
        }
    }

    private func check() async {
        checking = true
        status = [:]
        subtitles = nil
        await withTaskGroup(of: (String?, AddonStatus).self) { group in
            for a in addons.addons + (addons.usesOwnCinemeta ? [Cinemeta.addon] : []) { group.addTask { (a.id, await AddonHealth.check(a)) } }
            group.addTask { (nil, await AddonHealth.checkBuiltinSubtitles()) }
            for await (id, s) in group where !Task.isCancelled {
                if let id { status[id] = s } else { subtitles = s }
            }
        }
        if !Task.isCancelled { checking = false }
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

/// Stav addonu alebo účtu; nil = ešte sa zisťuje.
struct StatusLine: View {
    private let status: AddonStatus?

    init(_ status: AddonStatus?) { self.status = status }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: icon).foregroundStyle(color)
            Text(status?.text ?? "Zisťujem…")
        }
        .font(.caption)
    }

    private var icon: String {
        switch status?.level {
        case .ok: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .problem: return "xmark.octagon.fill"
        case nil: return "circle.dotted"
        }
    }

    private var color: Color {
        switch status?.level {
        case .ok: return .green
        case .warning: return .orange
        case .problem: return .red
        case nil: return .gray
        }
    }
}
