import SwiftUI
import AVKit
import VLCKitSPM

/// Jediný prehrávač pre všetky formáty (VLC) = jednotné ovládanie na iPhone aj Apple TV.
struct PlayerRouter: View {
    let stream: StreamItem
    let target: PlaybackTarget
    let lang: StreamLang
    let subtitleAddons: [InstalledAddon]
    let startAt: Double
    let library: LibraryStore
    /// Zavolá sa po výbere filmu v okne po dopozerní (rodič zavrie prehrávač a otvorí detail).
    var onOpenNext: (MetaItem) -> Void = { _ in }

    @State private var showPostWatch = false
    @State private var postWatchShown = false

    var body: some View {
        content
            .sheet(isPresented: $showPostWatch) {
                PostWatchSheet(target: target,
                               onSelect: { meta in
                                   showPostWatch = false
                                   onOpenNext(meta)
                               },
                               onClose: { showPostWatch = false })
                #if os(iOS)
                .presentationDetents([.medium, .large])
                #endif
            }
    }

    /// Koniec filmu (stav `ended` alebo ≥ 95 % = začiatok titulkov). Spustí sa najviac raz a len pri filmoch.
    private func finished() {
        guard target.type == "movie", !postWatchShown else { return }
        postWatchShown = true
        showPostWatch = true
    }

