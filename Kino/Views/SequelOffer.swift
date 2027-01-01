import SwiftUI

/// Po skončení filmu: má ďalší diel a Kino k nemu našlo zdroj. Sám sa nepustí, film býva na celý večer.
struct SequelOffer: View {
    let sequel: FilmSequel.Offer
    let onPlay: () -> Void
    let onSimilar: () -> Void
    let onClose: () -> Void

    private enum Field: Hashable { case play, similar, close }

    @FocusState private var focus: Field?

    #if os(tvOS)
    private static let posterWidth: CGFloat = 280
    #else
    private static let posterWidth: CGFloat = 110
    #endif

    var body: some View {
        HStack(spacing: Metrics.edge) {
            if let url = sequel.target.poster.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.white.opacity(0.1) }
                    .frame(width: Self.posterWidth, height: Self.posterWidth * 1.5)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("Ďalší diel").font(.headline).foregroundStyle(.white.opacity(0.7))
                Text(sequel.target.title).font(.title2.bold())
                Text(sequel.details).font(.callout).foregroundStyle(.white.opacity(0.7))
                VStack(alignment: .leading, spacing: 12) {
                    button("Pustiť", icon: "play.fill", id: .play, action: onPlay)
                    button("Podobné filmy", icon: "film.stack", id: .similar, action: onSimilar)
                    button("Zavrieť", icon: "xmark", id: .close, action: onClose)
                }
                .padding(.top, 6)
            }
        }
        .foregroundStyle(.white)
        .padding(Metrics.edge)
        #if os(tvOS)
        .defaultFocus($focus, .play)
        .onPlayPauseCommand(perform: onPlay)
        #endif
    }

    private func button(_ text: String, icon: String, id: Field, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(text)
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Color.white.opacity(id == .play ? 0.25 : 0.12), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
        .focused($focus, equals: id)
    }
}
