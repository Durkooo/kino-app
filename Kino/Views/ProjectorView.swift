#if os(iOS)
import SwiftUI

/// Nastavenia → Kino na televízore: číslo na opísanie do televízora a potvrdenie prenosu.
struct ProjectorView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var server: ProjectorServer

    init(addons: AddonStore, tmdb: TMDBStore, library: LibraryStore) {
        _server = StateObject(wrappedValue: ProjectorServer {
            ProjectorLink.payload(addons: addons.addons.map(\.manifestURL.absoluteString), tmdb: tmdb.credential, webshare: addons.accounts[.webshare],
                                  sosac: addons.accounts[.sosac], watchlist: library.watchlist, progress: Array(library.progress.values), watched: library.watchedIDs,
                                  layout: addons.layout, reports: addons.reports.items)
        })
    }

    var body: some View {
        List {
            Section { state.frame(maxWidth: .infinity).padding(.vertical, 14) }
            Section("Ako na to") {
                step(1, "Televízor alebo projektor musí byť v tej istej Wi-Fi ako tento iPhone.")
                step(2, "Otvorte na ňom Kino a zvoľte Preniesť z iPhonu.")
                step(3, "Naklikajte tam číslo, ktoré vidíte hore.")
                step(4, "Tu porovnajte štvorciferné číslo a prenos povoľte.")
            }
            Section {
                Text("Prenesú sa addony, prihlásenie do Webshare a Sosáča, TMDB kľúč, Môj zoznam, rozpozerané filmy, nahlásené súbory a poradie zoznamov na Domove. Idú priamo medzi zariadeniami v domácej sieti a zašifrované. FastShare sa neprenáša.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Kino na televízore")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            // So zhasnutým displejom by iPhone televízoru neodpovedal.
            UIApplication.shared.isIdleTimerDisabled = true
            server.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            server.stop()
        }
        .onChange(of: scenePhase) { old, new in
            if new == .active, old != .active, server.phase == .noWiFi || server.phase == .blocked || old == .background { server.start() }
        }
    }

    @ViewBuilder private var state: some View {
        switch server.phase {
        case .starting:
            ProgressView()
        case .ready(let code):
            VStack(spacing: 8) {
                Text("Číslo pre televízor").foregroundStyle(.secondary)
                big(ProjectorLink.grouped(code))
            }
        case .asked(let check):
            VStack(spacing: 14) {
                Text("Televízor žiada o vaše údaje. Je na ňom toto číslo?").multilineTextAlignment(.center)
                big(check)
                HStack(spacing: 14) {
                    Button("Zamietnuť", role: .cancel) { server.refuse() }.buttonStyle(.bordered)
                    Button("Povoliť") { server.approve() }.buttonStyle(.borderedProminent)
                }
                .controlSize(.large)
            }
        case .sending:
            VStack(spacing: 10) {
                ProgressView()
                Text("Posielam…").foregroundStyle(.secondary)
            }
        case .done:
            result("Prenesené. Kino na televízore je pripravené.", icon: "checkmark.circle.fill")
        case .refused:
            result("Prenos je zamietnutý.", icon: "xmark.circle.fill")
        case .noWiFi:
            VStack(spacing: 12) {
                Text("Pripojte iPhone k Wi-Fi, na ktorej je aj televízor.").multilineTextAlignment(.center)
                Button("Skúsiť znova") { server.start() }
            }
        case .blocked:
            VStack(spacing: 12) {
                Text("Prenos sa nepodarilo zapnúť. V Nastaveniach iPhonu povoľte Kinu lokálnu sieť a skúste to znova.").multilineTextAlignment(.center)
                Button("Skúsiť znova") { server.start() }
            }
        }
    }

    private func big(_ text: String) -> some View {
        Text(text).font(.system(size: 58, weight: .heavy).monospacedDigit()).minimumScaleFactor(0.5).lineLimit(1)
    }

    private func result(_ text: String, icon: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 44)).foregroundStyle(.secondary)
            Text(text).multilineTextAlignment(.center)
            Button("Ďalší televízor") { server.again() }
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        Label { Text(text) } icon: { Text("\(n)").font(.headline) }
    }
}
#endif