    @ViewBuilder private var content: some View {
        if let s = stream.url, let url = URL(string: s) {
            VLCPlayerView(url: url, target: target, lang: lang, subtitleAddons: subtitleAddons,
                          filename: stream.behaviorHints?.filename,
                          headers: stream.behaviorHints?.proxyHeaders?.request ?? [:],
                          startAt: startAt, library: library, onFinished: { finished() })
        } else {
            Text("Neplatná adresa streamu")
        }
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
    /// Koniec filmu: `state == .ended` alebo pozícia ≥ 95 %. Spustí sa najviac raz.
    var onFinished: (() -> Void)?
    private var finishedFired = false
    private var startAt: Double = 0
    private var didResume = false
    private var timer: Timer?
    private var lastReport = Date.distantPast

    func load(url: URL, startAt: Double, headers: [String: String] = [:]) {
        self.startAt = startAt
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
                if startAt > 5 { player.time = VLCTime(int: Int32(startAt * 1000)) }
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
            fireFinished()
        case .stopped:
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
        if duration > 60, position / duration >= 0.95 { fireFinished() }
        report(force: false)
    }

    private func fireFinished() {
        guard !finishedFired else { return }
        finishedFired = true
        onFinished?()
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
        // Dotyky nesmie zachytávať video, ale SwiftUI vrstva nad ním (ukázanie ovládania).
        v.isUserInteractionEnabled = false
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
    var onFinished: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @StateObject private var vlc = VLCController()
    @State private var controlsVisible = true
    @State private var hideTask: Task<Void, Never>?
    @FocusState private var focus: PlayerFocus?
    @State private var scrubbing = false
    @State private var scrubTarget: Double = 0
    @State private var lastStep = Date.distantPast
    @State private var stepCount = 0
    @State private var commitTask: Task<Void, Never>?
    @State private var panelOpen = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoSurface(controller: vlc).ignoresSafeArea()

            #if !os(tvOS)
            // Dotyk kdekoľvek do obrazu ukáže/skryje ovládanie.
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { toggleControls() }
            #endif

            if vlc.buffering && !vlc.failed {
                VStack {
                    HStack {
                        Spacer()
                        BlinkDot()
                    }
                    Spacer()
                }
                .padding(28)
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
        .defaultFocus($focus, .play)
        .onPlayPauseCommand { vlc.toggle(); showControls() }
        .onExitCommand {
            if panelOpen { closePanel() } else if scrubbing { cancelScrub() } else { dismiss() }
        }
        .onMoveCommand { _ in showControls() }
        .onTapGesture { showControls() }
        #endif
        .onChange(of: focus) { _, _ in if controlsVisible { scheduleHide() } }
        .onAppear { start() }
        .onDisappear { finish() }
    }

    // MARK: Ovládanie

    private var titleText: String {
        [target.name, target.subtitle].compactMap { $0 }.joined(separator: " ")
    }

    private var scrim: some View {
        LinearGradient(colors: [.black.opacity(0.65), .clear, .black.opacity(0.85)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    @ViewBuilder private func trackButtons(_ tracks: [VLCController.Track], current: Int32,
                                           select: @escaping (Int32) -> Void) -> some View {
        ForEach(tracks) { t in
            Button {
                select(t.id)
                showControls()
            } label: {
                if t.id == current { Label(t.name, systemImage: "checkmark") } else { Text(t.name) }
            }
        }
    }

    #if os(tvOS)

    // Apple TV: tenký bežec dole + výsuvný bočný panel (zvuk, titulky, čas titulkov).

    private func pill<L: View>(_ label: L) -> some View {
        label
            .font(.title3.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, 12)
            .background(Color.white.opacity(0.18), in: Capsule())
    }

    private func ctl(_ icon: String, _ id: PlayerFocus, text: String? = nil,
                     action: @escaping () -> Void) -> some View {
        Button {
            action()
            showControls()
        } label: {
            pill(HStack(spacing: 8) {
                Image(systemName: icon)
                if let text { Text(text) }
            })
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
        .focused($focus, equals: id)
    }

    private var controls: some View {
        ZStack(alignment: .trailing) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 18) {
                    Button { goBack() } label: {
                        Image(systemName: "chevron.left")
                            .font(.title2.weight(.bold))
                            .frame(width: 64, height: 64)
                            .background(Color.white.opacity(0.18), in: Circle())
                    }
                    .buttonStyle(FocusRingButtonStyle(cornerRadius: 32))
                    .focused($focus, equals: .close)
                    Text(titleText).font(.title2.bold()).lineLimit(1)
                }
                Spacer()
                progressBar
                if !panelOpen {
                    HStack(spacing: 18) {
                        ctl("backward.end.fill", .restart, text: "Od začiatku") { vlc.seek(to: 0) }
                        ctl("gobackward.10", .back) { vlc.seek(by: -10) }
                        ctl(vlc.isPlaying ? "pause.fill" : "play.fill", .play) { vlc.toggle() }
                        ctl("goforward.10", .fwd) { vlc.seek(by: 10) }
                        Spacer()
                        ctl("slider.horizontal.3", .openPanel, text: "Zvuk a titulky") { openPanel() }
                    }
                    .padding(.top, 20)
                }
            }
            .padding(Metrics.edge)
            .padding(.trailing, panelOpen ? 480 : 0)
            .background(scrim)

            if panelOpen { sidePanel.transition(.move(edge: .trailing)) }
        }
        .animation(.easeOut(duration: 0.2), value: panelOpen)
    }

    private func panelHeader(_ text: String, _ icon: String) -> some View {
        Label(text.uppercased(), systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.top, 18)
            .padding(.leading, 6)
    }

    private func panelRow(_ text: String, selected: Bool = false, icon: String? = nil, id: PlayerFocus,
                          action: @escaping () -> Void) -> some View {
        Button {
            action()
            scheduleHide()
        } label: {
            HStack(spacing: 12) {
                if let icon { Image(systemName: icon) }
                Text(text).font(.callout.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 8)
                if selected { Image(systemName: "checkmark") }
            }
        }
        .buttonStyle(PanelRowStyle())
        .focused($focus, equals: id)
    }

    private var sidePanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                panelHeader("Zvuk", "speaker.wave.2")
                ForEach(vlc.audioTracks.filter { $0.id >= 0 }) { t in
                    panelRow(t.name, selected: t.id == vlc.currentAudio, id: .audioTrack(t.id)) { vlc.selectAudio(t.id) }
                }
                panelHeader("Titulky", "captions.bubble")
                ForEach(vlc.subtitleTracks) { t in
                    panelRow(t.id < 0 ? "Vypnuté" : t.name, selected: t.id == vlc.currentSub, id: .subTrack(t.id)) {
                        vlc.selectSub(t.id)
                    }
                }
                panelHeader("Čas titulkov", "timer")
                HStack(spacing: 12) {
                    Button { vlc.shiftSubtitles(by: -0.5); scheduleHide() } label: {
                        Text("−").font(.title2.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .delayMinus)
                    Text(String(format: "%+.1f s", vlc.subtitleDelay))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .frame(minWidth: 110)
                    Button { vlc.shiftSubtitles(by: 0.5); scheduleHide() } label: {
                        Text("+").font(.title2.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .delayPlus)
                }
                panelRow("Od začiatku", icon: "backward.end.fill", id: .panelRestart) {
                    vlc.seek(to: 0)
                    closePanel()
                }
                .padding(.top, 14)
            }
            .padding(28)
        }
        .frame(width: 480)
        .frame(maxHeight: .infinity)
        .background(Color.black.opacity(0.82))
        .overlay(alignment: .leading) { Rectangle().fill(.white.opacity(0.12)).frame(width: 1) }
        .focusSection()
    }

    private func openPanel() {
        panelOpen = true
        hideTask?.cancel()
        DispatchQueue.main.async {
            focus = vlc.audioTracks.contains { $0.id == vlc.currentAudio && $0.id >= 0 }
                ? .audioTrack(vlc.currentAudio) : .delayPlus
        }
    }

    /// Šípka vľavo hore = jeden krok späť (najprv zavrie panel, potom prehrávač).
    private func goBack() {
        if panelOpen { closePanel() } else { dismiss() }
    }

    private func closePanel() {
        panelOpen = false
        DispatchQueue.main.async { focus = .openPanel }
        scheduleHide()
    }

    #else

    // iPhone: klasické okrúhle tlačidlá s popiskami pod bežcom.

    private func roundItem(_ icon: String, _ text: String, big: Bool = false,
                           action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button {
                action()
                showControls()
            } label: { roundIcon(icon, big: big) }
            Text(text).font(.caption2.weight(big ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 72)
    }

    private func roundIcon(_ icon: String, big: Bool) -> some View {
        Image(systemName: icon)
            .font(big ? .title2 : .title3)
            .foregroundStyle(big ? Color.black : Color.white)
            .frame(width: big ? 64 : 52, height: big ? 64 : 52)
            .background(big ? Color.white : Color.white.opacity(0.16), in: Circle())
            .frame(height: 64)
    }

    private func menuItem<C: View>(_ icon: String, _ text: String, @ViewBuilder content: () -> C) -> some View {
        VStack(spacing: 6) {
            Menu { content() } label: { roundIcon(icon, big: false) }
            Text(text).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(width: 72)
    }

    private var transportItems: some View {
        HStack(spacing: 12) {
            roundItem("backward.end.fill", "Od začiatku") { vlc.seek(to: 0) }
            roundItem("gobackward.10", "−10 s") { vlc.seek(by: -10) }
            roundItem(vlc.isPlaying ? "pause.fill" : "play.fill", vlc.isPlaying ? "Pauza" : "Prehrať", big: true) { vlc.toggle() }
            roundItem("goforward.10", "+10 s") { vlc.seek(by: 10) }
        }
    }

    private var trackItems: some View {
        HStack(spacing: 12) {
            menuItem("speaker.wave.2", "Zvuk") {
                trackButtons(vlc.audioTracks, current: vlc.currentAudio) { vlc.selectAudio($0) }
            }
            .disabled(vlc.audioTracks.isEmpty)
            menuItem("captions.bubble", "Titulky") {
                trackButtons(vlc.subtitleTracks, current: vlc.currentSub) { vlc.selectSub($0) }
            }
            .disabled(vlc.subtitleTracks.isEmpty)
            menuItem("timer", String(format: "%+.1f s", vlc.subtitleDelay)) {
                Button("Titulky skôr (−0,5 s)") { vlc.shiftSubtitles(by: -0.5); showControls() }
                Button("Titulky neskôr (+0,5 s)") { vlc.shiftSubtitles(by: 0.5); showControls() }
                Button("Pôvodný čas") { vlc.setSubtitleDelay(0); showControls() }
            }
        }
    }

    private var controls: some View {
        VStack {
            HStack(spacing: 16) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3.bold())
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.5), in: Circle())
                }
                Text(titleText).font(.headline).lineLimit(1)
                Spacer()
            }
            Spacer()
            VStack(spacing: 22) {
                progressBar
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 28) { transportItems; trackItems }
                    VStack(spacing: 14) { transportItems; trackItems }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(Metrics.edge)
        .background(scrim)
    }

