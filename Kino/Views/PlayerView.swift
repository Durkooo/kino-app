import SwiftUI
import AVKit

struct PlayerView: UIViewControllerRepresentable {
    let stream: StreamItem
    let target: PlaybackTarget
    let startAt: Double
    let library: LibraryStore
    var onFinished: () -> Void = {}

    func makeCoordinator() -> Coordinator { Coordinator(target: target, library: library, onFinished: onFinished) }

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
        private var endObserver: Any?
        private let onFinished: () -> Void
        private var finishedFired = false

        init(target: PlaybackTarget, library: LibraryStore, onFinished: @escaping () -> Void) {
            self.target = target
            self.library = library
            self.onFinished = onFinished
        }

        private func fireFinished() {
            guard !finishedFired else { return }
            finishedFired = true
            DispatchQueue.main.async { [onFinished] in onFinished() }
        }

        func attach(_ player: AVPlayer) {
            self.player = player
            observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 1),
                                                      queue: .main) { [weak self] _ in
                self?.save()
            }
            endObserver = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemDidPlayToEndTime, object: player.currentItem, queue: .main
            ) { [weak self] _ in self?.fireFinished() }
        }

        func save() {
            guard let player, let item = player.currentItem else { return }
            let pos = player.currentTime().seconds
            let dur = item.duration.seconds
            guard pos.isFinite, dur.isFinite, dur > 0 else { return }
            if dur > 60, pos / dur >= 0.95 { fireFinished() }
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
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
            endObserver = nil
            player?.pause()
            player = nil
        }
    }
}
