import SwiftUI

struct StreamsView: View {
    let target: PlaybackTarget
    @EnvironmentObject var addons: AddonStore
    @EnvironmentObject var library: LibraryStore
    @State private var groups: [StreamGroup] = []
    @State private var loading = true
    @State private var session: PlayerSession?

    var body: some View {
        List {
            if loading {
                ProgressView("Hľadám zdroje…")
            } else if groups.isEmpty {
                Text("Žiadne zdroje. Nainštaluj addon so streammi v záložke Addony.")
                    .foregroundStyle(.secondary)
            }
            ForEach(groups) { group in
                Section(group.addon.manifest.name) {
                    ForEach(Array(group.streams.enumerated()), id: \.offset) { _, stream in
                        Button {
                            if stream.isPlayable { session = PlayerSession(stream: stream, target: target) }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(stream.name ?? "Stream").font(.headline)
                                if let t = stream.title ?? stream.description {
                                    Text(t).font(.caption).foregroundStyle(.secondary).lineLimit(4)
                                }
                                if !stream.isPlayable {
                                    Text(unsupportedReason(stream)).font(.caption2).foregroundStyle(.orange)
                                }
                            }
                        }
                        .disabled(!stream.isPlayable)
                    }
                }
            }
        }
        .navigationTitle([target.name, target.subtitle].compactMap { $0 }.joined(separator: " "))
        .task {
            loading = true
            groups = await addons.streams(type: target.type, id: target.videoId)
            loading = false
        }
        .fullScreenCover(item: $session) { s in
            PlayerRouter(stream: s.stream, target: s.target, startAt: library.resumePosition(for: s.target.videoId), library: library)
                .ignoresSafeArea()
        }
    }

    private func unsupportedReason(_ s: StreamItem) -> String {
        if s.infoHash != nil { return "Torrent – v tejto appke nepodporované" }
        if s.ytId != nil { return "YouTube – nepodporované" }
        if s.externalUrl != nil { return "Externý odkaz – nepodporované" }
        return "Nepodporovaný zdroj"
    }
}