    #endif

    @ViewBuilder private var progressBar: some View {
        #if os(tvOS)
        // Bežec je fokusovateľný: ◀ ▶ posúvajú (čím dlhšie držíš, tým väčší skok), kliknutie hneď preskočí.
        let shown = scrubbing ? scrubTarget : vlc.position
        Button { scrubSelect() } label: {
            HStack(spacing: 16) {
                Text(format(shown))
                    .font(.callout.monospacedDigit().weight(.semibold))
                    .frame(width: 120, alignment: .trailing)
                ProgressView(value: min(shown, max(vlc.duration, 1)), total: max(vlc.duration, 1))
                    .tint(scrubbing ? .yellow : .white)
                Text(format(vlc.duration)).font(.callout.monospacedDigit())
                    .frame(width: 120, alignment: .leading)
            }
            .padding(.horizontal, 24).padding(.vertical, 14)
            .background(Color.white.opacity(focus == .scrub ? 0.28 : 0.12), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
        .focused($focus, equals: .scrub)
        .onMoveCommand { scrubMove($0) }
        #else
        HStack(spacing: 12) {
            Text(format(vlc.position)).font(.footnote.monospacedDigit())
            Slider(value: Binding(get: { vlc.position }, set: { vlc.seek(to: $0); showControls() }),
                   in: 0...max(vlc.duration, 1))
                .tint(.white)
            Text("−" + format(max(0, vlc.duration - vlc.position)))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))
        }
        #endif
    }

