import SwiftUI
import AVKit

struct PlayerView: UIViewControllerRepresentable {
    let stream: StreamItem
    let target: PlaybackTarget
    let startAt: Double
    let library: LibraryStore

    func makeCoordinator() -> Coordinator { Coordinator(target: target, library: library) }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        guard let s = stream.url, let url = URL(string: s) else { return vc }

        var options: [String: Any] = [:]
        if let headers = stream.behaviorHints?.proxyHeaders?.request, !headers.isEmpty {
            options["AVURLAssetHTTPHeaderFieldsKey"] = headers
        }
        let asset = AVURLAsset(url: url, options: options)
        let item = AVPlayerItem(asset: asset)

        let title = AVMutableMetadataItem()
        title.identifier = .commonIdentifierTitle
        title.value = ([target.name, target.subtitle].compactMap { $0 }.joined(separator: " ")) as NSString
        title.extendedLanguageTag = "und"
        item.externalMetadata = [title]

        let player = AVPlayer(playerItem: item)
        vc.player = player
        context.coordinator.attach(player)

        if startAt > 5 {
            player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600))
        }
        player.play()
        return vc
    }

    func updateUIViewController(_ uiViewController: AVPlayerViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: AVPlayerViewController, coordinator: Coordinator) {
        coordinator.stop()
    }

    final class Coordinator {
        let target: PlaybackTarget
        let library: LibraryStore
        private var player: AVPlayer?
        private var observer: Any?

        init(target: PlaybackTarget, library: LibraryStore) {
            self.target = target
            self.library = library
        }

        func attach(_ player: AVPlayer) {
            self.player = player
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 1),
                                                      queue: .main) { [weak self] _ in
                self?.save()
            }
        }

        func save() {
            guard let player, let item = player.currentItem else { return }
            let pos = player.currentTime().seconds
            let dur = item.duration.seconds
            guard pos.isFinite, dur.isFinite, dur > 0 else { return }
            let target = self.target
            let library = self.library
            Task { @MainActor in library.record(target: target, position: pos, duration: dur) }
        }

        func stop() {
            save()
            let library = self.library
            Task { @MainActor in library.flushCloud() }
            if let observer { player?.removeTimeObserver(observer) }
            observer = nil
            player?.pause()
            player = nil
        }
    }
}
