import SwiftUI
import AVKit
import VLCKitSPM

/// Vyberie prehrávač: natívny AVPlayer pre MP4/HLS, VLC pre MKV a ostatné formáty.
struct PlayerRouter: View {
    let stream: StreamItem
    let target: PlaybackTarget
    let lang: StreamLang
    let subtitleAddons: [InstalledAddon]
    let startAt: Double
    let library: LibraryStore

    var body: some View {
        if let s = stream.url, let url = URL(string: s) {
            // Natívny prehrávač len pre slovenský/český zvuk (titulky netreba). Inak VLC kvôli titulkom.
            if !lang.wantsSlovakSubtitles && Self.preferNative(url: url, filename: stream.behaviorHints?.filename) {
                PlayerView(stream: stream, target: target, startAt: startAt, library: library)
            } else {
                VLCPlayerView(url: url, target: target, lang: lang, subtitleAddons: subtitleAddons,
                              filename: stream.behaviorHints?.filename,
                              headers: stream.behaviorHints?.proxyHeaders?.request ?? [:],
                              startAt: startAt, library: library)
            }
        } else {
            Text("Neplatná adresa streamu")
        }
    }

    static func preferNative(url: URL, filename: String?) -> Bool {
        let name = filename ?? url.lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()
        return ["mp4", "m4v", "mov", "m3u8"].contains(ext)
    }
}

// MARK: - Ovládač VLC prehrávača