    // MARK: Posun bežcom (tvOS)

    #if os(tvOS)
    private func scrubMove(_ dir: MoveCommandDirection) {
        guard dir == .left || dir == .right else { return }
        let now = Date()
        stepCount = now.timeIntervalSince(lastStep) < 0.7 ? stepCount + 1 : 0
        lastStep = now
        let step: Double = stepCount < 3 ? 10 : stepCount < 8 ? 30 : stepCount < 15 ? 60 : 300
        if !scrubbing {
            scrubbing = true
            scrubTarget = vlc.position
        }
        let maxT = max(vlc.duration - 1, 0)
        scrubTarget = min(max(0, scrubTarget + (dir == .right ? step : -step)), maxT)
        commitTask?.cancel()
        commitTask = Task {
            try? await Task.sleep(nanoseconds: 900_000_000)
            if !Task.isCancelled { await MainActor.run { commitScrub() } }
        }
        showControls()
    }

    private func scrubSelect() {
        if scrubbing { commitScrub() } else { vlc.toggle() }
        showControls()
    }

    #endif

    private func commitScrub() {
        commitTask?.cancel()
        guard scrubbing else { return }
        vlc.seek(to: scrubTarget)
        scrubbing = false
        stepCount = 0
    }

    private func cancelScrub() {
        commitTask?.cancel()
        scrubbing = false
        stepCount = 0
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
        vlc.onFinished = { onFinished() }
        vlc.delayKey = "subtitleDelay.\(target.videoId)"
        let saved = UserDefaults.standard.double(forKey: vlc.delayKey ?? "")
        if saved != 0 { vlc.subtitleDelay = saved }
        if lang.wantsSlovakSubtitles {
            let t = target, u = url, f = filename, h = headers, a = subtitleAddons
            vlc.subtitleSearch = Task {
                await SubtitleService.findSlovak(type: t.type, id: t.videoId, url: u, filename: f, headers: h, addons: a)
            }
        }
        vlc.load(url: url, startAt: startAt, headers: headers)
        scheduleHide()
    }

    private func finish() {
        hideTask?.cancel()
        vlc.stop()
        Task { @MainActor in library.flushCloud() }
    }

    private func showControls() {
        if !controlsVisible {
            controlsVisible = true
            DispatchQueue.main.async { focus = .play }
        }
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
            try? await Task.sleep(nanoseconds: 7_000_000_000)
            if Task.isCancelled { return }
            await MainActor.run {
                // Neskrývaj počas prehrávania menu (zvuk/titulky) ani počas posúvania.
                if vlc.isPlaying && !scrubbing && !panelOpen { controlsVisible = false }
            }
        }
    }
}


private enum PlayerFocus: Hashable {
    case close, restart, back, play, fwd, scrub, openPanel, delayMinus, delayPlus, panelRestart
    case audioTrack(Int32), subTrack(Int32)
}

/// Malé nenápadné blikanie namiesto točiaceho sa kolieska.
struct BlinkDot: View {
    @State private var on = false
    var body: some View {
        Circle()
            .fill(Color.white)
            .frame(width: 12, height: 12)
            .opacity(on ? 0.55 : 0.1)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
            }
    }
}
