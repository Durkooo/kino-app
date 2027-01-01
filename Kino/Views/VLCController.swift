import SwiftUI
import VLCKitSPM

// MARK: - Ovládač VLC prehrávača

final class VLCController: NSObject, ObservableObject, VLCMediaPlayerDelegate {
    struct Track: Identifiable {
        let id: Int32
        let name: String
    }

    let player: VLCMediaPlayer
    /// Posun titulkov zo súboru, s ktorým prehrávač vznikol. Inak ako novým prehrávačom sa nezmení.
    private let margin: Double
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
    var findSubtitles: (() async -> [OnlineSubtitle])?
    private var subtitleSearch: Task<[OnlineSubtitle], Never>?
    enum OnlineState { case idle, searching, done }
    @Published private(set) var onlineState = OnlineState.idle
    @Published private(set) var online: [OnlineSubtitle] = []
    /// Titulky z internetu, ktoré sú už pridané v prehrávači (id → stopa).
    @Published private var onlineTracks: [String: Int32] = [:]
    private var addingSubtitles = false
    /// Titulky z internetu, ktoré kreslí Kino samo, lebo VLC ich dá len na jedno miesto v obraze.
    private var drawn: (id: String, cues: SubtitleCues)?
    /// Čo z nich má byť práve na obrazovke.
    @Published private(set) var line: String?
    private var loadedCues: [String: SubtitleCues] = [:]
    private var place = SubtitlePlace.saved
    private var clock = PlaybackClock()
    private var lineTimer: Timer?
    private var night: NightGain?
    /// Stopy, ktoré mali ostať po znovuspustení toho istého videa.
    private static var kept: (video: String, audio: Int32, sub: Int32)?
    var delayKey: String?
    /// Titulky z internetu, ktoré si používateľ pri tomto videu vybral sám.
    var choiceKey: String?
    private var policyApplied = false

    var onProgress: ((Double, Double) -> Void)?
    /// Pozícia ≥ 95 % (záverečné titulky). Spustí sa najviac raz.
    var onNearEnd: (() -> Void)?
    /// Každú polsekundu, kým sa prehráva.
    var onPlayingTick: (() -> Void)?
    /// Prehralo sa až do konca. Spustí sa najviac raz.
    var onEnded: (() -> Void)?
    /// Film sa seká, pomohol by menší súbor. Spustí sa najviac raz.
    var onStutter: (() -> Void)?
    /// Zdroj nejde alebo vypadol: pozícia, od ktorej treba pokračovať, a koľko sekúnd sa z neho prehralo.
    var onFailure: ((_ position: Double, _ played: Double) -> Void)?
    #if os(tvOS)
    /// Pri niektorých súboroch sa počet snímok zistí až o chvíľu, preto viac pokusov (po pol sekunde).
    private var displayTries = 10
    #endif
    private var nearEndFired = false
    private var ended = false
    /// Po skoku VLC ešte chvíľu hlási starý čas; dovtedy ukazujeme cieľ, aby bežec neposkakoval.
    private var holdPositionUntil = Date.distantPast
    private var startAt: Double = 0
    private var didResume = false
    private var timer: Timer?
    private var lastReport = Date.distantPast

    // Stráženie zaseknutého streamu. Rátajú sa tiky (0,5 s), nie čas: uspaná appka nesmie vyzerať ako výpadok.
    private var startTicks = 0
    private var stalledTicks = 0
    private var movingTicks = 0
    private var lastTime: Int32 = -1
    private var stutter = StutterWatch()
    private var stutterFired = false
    /// Riadky do správy o chybe.
    private var formatLogged = false

    override init() {
        margin = SubtitlePlace.saved.margin
        // Posun sa udáva v bodoch displeja a film sa pozerá na šírku.
        let screen = MainActor.assumeIsolated { UIScreen.main.nativeBounds.size }
        let height = min(screen.width, screen.height)
        if margin == 0 { player = VLCMediaPlayer() } else { player = VLCMediaPlayer(options: ["--sub-margin=\(Int(height * margin))"]) }
        super.init()
    }

