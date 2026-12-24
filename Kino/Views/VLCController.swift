import SwiftUI
import VLCKitSPM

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
    /// Hľadanie externých titulkov. Pri anglickom/neoznačenom zdroji beží už od štartu filmu.
    var findSubtitles: (() async -> SubtitleHits)?
    private var subtitleSearch: Task<SubtitleHits, Never>?
    var delayKey: String?
    private var policyApplied = false

    var onProgress: ((Double, Double) -> Void)?
    /// Pozícia ≥ 95 % (záverečné titulky). Spustí sa najviac raz.
    var onNearEnd: (() -> Void)?
    /// Prehralo sa až do konca. Spustí sa najviac raz.
    var onEnded: (() -> Void)?
    private var nearEndFired = false
    private var ended = false
    /// Po skoku VLC ešte chvíľu hlási starý čas; dovtedy ukazujeme cieľ, aby bežec neposkakoval.
    private var holdPositionUntil = Date.distantPast
    private var startAt: Double = 0
    private var didResume = false
    private var timer: Timer?
    private var lastReport = Date.distantPast

    func load(url: URL, startAt: Double, headers: [String: String] = [:], subtitleSize: SubtitleSize = .standard) {
        self.startAt = startAt
        setSubtitleSize(subtitleSize)
        if streamLang.wantsSubtitles { subtitleSearch = startSubtitleSearch() }
        let media = VLCMedia(url: url)
        // VLC vie len User-Agent a Referer (iné hlavičky z `proxyHeaders` nepodporuje).
        for (k, v) in headers {
            switch k.lowercased() {
            case "user-agent": media.addOption(":http-user-agent=\(v)")
            case "referer", "referrer": media.addOption(":http-referrer=\(v)")
            default: break
            }
        }
        player.media = media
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
        holdPositionUntil = Date().addingTimeInterval(1.2)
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

    /// Veľkosť textových titulkov, prejaví sa hneď. VLCKit túto metódu má, ale neuvádza ju v hlavičkách.
    func setSubtitleSize(_ size: SubtitleSize) {
        let sel = Selector(("setTextRendererFontSize:"))
        guard player.responds(to: sel) else { return }
        _ = player.perform(sel, with: NSNumber(value: size.rawValue))
    }

    func shiftSubtitles(by delta: Double) {
        setSubtitleDelay(subtitleDelay + delta)
    }

    func setSubtitleDelay(_ seconds: Double) {
        subtitleDelay = (seconds * 10).rounded() / 10
        player.currentVideoSubTitleDelay = Int(subtitleDelay * 1_000_000)
        if let k = delayKey { UserDefaults.standard.set(subtitleDelay, forKey: k) }
    }

    private func startSubtitleSearch() -> Task<SubtitleHits, Never> {
        let find = findSubtitles
        return Task { await find?() ?? SubtitleHits() }
    }

    /// Titulková stopa zo súboru. „Forced“ prekladajú len pár cudzích viet, preto sa nerátajú.
    private func embeddedSubtitles(_ lang: StreamLang) -> Track? {
        subtitleTracks.first {
            let name = $0.name.folding(options: .diacriticInsensitive, locale: nil).lowercased()
            return LangDetector.classifyTrack($0.name) == lang && !name.contains("forced") && !name.contains("vynuten")
        }
    }

    /// Zvuk a titulky podľa jazyka: SK/CZ zvuk = bez titulkov. Pri anglickom v poradí:
    /// slovenské zo súboru, slovenské z internetu, české zo súboru, české z internetu.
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
        if !audioLang.wantsSubtitles {
            selectSub(-1)
            return
        }
        if let sk = embeddedSubtitles(.sk) {
            useSubtitles(sk, "Slovenské titulky (zo súboru)")
            return
        }
        selectSub(-1)
        status = "Hľadám slovenské titulky…"
        let search = subtitleSearch ?? startSubtitleSearch()
        subtitleSearch = search
        let found = await search.value
        guard timer != nil, !ended else { return }
        // Kým sme hľadali, používateľ si mohol vybrať titulky sám.
        guard player.currentVideoSubTitleIndex < 0 else { status = nil; return }

        if let url = found.slovak {
            await addSubtitles(url, "Slovenské titulky")
        } else if let cz = embeddedSubtitles(.cz) {
            useSubtitles(cz, "Slovenské titulky sa nenašli, idú české (zo súboru)")
        } else if let url = found.czech {
            await addSubtitles(url, "Slovenské titulky sa nenašli, idú české")
        } else {
            flash("Slovenské ani české titulky sa nenašli")
        }
    }

    @MainActor
    private func useSubtitles(_ track: Track, _ message: String) {
        selectSub(track.id)
        if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
        flash(message)
    }

    @MainActor
    private func addSubtitles(_ url: URL, _ message: String) async {
        _ = player.addPlaybackSlave(url, type: .subtitle, enforce: true)
        if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
        try? await Task.sleep(nanoseconds: 800_000_000)
        refreshTracks()
        flash(message)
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

    func mediaPlayerStateChanged(_ aNotification: Notification) {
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
                if startAt > 5 { seek(to: startAt) }
            }
            refreshTracks()
        case .paused:
            isPlaying = false
        case .error:
            failed = true
            buffering = false
            isPlaying = false
        case .ended:
            isPlaying = false
            handleEnd()
        case .stopped:
            isPlaying = false
        default:
            break
        }
    }

    /// VLC hlási koniec aj pri výpadku streamu; za dopozerané berieme len skutočný záver.
    private func handleEnd() {
        guard !ended else { return }
        ended = true
        buffering = false
        timer?.invalidate()
        if duration > 0, position / duration >= 0.9 {
            position = duration
            report(force: true)
            onEnded?()
        } else {
            failed = true
        }
    }

    private func tick() {
        guard !ended else { return }
        if Date() >= holdPositionUntil { position = Double(player.time.intValue) / 1000 }
        if let len = player.media?.length.intValue, len > 0 { duration = Double(len) / 1000 }
        let playing = player.isPlaying
        if playing != isPlaying { isPlaying = playing }
        if playing && audioTracks.isEmpty { refreshTracks() }
        if duration > 60, position / duration >= 0.95, !nearEndFired {
            nearEndFired = true
            onNearEnd?()
        }
        report(force: false)
    }

    private func report(force: Bool) {
        guard duration > 0, position > 0 else { return }
        // Kým sa neskočilo na uloženú pozíciu, neprepíš ju začiatkom filmu.
        guard didResume || startAt <= 5 else { return }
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
        // Dotyky nesmie zachytávať video, ale SwiftUI vrstva nad ním (ukázanie ovládania).
        v.isUserInteractionEnabled = false
        controller.player.drawable = v
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

/// Veľkosť textových titulkov. Hodnota je delič výšky obrazu vo VLC (menšie číslo = väčšie písmo).
enum SubtitleSize: Int, CaseIterable, Identifiable {
    case small = 18, medium = 14, large = 10, extraLarge = 8

    static let key = "subtitleSize"
    /// 10 je pôvodná veľkosť VLCKit.
    static let standard = SubtitleSize.large

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .small: return "Malé"
        case .medium: return "Stredné"
        case .large: return "Veľké"
        case .extraLarge: return "Veľmi veľké"
        }
    }

    func stepped(by delta: Int) -> SubtitleSize {
        let all = Self.allCases
        let i = (all.firstIndex(of: self) ?? 0) + delta
        return all[min(max(0, i), all.count - 1)]
    }
}
