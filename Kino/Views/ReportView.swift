import SwiftUI

extension ErrorReport {
    /// „iPhone“, „iPad“, „Apple TV“
    @MainActor static var thisDevice: String { UIDevice.current.model }

    @MainActor static func current(_ addons: AddonStore) -> ErrorReport {
        let d = UIDevice.current, now = Date(), f = DateFormatter()
        f.dateFormat = "d. M. yyyy H:mm"
        func app(_ key: String) -> String { Bundle.main.infoDictionary?[key] as? String ?? "?" }
        let accounts = BuiltInSource.allCases.map { s -> String in
            guard addons.accounts[s] != nil else { return "\(s.name) neprihlásený" }
            return "\(s.name) " + (s.savedCredit.map { $0.isEmpty ? "nedá sa prehrávať" : $0.label(s.service.plan) } ?? "prihlásený")
        }
        let speeds = (ConnectionSpeed.current?.sources ?? [:]).sorted { $0.key < $1.key }.map { "\($0.key) \(ConnectionSpeed.format($0.value))" }
        let link = ConnectionSpeed.Link.current?.label ?? "bez internetu"
        let installed = addons.addons.map { a in a.manifest.version.map { "\(a.manifest.name) \($0)" } ?? a.manifest.name }
        let version = "\(app("CFBundleShortVersionString")) (\(app("CFBundleVersion")))"
        let facts: [String] = [
            "Kino \(version) · \(machine) · \(d.systemName) \(d.systemVersion)",
            ([f.string(from: now), link] + speeds).joined(separator: " · "),
            "Účty: " + accounts.joined(separator: ", "),
            "Addony: " + (installed.isEmpty ? "žiadne" : installed.joined(separator: ", ")),
            "TMDB kľúč: " + (TMDBStore.savedCredential.isEmpty ? "nie" : "áno"),
        ]
        return ErrorReport(device: thisDevice, date: now, text: text(facts, PlayLog.shared.films))
    }

    /// „iPhone16,2“, „AppleTV14,1“
    private static var machine: String {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        guard size > 0 else { return "?" }
        var name = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.machine", &name, &size, nil, 0)
        return String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }
}

/// Správa o chybe z tohto zariadenia a na iPhone aj z Apple TV.
struct ReportView: View {
    @EnvironmentObject private var addons: AddonStore
    @State private var reports: [ErrorReport] = []
    @State private var copied: String?

    var body: some View {
        List {
            Section {
                #if os(tvOS)
                Text("Táto správa sa cez iCloud sama prenesie na iPhone. Tam ju skopírujete v Nastavenia → Správa o chybe.")
                #else
                Text("Keď pri prehrávaní niečo nejde, skopírujte správu a pošlite ju. Sú v nej názvy filmov a súborov a čo sa s nimi dialo. Heslá, mená účtov ani adresy v nej nie sú.")
                #endif
            }
            .foregroundStyle(.secondary)
            ForEach(reports) { r in
                Section(r.device) {
                    #if os(iOS)
                    Button {
                        UIPasteboard.general.string = r.text
                        copied = r.id
                    } label: {
                        Label(copied == r.id ? "Skopírované" : "Skopírovať správu", systemImage: copied == r.id ? "checkmark" : "doc.on.doc")
                    }
                    #endif
                    // Po riadkoch, aby sa dalo na telke posúvať ovládačom.
                    ForEach(Array(r.text.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                        row(line)
                    }
                }
            }
        }
        .navigationTitle("Správa o chybe")
        .onAppear(perform: load)
        .onReceive(NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) { _ in load() }
    }

    @ViewBuilder private func row(_ line: String) -> some View {
        let text = Text(line.isEmpty ? " " : line).font(.caption.monospaced())
        #if os(tvOS)
        text.focusable()
        #else
        text.listRowSeparator(.hidden)
        #endif
    }

    private func load() {
        let mine = ErrorReport.current(addons)
        mine.share()
        #if os(tvOS)
        reports = [mine]
        #else
        reports = [mine] + ErrorReport.received(except: mine.device)
        #endif
    }
}