    func load(url: URL, startAt: Double, headers: [String: String] = [:], subtitleSize: SubtitleSize = .standard, night: Bool = false) {
        self.startAt = startAt
        setSubtitleSize(subtitleSize)
        setNight(night)
        if streamLang.wantsSubtitles { subtitleSearch = startSubtitleSearch() }
        let media = VLCMedia(url: url)
        // VLC vie len User-Agent, Referer a cookies (iné hlavičky z `proxyHeaders` nepodporuje).
        for (k, v) in headers {
            switch k.lowercased() {
            case "user-agent": media.addOption(":http-user-agent=\(v)")
            case "referer", "referrer": media.addOption(":http-referrer=\(v)")
            case "cookie":
                for cookie in FastShare.jar(v, for: url) { _ = media.storeCookie(cookie, forHost: url.host ?? "", path: "/") }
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

    func pause() {
        if player.isPlaying { player.pause() }
    }

    func seek(to seconds: Double) {
        var s = max(0, seconds)
        if duration > 0 { s = min(s, duration - 1) }
        player.time = VLCTime(int: Int32(s * 1000))
        position = s
        holdPositionUntil = Date().addingTimeInterval(1.2)
        stutter.interrupted()
        clock.jumped()
    }

    func seek(by delta: Double) { seek(to: position + delta) }

    func selectAudio(_ id: Int32) {
        player.currentAudioTrackIndex = id
        currentAudio = id
        stutter.interrupted()
    }

    func selectSub(_ id: Int32) {
        draw(nil)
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

    private func startSubtitleSearch() -> Task<[OnlineSubtitle], Never> {
        if let running = subtitleSearch { return running }
        let find = findSubtitles
        onlineState = .searching
        let t = Task { @MainActor [weak self] in
            let found = await find?() ?? []
            if !Task.isCancelled {
                self?.online = found
                self?.onlineState = .done
            }
            return found
        }
        subtitleSearch = t
        return t
    }

    /// Stopy priamo zo súboru (bez tých, ktoré sme pridali z internetu).
    var fileSubtitles: [Track] {
        let added = Set(onlineTracks.values)
        return subtitleTracks.filter { !added.contains($0.id) }
    }

    func isActive(_ o: OnlineSubtitle) -> Bool {
        if let drawn { return drawn.id == o.id }
        return onlineTracks[o.id].map { $0 == currentSub } ?? false
    }

    /// Stopa zo súboru, ktorá je zapnutá; „Vypnuté“ nie sú ani vtedy, keď titulky kreslí Kino.
    func isActive(_ t: Track) -> Bool { drawn == nil && t.id == currentSub }

    /// Ručné hľadanie, napr. pri dabovanom filme, kde sa samo nespúšťa.
    @MainActor
    func searchOnline() {
        guard onlineState != .searching else { return }
        subtitleSearch = nil
        let search = startSubtitleSearch()
        Task { @MainActor in
            let n = await search.value.count
            flash(n == 0 ? "Na internete sa titulky nenašli" : "Nájdené titulky: \(n)")
        }
    }

    /// Výber stopy zo súboru alebo vypnutie titulkov.
    func choose(track id: Int32) {
        if let k = choiceKey { UserDefaults.standard.removeObject(forKey: k) }
        selectSub(id)
    }

    /// Výber titulkov z internetu; zapamätá sa pre toto video.
    @MainActor
    func choose(online o: OnlineSubtitle) {
        guard !addingSubtitles else { return flash("Titulky sa ešte načítavajú…") }
        if let k = choiceKey { UserDefaults.standard.set(o.id, forKey: k) }
        // Posun bol nastavený k iným titulkom.
        if subtitleDelay != 0 && !isActive(o) { setSubtitleDelay(0) }
        status = "Načítavam titulky…"
        Task { @MainActor in await use(online: o, "Titulky: \(o.label)") }
    }

    /// Titulky z internetu sú zlé: súbor za ne nemôže, stačí skúsiť ďalšie.
    /// - Returns: `false`, keď žiadne z internetu nebežia
    @MainActor
    func nextOnline() -> Bool {
        guard let i = online.firstIndex(where: isActive) else { return false }
        let rest = online[(i + 1)...] + online[..<i]
        if let o = rest.first(where: { $0.lang == online[i].lang }) ?? rest.first { choose(online: o) } else { flash("Iné titulky sa nenašli") }
        return true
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
        if let kept = Self.kept, kept.video == choiceKey {
            // To isté video len s inou polohou titulkov.
            Self.kept = nil
            if kept.audio != currentAudio { selectAudio(kept.audio) }
            selectSub(kept.sub)
            if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
            return
        }
        var audioLang = streamLang

        // 1) Zvuk: ak je v súbore viac stôp, vyber najlepší jazyk (SK, CZ, EN).
        let candidates = audioTracks.filter { $0.id >= 0 }.compactMap { t -> (Track, StreamLang)? in
            LangDetector.classifyTrack(t.name).map { (t, $0) }
        }
        if let best = candidates.min(by: { $0.1 < $1.1 }) {
            audioLang = best.1
            if best.0.id != currentAudio { selectAudio(best.0.id) }
        }

        // 2) Titulky. Čo si používateľ pri tomto videu vybral naposledy, má prednosť.
        let choice = choiceKey.flatMap { UserDefaults.standard.string(forKey: $0) }
        if !audioLang.wantsSubtitles && choice == nil {
            selectSub(-1)
            return
        }
        if choice == nil, let sk = embeddedSubtitles(.sk) {
            useSubtitles(sk, "Slovenské titulky (zo súboru)")
            return
        }
        selectSub(-1)
        status = "Hľadám slovenské titulky…"
        let found = await startSubtitleSearch().value
        guard timer != nil, !ended else { return }
        // Kým sme hľadali, používateľ si mohol vybrať titulky sám.
        guard player.currentVideoSubTitleIndex < 0, drawn == nil else { status = nil; return }

        if let mine = found.first(where: { $0.id == choice }) {
            await use(online: mine, "Titulky: \(mine.label)")
        } else if !audioLang.wantsSubtitles {
            status = nil
        } else if let sk = embeddedSubtitles(.sk) {
            useSubtitles(sk, "Slovenské titulky (zo súboru)")
        } else if let o = found.first(where: { $0.lang == .sk }) {
            await use(online: o, "Slovenské titulky")
        } else if let cz = embeddedSubtitles(.cz) {
            useSubtitles(cz, "Slovenské titulky sa nenašli, idú české (zo súboru)")
        } else if let o = found.first(where: { $0.lang == .cz }) {
            await use(online: o, "Slovenské titulky sa nenašli, idú české")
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

    /// Pridá titulky do prehrávača (alebo prepne na už pridané) a zistí, ktorá stopa im patrí.
    @MainActor
    private func use(online o: OnlineSubtitle, _ message: String) async {
        if drawsOnline, await drawOnline(o) { return flash(message) }
        if let id = onlineTracks[o.id], subtitleTracks.contains(where: { $0.id == id }) {
            selectSub(id)
            flash(message)
            return
        }
        guard !addingSubtitles else { return }
        addingSubtitles = true
        defer { addingSubtitles = false }

        refreshTracks()
        let before = Set(subtitleTracks.map(\.id))
        _ = player.addPlaybackSlave(o.url, type: .subtitle, enforce: true)
        for _ in 0..<15 {
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard timer != nil, !ended else { return }
            refreshTracks()
            if let new = subtitleTracks.first(where: { $0.id >= 0 && !before.contains($0.id) }) {
                onlineTracks[o.id] = new.id
                draw(nil)
                if currentSub != new.id { selectSub(new.id) }
                if subtitleDelay != 0 { setSubtitleDelay(subtitleDelay) }
                flash(message)
                return
            }
        }
        flash("Titulky „\(o.label)“ sa nepodarilo načítať")
    }

    // MARK: Poloha titulkov

    @MainActor
    func setPlace(_ p: SubtitlePlace) {
        guard p != place else { return }
        place = p
        // Titulok, ktorý už kreslí Kino, sa len posunie.
        if let o = online.first(where: isActive), drawsOnline != (drawn != nil) {
            Task { @MainActor in await use(online: o, "Titulky: \(p.label.lowercased())") }
        }
    }

    /// Prehrávač s posunom by posunul aj titulky z internetu.
    private var drawsOnline: Bool { place != .normal || margin != 0 }

    /// Titulky zo súboru kreslí VLC a ich polohu mení len nový prehrávač.
    var needsRestart: Bool { drawn == nil && place.margin != margin && fileSubtitles.contains { $0.id >= 0 && $0.id == currentSub } }

    /// Po znovuspustení ostane zvuk aj titulky, ako sú.
    func keepTracks() {
        if let choiceKey { Self.kept = (choiceKey, currentAudio, currentSub) }
    }

    @MainActor
    private func drawOnline(_ o: OnlineSubtitle) async -> Bool {
        if loadedCues[o.id] == nil {
            guard !addingSubtitles else { return true }
            addingSubtitles = true
            let found = await SubtitleCues.load(o.url)
            addingSubtitles = false
            loadedCues[o.id] = found
        }
        // Iný formát než SRT a WebVTT prečíta len VLC.
        guard let cues = loadedCues[o.id] else { return false }
        guard timer != nil, !ended else { return true }
        selectSub(-1)
        draw((o.id, cues))
        return true
    }

    private func draw(_ new: (id: String, cues: SubtitleCues)?) {
        drawn = new
        lineTimer?.invalidate()
        lineTimer = nil
        if line != nil { line = nil }
        guard new != nil else { return }
        lineTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.updateLine() }
    }

    private func updateLine() {
        guard let drawn else { return }
        let now = clock.time(Double(player.time.intValue) / 1000, isPlaying: player.isPlaying)
        let text = now.flatMap { drawn.cues.text(at: $0 - subtitleDelay) }
        if text != line { line = text }
    }

    // MARK: Pokojný zvuk

    /// Platí hneď, film sa pri tom nepreruší.
    func setNight(_ on: Bool) {
        guard on != (night != nil) else { return }
        night = on ? NightGain() : nil
        guard on else { return player.equalizer = nil }
        let eq = VLCAudioEqualizer()
        for (band, gain) in zip(eq.bands, NightSound.bands) { band.amplification = gain }
        eq.preAmplification = Float(NightSound.preamp)
        player.equalizer = eq
    }

    func mediaPlayerLoudnessChanged(_ aNotification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.calm() }
    }

    private func calm() {
        guard let old = night, let eq = player.equalizer, let loudness = player.momentaryLoudness?.loudnessValue else { return }
        night?.update(loudness: loudness)
        if let gain = night?.gain, gain != old.gain { eq.preAmplification = Float(NightSound.preamp + gain) }
    }

    @MainActor
    func flash(_ text: String) {
        status = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if status == text { status = nil }
        }
    }

    func stop() {
        subtitleSearch?.cancel()
        draw(nil)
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
            isPlaying = false
            fail()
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
        guard duration > 0, position / duration >= 0.9 else { return fail() }
        ended = true
        buffering = false
        timer?.invalidate()
        position = duration
        report(force: true)
        onEnded?()
    }

    private func fail() {
        guard !ended else { return }
        ended = true
        buffering = false
        timer?.invalidate()
        report(force: true)
        failed = true
        log(didResume ? "video vypadlo pri \(Self.clock(position)), stav \(player.state.rawValue)" : "video sa nespustilo, stav \(player.state.rawValue)")
        onFailure?(didResume ? position : startAt, Double(movingTicks) / 2)
    }

    private func tick() {
        guard !ended else { return }
        if Date() >= holdPositionUntil { position = Double(player.time.intValue) / 1000 }
        if let len = player.media?.length.intValue, len > 0 { duration = Double(len) / 1000 }
        let playing = player.isPlaying
        if playing != isPlaying { isPlaying = playing }
        if playing && audioTracks.isEmpty { refreshTracks() }
        #if os(tvOS)
        if playing && didResume && displayTries > 0 { matchDisplay() }
        #endif
        if duration > 60, position / duration >= 0.95, !nearEndFired {
            nearEndFired = true
            onNearEnd?()
        }
        report(force: false)
        watchForStall(playing: playing)
        if playing && !ended { onPlayingTick?() }
    }

    #if os(tvOS)
    /// Prispôsobí telku počtu snímok filmu. Kým je pri tom čierna, film počká.
    private func matchDisplay() {
        displayTries -= 1
        let tracks = (player.media?.tracksInformation as? [[String: Any]]) ?? []
        guard let video = tracks.first(where: { $0[VLCMediaTracksInformationType] as? String == VLCMediaTracksInformationTypeVideo }),
              let count = (video[VLCMediaTracksInformationFrameRate] as? NSNumber)?.doubleValue,
              let per = (video[VLCMediaTracksInformationFrameRateDenominator] as? NSNumber)?.doubleValue, per > 0,
              let fps = FrameRate.snap(count / per) else { return }
        displayTries = 0
        Task { @MainActor in
            guard await DisplayMatcher.match(fps), timer != nil, !ended else { return }
            let wasPlaying = player.isPlaying
            if wasPlaying { player.pause() }
            await DisplayMatcher.waitUntilReady()
            if wasPlaying && timer != nil && !ended { player.play() }
        }
    }
    #endif

    /// VLC pri mŕtvom serveri často nenahlási chybu, len stojí.
    private func watchForStall(playing: Bool) {
        guard didResume else {
            startTicks += 1
            if startTicks >= 50 { fail() }      // 25 s sa nezačalo prehrávať
            return
        }
        let now = player.time.intValue
        if !playing {
            stutter.interrupted()
        } else if stutter.tick(moving: now != lastTime, buffering: buffering), !stutterFired {
            stutterFired = true
            log("seká sa pri \(Self.clock(position)): \(stutter.summary)")
            onStutter?()
        }
        if now != lastTime {
            lastTime = now
            stalledTicks = 0
            movingTicks += 1
            // Koniec načítavania uprostred filmu VLC nehlási, čas sa však pohne až po ňom.
            if playing { buffering = false }
            if movingTicks == 6 { logFormat() }
        } else if playing {
            stalledTicks += 1
            if stalledTicks >= 60 { fail() }    // 30 s stojí, hoci nie je pauza
        } else {
            stalledTicks = 0
        }
    }

    // MARK: Správa o chybe

    private func log(_ text: String) {
        if Thread.isMainThread { MainActor.assumeIsolated { PlayLog.shared.add(text) } } else { Task { @MainActor in PlayLog.shared.add(text) } }
    }

    /// „hrá po 4 s: h264 1920×1080, zvuk dts 6 kan., a52 2 kan.“
    private func logFormat() {
        guard !formatLogged else { return }
        formatLogged = true
        let tracks = (player.media?.tracksInformation as? [[String: Any]]) ?? []
        func number(_ t: [String: Any], _ key: String) -> Int { (t[key] as? NSNumber)?.intValue ?? 0 }
        func codec(_ t: [String: Any]) -> String {
            let c = UInt32(truncatingIfNeeded: number(t, VLCMediaTracksInformationCodec))
            return String(decoding: [0, 8, 16, 24].map { UInt8(truncatingIfNeeded: c >> $0) }, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func of(_ type: String) -> [[String: Any]] { tracks.filter { $0[VLCMediaTracksInformationType] as? String == type } }
        let video = of(VLCMediaTracksInformationTypeVideo).map { "\(codec($0)) \(number($0, VLCMediaTracksInformationVideoWidth))×\(number($0, VLCMediaTracksInformationVideoHeight))" }
        let audio = of(VLCMediaTracksInformationTypeAudio).prefix(4).map { "\(codec($0)) \(number($0, VLCMediaTracksInformationAudioChannelsNumber)) kan." }
        log("hrá po \(startTicks / 2) s: " + video.joined(separator: ", ") + (audio.isEmpty ? ", bez zvuku" : ", zvuk " + audio.joined(separator: ", "))
            + ", dĺžka \(Self.clock(duration))" + (player.momentaryLoudness == nil ? ", hlasitosť sa nemeria" : ""))
    }

    static func clock(_ seconds: Double) -> String {
        let t = Int(max(0, seconds))
        let h = t / 3600, m = (t % 3600) / 60, s = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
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