final class VLCController: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    struct Track: Identifiable {
        let id: Int32
        let name: String
    }

    let player = VLCMediaPlayer()
    @Published var isPlaying = false
    @Published var buffering = true
    @Published var failed = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var audioTracks: [Track] = []
    @Published var subtitleTracks: [Track] = []
    @Published var currentAudio: Int32 = -1
    @Published var currentSub: Int32 = -1
    @Published var status: String?
    @Published var subtitleDelay: Double = 0

    /// Jazyk zvuku podľa zdroja; z názvov stôp v súbore sa spresní.
    var streamLang: StreamLang = .unknown
    /// Beží od štartu: hľadanie slovenských titulkov (len pre anglický/neoznačený zvuk).
    var subtitleSearch: Task<SubtitleHit?, Never>?
    var delayKey: String?
    private var policyApplied = false

    var onProgress: ((Double, Double) -> Void)?
    private var startAt: Double = 0
    private var didResume = false
    private var timer: Timer?
    private var lastReport = Date.distantPast

    func load(url: URL, startAt: Double) {
        self.startAt = startAt
        player.media = VLCMedia(url: url)
        player.delegate = self
        player.play()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func toggle() {
        if player.isPlaying { player.pause() } else { player.play() }
    }

    func seek(to seconds: Double) {
        var s = max(0, seconds)
        if duration > 0 { s = min(s, duration - 1) }
        player.time = VLCTime(int: Int32(s * 1000))
        position = s
    }

    func seek(by delta: Double) { seek(to: position + delta) }

    func selectAudio(_ id: Int32) {
        player.currentAudioTrackIndex = id
        currentAudio = id
    }

    func selectSub(_ id: Int32) {
        player.currentVideoSubTitleIndex = id
        currentSub = id
    }

    func shiftSubtitles(by delta: Double) {
        setSubtitleDelay(subtitleDelay + delta)
    }

    func setSubtitleDelay(_ seconds: Double) {
        subtitleDelay = (seconds * 10).rounded() / 10
        player.currentVideoSubTitleDelay = Int(subtitleDelay * 1_000_000)
        if let k = delayKey { UserDefaults.standard.set(subtitleDelay, forKey: k) }
    }

    /// Zvuk a titulky podľa jazyka: SK/CZ = bez titulkov; EN = slovenské titulky (zo súboru, inak z addonu).
    @MainActor
    func applyLanguagePolicy() async {
        refreshTracks()
        var audioLang = streamLang

        // 1) Zvuk: ak je v súbore viac stôp, vyber najlepší jazyk (SK, CZ, EN).
        let candidates = audioTracks.filter { $0.id >= 0 }.compactMap { t -> (Track, StreamLang)? in
            LangDetector.classifyTrack(t.name).map { (t, $0) }
        }
        if let best = candidates.min(by: { $0.1 < $1.1 }) {
            audioLang = best.1
            if best.0.id != currentAudio { selectAudio(best.0.id) }
        }

        // 2) Titulky.
        if !audioLang.wantsSlovakSubtitles {
            selectSub(-1)
            return
        }
        if let sk = subtitleTracks.first(where: { LangDetector.classifyTrack($0.name) == .sk }) {
            selectSub(sk.id)
            if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
            flash("Slovenské titulky (zo súboru)")
            return
        }
        selectSub(-1)
        status = "Hľadám slovenské titulky…"
        if let hit = await subtitleSearch?.value {
            _ = player.addPlaybackSlave(hit.url, type: .subtitle, enforce: true)
            if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
            try? await Task.sleep(nanoseconds: 800_000_000)
            refreshTracks()
            flash(hit.matchedByHash ? "Slovenské titulky pridané (podľa súboru)" : "Slovenské titulky pridané")
        } else {
            flash("Slovenské titulky sa nenašli")
        }
    }

    @MainActor
    private func flash(_ text: String) {
        status = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if status == text { status = nil }
        }
    }

    func stop() {
        subtitleSearch?.cancel()
        timer?.invalidate()
        timer = nil
        report(force: true)
        player.delegate = nil
        player.stop()
    }

    // MARK: Interné

    func mediaPlayerStateChanged(_ aNotification: Notification!) {
        DispatchQueue.main.async { [weak self] in self?.handleState() }
    }

    private func handleState() {
        switch player.state {
        case .buffering, .opening:
            buffering = true
        case .playing:
            buffering = false
            isPlaying = true
            if !didResume {
                didResume = true
                if startAt > 5 { player.time = VLCTime(int: Int32(startAt * 1000)) }
            }
            refreshTracks()
        case .paused:
            isPlaying = false
        case .error:
            failed = true
            buffering = false
            isPlaying = false
        case .ended, .stopped:
            isPlaying = false
        default:
            break
        }
    }

    private func tick() {
        position = Double(player.time.intValue) / 1000
        if let len = player.media?.length.intValue, len > 0 { duration = Double(len) / 1000 }
        let playing = player.isPlaying
        if playing != isPlaying { isPlaying = playing }
        if playing && audioTracks.isEmpty { refreshTracks() }
        report(force: false)
    }

    private func report(force: Bool) {
        guard duration > 0, position > 0 else { return }
        if force || Date().timeIntervalSince(lastReport) > 5 {
            lastReport = Date()
            onProgress?(position, duration)
        }
    }

    private func refreshTracks() {
        let an = (player.audioTrackNames as? [String]) ?? []
        let ai = (player.audioTrackIndexes as? [NSNumber]) ?? []
        audioTracks = zip(ai, an).map { pair in Track(id: pair.0.int32Value, name: pair.1) }
        let sn = (player.videoSubTitlesNames as? [String]) ?? []
        let si = (player.videoSubTitlesIndexes as? [NSNumber]) ?? []
        subtitleTracks = zip(si, sn).map { pair in Track(id: pair.0.int32Value, name: pair.1) }
        currentAudio = player.currentAudioTrackIndex
        currentSub = player.currentVideoSubTitleIndex

        if !policyApplied && !audioTracks.isEmpty {
            policyApplied = true
            Task { @MainActor in
                // Chvíľu počkáme, nech sa načítajú aj titulkové stopy zo súboru.
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                await self.applyLanguagePolicy()
            }
        }
    }
}

struct VLCVideoSurface: UIViewRepresentable {
    let controller: VLCController

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .black
        controller.player.drawable = v
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

// MARK: - Obrazovka prehrávača

struct VLCPlayerView: View {
    let url: URL
    let target: PlaybackTarget
    let lang: StreamLang
    let subtitleAddons: [InstalledAddon]
    let filename: String?
    let headers: [String: String]
    let startAt: Double
    let library: LibraryStore

    @Environment(\.dismiss) private var dismiss
    @StateObject private var vlc = VLCController()
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoSurface(controller: vlc).ignoresSafeArea()

