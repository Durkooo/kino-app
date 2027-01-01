import SwiftUI

/// Poradie a skrývanie zoznamov na Domove.
struct HomeListsView: View {
    @EnvironmentObject private var addons: AddonStore

    var body: some View {
        let all = addons.allCatalogs
        List {
            Section {
                #if os(tvOS)
                Button { change { $0.setShowsWatched(!addons.layout.showsWatched) } } label: {
                    HStack {
                        Text("Skryť pozreté filmy")
                        Spacer()
                        Text(addons.layout.showsWatched ? "Nie" : "Áno").foregroundStyle(.secondary)
                    }
                }
                #else
                Toggle("Skryť pozreté filmy", isOn: Binding(get: { !addons.layout.showsWatched }, set: { hides in change { $0.setShowsWatched(!hides) } }))
                #endif
            } footer: {
                Text("Filmy, ktoré ste už videli, sa na Domove neukážu. V Knižnici, v hľadaní a vo výberoch ostanú.")
            }
            Section {
                #if os(tvOS)
                ForEach(all) { row($0, in: all) }
                #else
                ForEach(all) { row($0) }
                    .onMove { from, to in
                        var ids = all.map(\.id)
                        ids.move(fromOffsets: from, toOffset: to)
                        change { $0.setOrder(ids) }
                    }
                #endif
            } footer: {
                #if os(tvOS)
                Text("Stlačením zoznam posuniete alebo skryjete. Zmeny platia na všetkých zariadeniach.")
                #else
                Text("Zoznam posuniete potiahnutím za čiarky vpravo, okom ho skryjete. Zmeny platia aj na Apple TV.")
                #endif
            }
            if !addons.layout.isOriginal {
                Section {
                    Button("Obnoviť pôvodné poradie") { withAnimation { change { $0.reset() } } }
                    #if os(iOS)
                        .buttonStyle(.borderless)   // obyčajné tlačidlo by počas úprav zoznamu nereagovalo
                    #endif
                }
            }
        }
        .navigationTitle("Domov")
        #if os(iOS)
        // Čiarky na posúvanie sú viditeľné hneď, bez tlačidla Upraviť.
        .environment(\.editMode, .constant(.active))
        #endif
    }

    private func change(_ f: (inout HomeLayout) -> Void) {
        var l = addons.layout
        f(&l)
        addons.setLayout(l)
    }

    private func isHidden(_ c: CatalogSource) -> Bool { addons.layout.isHidden(c.id) }

    private func name(_ c: CatalogSource) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(c.title)
            Text(isHidden(c) ? "Skrytý" : c.addon.manifest.name).font(.caption).foregroundStyle(.secondary)
        }
        .opacity(isHidden(c) ? 0.5 : 1)
    }

    #if os(tvOS)
    @State private var chosen: CatalogSource?

    private func row(_ c: CatalogSource, in all: [CatalogSource]) -> some View {
        Button { chosen = c } label: {
            HStack {
                name(c)
                Spacer()
                Image(systemName: isHidden(c) ? "eye.slash" : "arrow.up.arrow.down").foregroundStyle(.secondary)
            }
        }
        .confirmationDialog(c.title, isPresented: Binding(get: { chosen?.id == c.id }, set: { if !$0 { chosen = nil } }), titleVisibility: .visible) {
            let i = all.firstIndex { $0.id == c.id } ?? 0
            if i > 0 {
                Button("Úplne hore") { move(c, to: 0, in: all) }
                Button("Vyššie") { move(c, to: i - 1, in: all) }
            }
            if i < all.count - 1 { Button("Nižšie") { move(c, to: i + 1, in: all) } }
            Button(isHidden(c) ? "Zobraziť na Domove" : "Skryť z Domova") { change { $0.setHidden(c.id, !isHidden(c)) } }
            Button("Zrušiť", role: .cancel) {}
        }
    }

    private func move(_ c: CatalogSource, to i: Int, in all: [CatalogSource]) {
        var ids = all.map(\.id).filter { $0 != c.id }
        ids.insert(c.id, at: i)
        withAnimation { change { $0.setOrder(ids) } }
    }
    #else
    private func row(_ c: CatalogSource) -> some View {
        HStack {
            name(c)
            Spacer()
            Button { withAnimation { change { $0.setHidden(c.id, !isHidden(c)) } } } label: {
                Image(systemName: isHidden(c) ? "eye.slash" : "eye").frame(width: 44, height: 36)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(isHidden(c) ? "Zobraziť na Domove" : "Skryť z Domova")
        }
    }
    #endif
}
