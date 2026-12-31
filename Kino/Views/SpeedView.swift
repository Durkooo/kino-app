import SwiftUI

/// Skúška rýchlosti: zmeria, ako rýchlo idú súbory z jednotlivých zdrojov, a podľa toho sa vyberá veľkosť filmu.
struct SpeedView: View {
    @EnvironmentObject private var addons: AddonStore
    @StateObject private var check = SpeedCheck()
    @State private var task: Task<Void, Never>?

    private var hasSources: Bool { !addons.sources.isEmpty }

    var body: some View {
        List {
            Section {
                Button(check.step != nil ? "Zastaviť" : check.rows.isEmpty ? "Zmerať rýchlosť" : "Zmerať znova") {
                    if check.step != nil { task?.cancel() } else { start() }
                }
                .disabled(!hasSources)
                if let step = check.step {
                    HStack(spacing: 14) {
                        ProgressView()
                        Text(step).foregroundStyle(.secondary)
                    }
                }
                if !hasSources { note("Najprv pridajte addon so zdrojmi.") }
            } footer: {
                note("Kino stiahne z každého zdroja kúsok skúšobného filmu, najviac 60 MB. Potom vyberá také veľké súbory, aby sa film nesekal.")
            }
            if !check.rows.isEmpty {
                Section(title) {
                    ForEach(check.rows) { row($0) }
                }
            }
            if check.step == nil, check.date != nil {
                Section {
                    Button("Vymazať meranie", role: .destructive) { check.forget() }
                } footer: {
                    note(check.isOld ? "Meranie je staršie ako mesiac a už sa nepoužíva. Zmerajte rýchlosť znova."
                                     : "Priveľké súbory ostávajú v zozname zdrojov, len sa nepúšťajú samy. Meranie platí mesiac a len na tomto pripojení.")
                }
            }
        }
        .navigationTitle("Rýchlosť pripojenia")
        .onAppear { if check.step == nil { check.load(on: ConnectionSpeed.Link.current) } }
        .onDisappear { task?.cancel() }
    }

    private var title: String {
        guard let date = check.date else { return "Výsledok" }
        let day = Calendar.current.dateComponents([.day, .month], from: date)
        return ["Zmerané \(day.day ?? 0). \(day.month ?? 0).", check.link?.label].compactMap { $0 }.joined(separator: " ")
    }

    private func start() {
        task = Task { await check.run(addons, on: ConnectionSpeed.Link.current) }
    }

    private func row(_ r: SpeedCheck.Row) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(r.name).font(.headline)
                Spacer()
                if let speed = r.speed { Text(ConnectionSpeed.format(speed)).font(.headline.monospacedDigit()) }
            }
            if let text = r.note ?? r.speed.map(ConnectionSpeed.meaning) { note(text) }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
    }
}