            if vlc.buffering && !vlc.failed {
                ProgressView().scaleEffect(1.6)
            }
            if vlc.failed {
                VStack(spacing: 12) {
                    Text("Prehrávanie zlyhalo").font(.headline)
                    Text("Skús iný zdroj.").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let st = vlc.status {
                VStack {
                    Text(st)
                        .font(.callout.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(.black.opacity(0.65), in: Capsule())
                    Spacer()
                }
                .padding(.top, 24)
            }
            if controlsVisible || vlc.failed { controls }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        #if os(tvOS)
        .focusable(!controlsVisible)
        .onPlayPauseCommand { vlc.toggle(); showControls() }
        .onExitCommand { dismiss() }
        .onMoveCommand { _ in showControls() }
        .onTapGesture { showControls() }
        #else
        .onTapGesture { toggleControls() }
        #endif
        .onAppear { start() }
        .onDisappear { finish() }
    }

    // MARK: Ovládanie

    private var controls: some View {
        VStack {
            HStack(spacing: 16) {
                #if !os(tvOS)
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.title3.bold())
                        .padding(12)
                        .background(.black.opacity(0.5), in: Circle())
                }
                #endif
                Text([target.name, target.subtitle].compactMap { $0 }.joined(separator: " "))
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
            }
            Spacer()
            VStack(spacing: 16) {
                progressBar
                HStack(spacing: Metrics.spacing * 1.5) {
                    Button { vlc.seek(by: -10); showControls() } label: { Image(systemName: "gobackward.10") }
                    Button { vlc.toggle(); showControls() } label: {
                        Image(systemName: vlc.isPlaying ? "pause.fill" : "play.fill")
                    }
                    Button { vlc.seek(by: 10); showControls() } label: { Image(systemName: "goforward.10") }
                    Spacer()
                    trackMenu(title: "Zvuk", icon: "speaker.wave.2", tracks: vlc.audioTracks,
                              current: vlc.currentAudio) { vlc.selectAudio($0) }
                    trackMenu(title: "Titulky", icon: "captions.bubble", tracks: vlc.subtitleTracks,
                              current: vlc.currentSub) { vlc.selectSub($0) }
                    Menu {
                        Button("Titulky skôr (−0,5 s)") { vlc.shiftSubtitles(by: -0.5); showControls() }
                        Button("Titulky neskôr (+0,5 s)") { vlc.shiftSubtitles(by: 0.5); showControls() }
                        Button("Pôvodný čas") { vlc.setSubtitleDelay(0); showControls() }
                    } label: {
                        Label(String(format: "%+.1f s", vlc.subtitleDelay), systemImage: "timer")
                    }
                }
                .font(.title2)
            }
        }
        .padding(Metrics.edge)
        .background(
            LinearGradient(colors: [.black.opacity(0.6), .clear, .black.opacity(0.7)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        )
    }

    private var progressBar: some View {
        HStack(spacing: 12) {
            Text(format(vlc.position)).font(.caption.monospacedDigit())
            #if os(tvOS)
            ProgressView(value: min(vlc.position, max(vlc.duration, 1)), total: max(vlc.duration, 1))
            #else
            Slider(value: Binding(get: { vlc.position }, set: { vlc.seek(to: $0); showControls() }),
                   in: 0...max(vlc.duration, 1))
            #endif
            Text(format(vlc.duration)).font(.caption.monospacedDigit())
        }
    }

    private func trackMenu(title: String, icon: String, tracks: [VLCController.Track],
                           current: Int32, select: @escaping (Int32) -> Void) -> some View {
        Menu {
            ForEach(tracks) { t in
                Button {
                    select(t.id)
                    showControls()
                } label: {
                    if t.id == current {
                        Label(t.name, systemImage: "checkmark")
                    } else {
                        Text(t.name)
                    }
                }
            }
        } label: {
            Label(title, systemImage: icon)
        }
        .disabled(tracks.isEmpty)
    }

    private func format(_ seconds: Double) -> String {
        let t = Int(max(0, seconds))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    // MARK: Životný cyklus

    private func start() {
        vlc.onProgress = { pos, dur in
            Task { @MainActor in library.record(target: target, position: pos, duration: dur) }
        }
        vlc.streamLang = lang
        vlc.delayKey = "subtitleDelay.\(target.videoId)"
        let saved = UserDefaults.standard.double(forKey: vlc.delayKey ?? "")
        if saved != 0 { vlc.subtitleDelay = saved }
        if lang.wantsSlovakSubtitles {
            let t = target, u = url, f = filename, h = headers, a = subtitleAddons
            vlc.subtitleSearch = Task {
                await SubtitleService.findSlovak(type: t.type, id: t.videoId, url: u, filename: f, headers: h, addons: a)
            }
        }
        vlc.load(url: url, startAt: startAt)
        scheduleHide()
    }

    private func finish() {
        hideTask?.cancel()
        vlc.stop()
        Task { @MainActor in library.flushCloud() }
    }

    private func showControls() {
        controlsVisible = true
        scheduleHide()
    }

    private func toggleControls() {
        if controlsVisible {
            controlsVisible = false
            hideTask?.cancel()
        } else {
            showControls()
        }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled && vlc.isPlaying {
                await MainActor.run { controlsVisible = false }
            }
        }
    }
}
