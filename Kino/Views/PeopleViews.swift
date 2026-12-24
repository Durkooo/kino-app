import SwiftUI

/// Réžia a herci v detaile. Bez TMDB kľúča alebo bez údajov sa nezobrazí nič.
struct PeopleSection: View {
    let imdbID: String
    let onSelect: (Person) -> Void

    @EnvironmentObject private var tmdb: TMDBStore
    @State private var people: [Person] = []

    var body: some View {
        // VStack ostáva aj prázdny, inak by sa `.task` nespustilo.
        VStack(alignment: .leading, spacing: 0) {
            if !people.isEmpty {
                Text("Herci a tvorcovia").font(.title3.bold())
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: Metrics.spacing) {
                        ForEach(people) { p in
                            Button { onSelect(p) } label: { PersonCard(person: p) }
                                .buttonStyle(FocusRingButtonStyle())
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, Metrics.spacing)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: imdbID + tmdb.credential) {
            let found = await TMDBClient.people(imdbID: imdbID, credential: tmdb.credential)
            if !Task.isCancelled && !found.isEmpty { people = found }
        }
    }
}

struct PersonCard: View {
    let person: Person

    var body: some View {
        VStack(spacing: 8) {
            PersonPhoto(url: person.photoURL, size: Metrics.photo)
            VStack(spacing: 2) {
                Text(person.name).font(.caption.weight(.semibold))
                Text(person.role ?? " ").font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .frame(width: Metrics.photo + 24)
        }
        .padding(10)
    }
}

struct PersonPhoto: View {
    let url: String?
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url.flatMap(URL.init(string:))) { phase in
            if case .success(let img) = phase {
                img.resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.gray.opacity(0.25)
                    Image(systemName: "person.fill").font(.title2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Filmy a seriály jedného človeka, najznámejšie prvé.
struct PersonView: View {
    let person: Person

    @EnvironmentObject private var tmdb: TMDBStore
    @State private var titles: [PersonTitle] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var opened: MetaItem?
    @State private var resolving = false
    @State private var notFound = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.spacing) {
                HStack(spacing: 20) {
                    PersonPhoto(url: person.photoURL, size: Metrics.photo)
                    Text(person.name).font(.title.bold())
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.top, 20)

                if let error {
                    Text(error).foregroundStyle(.secondary).padding(.horizontal, Metrics.edge)
                } else if !loaded {
                    ProgressView("Načítavam…").frame(maxWidth: .infinity).padding(.top, 60)
                } else if titles.isEmpty {
                    Text("TMDB nemá k tomuto menu žiadne filmy.")
                        .foregroundStyle(.secondary).padding(.horizontal, Metrics.edge)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.posterW), spacing: Metrics.spacing)],
                          alignment: .leading, spacing: Metrics.spacing) {
                    ForEach(titles) { t in
                        Button { open(t) } label: {
                            PosterView(title: t.item.displayName, url: t.item.posterURL, caption: t.caption)
                        }
                        .posterButtonStyle()
                    }
                }
                .padding(.horizontal, Metrics.edge)
                .padding(.bottom, Metrics.spacing)
            }
        }
        .overlay {
            if resolving { ProgressView().scaleEffect(1.5) }
        }
        .alert("Titul sa nepodarilo prepojiť (chýba IMDb ID).", isPresented: $notFound) {
            Button("OK", role: .cancel) {}
        }
        .navigationDestination(item: $opened) { DetailView(item: $0) }
        .task(id: person.id) { await load() }
    }

    private func load() async {
        // Po návrate z detailu sa nesmie načítať odznova (stratila by sa pozícia).
        guard !loaded else { return }
        error = nil
        do {
            titles = try await TMDBClient.titles(personID: person.id, credential: tmdb.credential)
            loaded = true
        } catch {
            if !Task.isCancelled {
                self.error = (error as? TMDBError)?.errorDescription ?? "Filmy sa nepodarilo načítať. Skontroluj internet."
            }
        }
    }

    private func open(_ t: PersonTitle) {
        guard !resolving else { return }
        resolving = true
        Task {
            let meta = await TMDBClient.resolve(t.item, isMovie: t.isMovie, credential: tmdb.credential)
            resolving = false
            if let meta { opened = meta } else { notFound = true }
        }
    }
}
