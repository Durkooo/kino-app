import SwiftUI

// MARK: - Obrazovka prehrávača

struct VLCPlayerView: View {
    let url: URL
    let target: PlaybackTarget
    let lang: StreamLang
    let subtitleAddons: [InstalledAddon]
    /// Titulky, ktoré prišli spolu so zdrojom.
    let ownSubtitles: [SubtitleItem]
    let filename: String?
    let headers: [String: String]
    let startAt: Double
    /// Krátka správa po štarte (napr. ktorý náhradný zdroj hrá).
    let notice: String?
    @ObservedObject var sleep: SleepTimer
    /// Ďalšia časť seriálu, ak existuje.
    let next: NextEpisode?
    /// Ďalší diel filmu, ku ktorému je zdroj.
    let sequel: FilmSequel.Offer?
    /// Ďalšia časť sa sama nepustí, najprv príde otázka „Stále pozeráte?“.
    let asksBeforeNext: Bool
    let onProgress: (Double, Double) -> Void
    let onClosed: () -> Void
    let onNext: () -> Void
    let onSequel: () -> Void
    /// Niekto drží ovládač alebo sa dotkol obrazovky.
    let onTouched: () -> Void
    let onShowSimilar: () -> Void
    /// Prehralo sa do konca; `true` = má sa pustiť ďalšia časť.
    let onEnded: (Bool) -> Void
    /// Zdroj nejde alebo vypadol: pozícia a koľko sekúnd sa z neho prehralo.
    let onFailure: (Double, Double) -> Void
    /// Menší súbor v rovnakom jazyku, ak nejaký je.
    let findSmaller: () async -> RankedStream?
    /// Prejsť naň od tejto pozície.
    let onSmaller: (RankedStream, Double) -> Void
    /// To isté video znova od tejto pozície.
    let onRestart: (Double) -> Void
    /// Súbor je zlý; pozícia, od ktorej má pokračovať iný.
    let onReport: (FileReason, Double) -> Void
    let errorReport: () -> String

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
    @AppStorage(SubtitleSize.key) private var subtitleSize = SubtitleSize.standard
    @AppStorage(SubtitlePlace.key) private var subtitlePlace = SubtitlePlace.normal
    @AppStorage(NightSound.key) private var nightSound = false
    @State private var jumps = JumpBack()

    // Karta na konci (ďalšia časť / podobné filmy).
    @State private var nextCancelled = false
    @State private var similarCard = false
    /// Film sa seká a toto je menší súbor.
    @State private var smallerCard: RankedStream?
    @State private var seeksSmaller = false

    // Krátke „+20 s“ pri dvojitom ťuknutí.
    @State private var skipTotal = 0
    @State private var skipTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VLCVideoSurface(controller: vlc).ignoresSafeArea()
            if let line = vlc.line {
                SubtitleOverlay(text: line, video: vlc.player.videoSize, place: subtitlePlace, size: subtitleSize)
            }

            #if os(tvOS)
            if !controlsVisible && !vlc.failed && endCard == nil { remoteCatcher }
            #else
            touchLayer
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
            if let st = vlc.status {
                VStack {
                    Text(st)
                        .font(.callout.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(.black.opacity(0.65), in: Capsule())
                    Spacer()
                }
                .padding(.top, 24)
            }
            if skipTotal != 0 { skipBadge }
            if controlsVisible { controls }
            if let card = endCard { endCardView(card) }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        #if os(tvOS)
        .defaultFocus($focus, .play)
        .onPlayPauseCommand { vlc.toggle(); showControls() }
        .onExitCommand {
            if panelOpen { closePanel() }
            else if scrubbing { cancelScrub() }
            else if endCard != nil { closeCard() }
            else { dismiss() }
        }
        .background(ArrowPressReader(isActive: { !controlsVisible && endCard == nil }) { dir in
            if !controlsVisible { showControls(focusing: .scrub) }
            scrubMove(dir)
        })
        .onChange(of: endCard?.kind) { _, kind in
            DispatchQueue.main.async {
                if kind != nil { focus = .card } else if !controlsVisible { focus = .surface }
            }
        }
        .onChange(of: controlsVisible) { _, visible in
            if !visible && endCard == nil { DispatchQueue.main.async { focus = .surface } }
        }
        #endif
        .onChange(of: subtitleSize) { _, size in vlc.setSubtitleSize(size) }
        .onChange(of: subtitlePlace) { _, place in
            vlc.setPlace(place)
            #if os(iOS)
            restartIfNeeded()
            #endif
        }
        .onChange(of: nightSound) { _, on in
            vlc.setNight(on)
            vlc.flash(on ? "Pokojný zvuk: tichšie výbuchy, zreteľnejšia reč" : "Pôvodný zvuk")
        }
        .onChange(of: focus) { _, _ in if controlsVisible { scheduleHide() } }
        // Pri dlhšom štarte by sa ovládanie už samo neskrylo.
        .onChange(of: vlc.isPlaying) { _, playing in if playing && controlsVisible { scheduleHide() } }
        .onAppear { start() }
        .onDisappear { finish() }
    }

    private var searchLabel: String {
        switch vlc.onlineState {
        case .idle: return "Nájsť titulky"
        case .searching: return "Hľadám…"
        case .done: return vlc.online.isEmpty ? "Nenašli sa, hľadať znova" : "Hľadať znova"
        }
    }

    // MARK: Karta na konci

    private enum EndCard {
        case next(NextEpisode)
        case smaller(RankedStream)
        case similar

        var kind: Int {
            switch self {
            case .next: return 1
            case .similar: return 2
            case .smaller: return 3
            }
        }
    }

    /// Malá karta v rohu, len keď je ovládanie skryté (v ovládaní je vlastné tlačidlo „Ďalšia časť“).
    private var endCard: EndCard? {
        guard !controlsVisible, !vlc.failed else { return nil }
        if let next, !nextCancelled, sleep.choice != .endOfEpisode, vlc.duration > 60 {
            let left = vlc.duration - vlc.position
            if left <= min(60, vlc.duration * 0.05) { return .next(next) }
        }
        if let smallerCard { return .smaller(smallerCard) }
        return similarCard ? .similar : nil
    }

    private func closeCard() {
        onTouched()
        // Odmietnutý menší súbor nesmie zrušiť aj ďalšiu časť.
        if case .smaller? = endCard { return smallerCard = nil }
        nextCancelled = true
        similarCard = false
    }

    // MARK: Menší súbor

    /// Film sa seká: ponúkni menší súbor. Kto práve neodpovie, tomu karta nezavadzia dlho.
    private func offerSmaller() {
        Task { @MainActor in
            guard let s = await findSmaller() else { return vlc.flash("Film sa seká. Menší súbor v rovnakom jazyku sa nenašiel.") }
            smallerCard = s
            try? await Task.sleep(nanoseconds: 25_000_000_000)
            smallerCard = nil
        }
    }

    /// To isté na požiadanie, už bez otázky.
    private func takeSmaller() {
        guard !seeksSmaller else { return }
        seeksSmaller = true
        vlc.status = "Hľadám menší súbor…"
        Task { @MainActor in
            let s = await findSmaller()
            seeksSmaller = false
            if let s { onSmaller(s, vlc.position) } else { vlc.flash("Menší súbor v rovnakom jazyku sa nenašiel") }
        }
    }

    /// Poloha titulkov zo súboru sa zmení len s novým prehrávačom.
    private func restartIfNeeded() {
        guard vlc.needsRestart else { return }
        vlc.keepTracks()
        onRestart(vlc.position)
    }

    private func report(_ reason: FileReason) {
        // Za titulky z internetu súbor nemôže.
        if reason == .subtitles, vlc.nextOnline() { return }
        onReport(reason, vlc.position)
    }

    /// Pri filme sa karta po chvíli sama skryje, nech nezavadzia v závere.
    private func showSimilarCard() {
        similarCard = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            similarCard = false
        }
    }

    private func endCardView(_ card: EndCard) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            switch card {
            case .next(let n):
                Text("Ďalšia časť · S\(n.season)E\(n.episode)").font(.headline)
                if !asksBeforeNext {
                    Text("Spustí sa po skončení tejto časti").font(.callout).foregroundStyle(.white.opacity(0.75))
                }
                HStack(spacing: 14) {
                    cardButton("Pustiť hneď", icon: "play.fill", id: .card) { onNext() }
                    cardButton("Zrušiť", id: .cardClose) { closeCard() }
                }
            case .smaller(let s):
                Text("Film sa seká").font(.headline)
                Text("Pripojenie naň práve nestačí. Menší súbor bude pokračovať od tohto miesta:\n"
                     + [s.lang.badge, s.details, s.addonName].compactMap { $0 }.joined(separator: " · "))
                    .font(.callout).foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: Metrics.cardText, alignment: .leading)
                HStack(spacing: 14) {
                    cardButton("Prepnúť", icon: "arrow.down.circle", id: .card) { onSmaller(s, vlc.position) }
                    cardButton("Nechať tento", id: .cardClose) { closeCard() }
                }
            case .similar:
                if let sequel {
                    Text("Ďalší diel · \(sequel.target.title)").font(.headline).lineLimit(2).frame(maxWidth: Metrics.cardText, alignment: .leading)
                    Text(sequel.details).font(.callout).foregroundStyle(.white.opacity(0.75))
                } else {
                    Text("Čo si pustiť ďalej?").font(.headline)
                }
                HStack(spacing: 14) {
                    if sequel != nil { cardButton("Pustiť hneď", icon: "play.fill", id: .card) { onSequel() } }
                    cardButton("Podobné filmy", icon: "film.stack", id: sequel == nil ? .card : .cardSimilar) {
                        similarCard = false
                        onShowSimilar()
                    }
                    cardButton("Zavrieť", id: .cardClose) { closeCard() }
                }
            }
        }
        .padding(22)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.15)))
        .padding(Metrics.edge)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
    }

    private func cardButton(_ text: String, icon: String? = nil, id: PlayerFocus,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(text)
            }
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(Color.white.opacity(icon == nil ? 0.12 : 0.25), in: Capsule())
        }
        .buttonStyle(FocusRingButtonStyle(cornerRadius: 40))
        .focused($focus, equals: id)
    }

    // MARK: Skok o 10 s bez ovládania

    private var skipBadge: some View {
        Label("\(skipTotal > 0 ? "+" : "−")\(abs(skipTotal)) s",
              systemImage: skipTotal > 0 ? "goforward" : "gobackward")
            .font(.title3.weight(.bold).monospacedDigit())
            .padding(.horizontal, 20).padding(.vertical, 12)
            .background(.black.opacity(0.6), in: Capsule())
            .padding(.horizontal, 60)
            .frame(maxWidth: .infinity, alignment: skipTotal > 0 ? .trailing : .leading)
            .allowsHitTesting(false)
    }

    private func jump(to seconds: Double) {
        jumps.jumped(from: vlc.position, to: seconds)
        vlc.seek(to: seconds)
    }

    private func jump(by delta: Double) { jump(to: max(0, vlc.position + delta)) }

    private func jumpBack(to seconds: Double) {
        jumps.clear()
        vlc.seek(to: seconds)
    }

    private func skip(_ seconds: Int) {
        onTouched()
        jump(by: Double(seconds))
        // Rýchle ťuknutia rovnakým smerom sa sčítavajú, zmena smeru začína odznova.
        skipTotal = (skipTotal > 0) == (seconds > 0) ? skipTotal + seconds : seconds
        skipTask?.cancel()
        skipTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 800_000_000)
            if !Task.isCancelled { skipTotal = 0 }
        }
    }

    #if os(tvOS)
    /// Pri skrytom ovládaní drží fokus neviditeľné tlačidlo: stlačenie alebo pohyb ukáže ovládanie.
    private var remoteCatcher: some View {
        Button { showControls() } label: {
            Color.white.opacity(0.001).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(InvisibleButtonStyle())
        .focused($focus, equals: .surface)
        .onMoveCommand { dir in
            showControls(focusing: dir == .left || dir == .right ? .scrub : .play)
        }
        .ignoresSafeArea()
    }
    #else
    /// Ťuknutie ukáže/skryje ovládanie, dvojité ťuknutie vľavo/vpravo skočí o 10 s.
    private var touchLayer: some View {
        GeometryReader { geo in
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2, coordinateSpace: .local) { point in
                    skip(point.x < geo.size.width / 2 ? -10 : 10)
                }
                .onTapGesture { toggleControls() }
        }
        .ignoresSafeArea()
    }
    #endif

    // MARK: Ovládanie

    private var scrim: some View {
        LinearGradient(colors: [.black.opacity(0.65), .clear, .black.opacity(0.85)],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }

    @ViewBuilder private func trackButtons(_ tracks: [VLCController.Track], current: Int32?,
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
                    Text(target.fullTitle).font(.title2.bold()).lineLimit(1)
                    Spacer(minLength: 40)
                    endTime.font(.title3)
                }
                Spacer()
                progressBar
                if !panelOpen {
                    HStack(spacing: 18) {
                        ctl("backward.end.fill", .restart, text: "Od začiatku") { jump(to: 0) }
                        ctl("gobackward.10", .back) { jump(by: -10) }
                        ctl(vlc.isPlaying ? "pause.fill" : "play.fill", .play) { vlc.toggle() }
                        ctl("goforward.10", .fwd) { jump(by: 10) }
                        if next != nil {
                            ctl("forward.end.fill", .next, text: "Ďalšia časť") { onNext() }
                        }
                        if let back = jumps.offer() {
                            ctl("arrow.uturn.backward", .jumpBack, text: "Späť na \(format(back))") {
                                jumpBack(to: back)
                                focus = .play
                            }
                        }
                        Spacer()
                        ctl("slider.horizontal.3", .openPanel, text: "Zvuk, titulky, časovač") { openPanel() }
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
                panelRow("Pokojný zvuk v noci", selected: nightSound, icon: "moon", id: .night) { nightSound.toggle() }
                panelHeader("Titulky", "captions.bubble")
                ForEach(vlc.fileSubtitles) { t in
                    panelRow(t.id < 0 ? "Vypnuté" : t.name, selected: vlc.isActive(t), id: .subTrack(t.id)) {
                        vlc.choose(track: t.id)
                    }
                }
                panelHeader("Titulky z internetu", "globe")
                ForEach(vlc.online) { o in
                    panelRow(o.label, selected: vlc.isActive(o), id: .onlineSub(o.id)) { vlc.choose(online: o) }
                }
                // Riadok ostáva stále, aby pod ovládačom nezmizol vybraný prvok.
                panelRow(searchLabel, icon: "magnifyingglass", id: .findSubs) { vlc.searchOnline() }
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
                panelHeader("Veľkosť titulkov", "textformat.size")
                HStack(spacing: 12) {
                    Button { subtitleSize = subtitleSize.stepped(by: -1); scheduleHide() } label: {
                        Text("A").font(.callout.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .sizeMinus)
                    .accessibilityLabel("Menšie titulky")
                    Text(subtitleSize.label)
                        .font(.callout.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 150)
                    Button { subtitleSize = subtitleSize.stepped(by: 1); scheduleHide() } label: {
                        Text("A").font(.title2.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .sizePlus)
                    .accessibilityLabel("Väčšie titulky")
                }
                panelHeader("Poloha titulkov", "arrow.up.and.down")
                HStack(spacing: 12) {
                    Button { subtitlePlace = subtitlePlace.stepped(by: -1); scheduleHide() } label: {
                        Image(systemName: "chevron.down").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .placeDown)
                    .accessibilityLabel("Titulky nižšie")
                    Text(subtitlePlace.label)
                        .font(.callout.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: 150)
                    Button { subtitlePlace = subtitlePlace.stepped(by: 1); scheduleHide() } label: {
                        Image(systemName: "chevron.up").font(.title3.weight(.bold)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PanelRowStyle())
                    .focused($focus, equals: .placeUp)
                    .accessibilityLabel("Titulky vyššie")
                }
                if vlc.needsRestart {
                    Text("Poloha sa zmení po zavretí ponuky.")
                        .font(.caption).foregroundStyle(.white.opacity(0.7)).padding(.leading, 6)
                }
                panelHeader("Časovač spánku" + (sleep.remaining().map { " · \($0)" } ?? ""), "moon.zzz")
                panelRow("Vypnutý", selected: sleep.choice == nil, id: .sleep(nil)) { sleep.set(nil) }
                ForEach(SleepTimer.options(series: target.type == "series"), id: \.self) { c in
                    panelRow(c.label, selected: sleep.choice == c, id: .sleep(c)) { sleep.set(c) }
                }
                panelHeader("Súbor", "film")
                panelRow(seeksSmaller ? "Hľadám…" : "Seká sa, nájsť menší", icon: "arrow.down.circle", id: .smaller) { takeSmaller() }
                ForEach(FileReason.allCases) { r in
                    panelRow("Nahlásiť: " + r.label(isSeries: target.type == "series").lowercased(), icon: "flag", id: .reason(r)) { report(r) }
                }
                panelRow("Od začiatku", icon: "backward.end.fill", id: .panelRestart) {
                    jump(to: 0)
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
        restartIfNeeded()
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
            roundItem("backward.end.fill", "Od začiatku") { jump(to: 0) }
            roundItem("gobackward.10", "−10 s") { jump(by: -10) }
            roundItem(vlc.isPlaying ? "pause.fill" : "play.fill", vlc.isPlaying ? "Pauza" : "Prehrať", big: true) { vlc.toggle() }
            roundItem("goforward.10", "+10 s") { jump(by: 10) }
        }
    }

    private var sleepMenu: some View {
        Menu {
            Section("Časovač spánku") {
                sleepOption("Vypnutý", nil)
                ForEach(SleepTimer.options(series: target.type == "series"), id: \.self) { sleepOption($0.label, $0) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: sleep.choice == nil ? "moon.zzz" : "moon.zzz.fill").font(.title3)
                if let left = sleep.remaining() { Text(left).font(.footnote.monospacedDigit().weight(.semibold)) }
            }
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background(.black.opacity(0.5), in: Capsule())
        }
        .accessibilityLabel("Časovač spánku")
    }

    /// Keď je so súborom niečo zle.
    private var fileMenu: some View {
        Menu {
            Button { takeSmaller() } label: { Label("Seká sa, nájsť menší súbor", systemImage: "arrow.down.circle") }
                .disabled(seeksSmaller)
            Menu {
                ForEach(FileReason.allCases) { r in
                    Button(r.label(isSeries: target.type == "series")) { report(r) }
                }
            } label: { Label("Nahlásiť zlý súbor", systemImage: "flag") }
            Button {
                UIPasteboard.general.string = errorReport()
                vlc.flash("Správa o chybe je skopírovaná")
            } label: { Label("Skopírovať správu o chybe", systemImage: "doc.on.doc") }
        } label: {
            Image(systemName: "ellipsis")
                .font(.title3)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.5), in: Circle())
        }
        .accessibilityLabel("Problém so súborom")
    }

    private func sleepOption(_ text: String, _ choice: SleepTimer.Choice?) -> some View {
        Button {
            sleep.set(choice)
            showControls()
        } label: {
            if sleep.choice == choice { Label(text, systemImage: "checkmark") } else { Text(text) }
        }
    }

    private var trackItems: some View {
        HStack(spacing: 12) {
            menuItem(nightSound ? "moon" : "speaker.wave.2", "Zvuk") {
                trackButtons(vlc.audioTracks, current: vlc.currentAudio) { vlc.selectAudio($0) }
                Section("Tichšie výbuchy, zreteľnejšia reč") {
                    Toggle(isOn: $nightSound) { Label("Pokojný zvuk v noci", systemImage: "moon") }
                }
            }
            .disabled(vlc.audioTracks.isEmpty)
            menuItem("captions.bubble", "Titulky") {
                trackButtons(vlc.fileSubtitles, current: vlc.fileSubtitles.first(where: vlc.isActive)?.id) { vlc.choose(track: $0) }
                Section("Z internetu") {
                    ForEach(vlc.online) { o in
                        Button {
                            vlc.choose(online: o)
                            showControls()
                        } label: {
                            if vlc.isActive(o) { Label(o.label, systemImage: "checkmark") } else { Text(o.label) }
                        }
                    }
                    Button { vlc.searchOnline() } label: { Label(searchLabel, systemImage: "magnifyingglass") }
                        .disabled(vlc.onlineState == .searching)
                }
                Menu("Veľkosť") {
                    ForEach(SubtitleSize.allCases) { size in
                        Button {
                            subtitleSize = size
                            showControls()
                        } label: {
                            if size == subtitleSize { Label(size.label, systemImage: "checkmark") } else { Text(size.label) }
                        }
                    }
                }
                Menu("Poloha") {
                    ForEach(SubtitlePlace.allCases.reversed()) { place in
                        Button {
                            subtitlePlace = place
                            showControls()
                        } label: {
                            if place == subtitlePlace { Label(place.label, systemImage: "checkmark") } else { Text(place.label) }
                        }
                    }
                }
            }
            menuItem("timer", String(format: "%+.1f s", vlc.subtitleDelay)) {
                Button("Titulky skôr (−0,5 s)") { vlc.shiftSubtitles(by: -0.5); showControls() }
                Button("Titulky neskôr (+0,5 s)") { vlc.shiftSubtitles(by: 0.5); showControls() }
                Button("Pôvodný čas") { vlc.setSubtitleDelay(0); showControls() }
            }
            if next != nil {
                roundItem("forward.end.fill", "Ďalšia časť") { onNext() }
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
                Text(target.fullTitle).font(.headline).lineLimit(1)
                Spacer()
                sleepMenu
                fileMenu
            }
            Spacer()
            VStack(spacing: 22) {
                VStack(alignment: .trailing, spacing: 2) {
                    if let back = jumps.offer() {
                        Button {
                            jumpBack(to: back)
                            showControls()
                        } label: {
                            Label("Späť na \(format(back))", systemImage: "arrow.uturn.backward")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .padding(.horizontal, 16)
                                .frame(height: 40)
                                .background(.black.opacity(0.5), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    progressBar
                    endTime.font(.footnote)
                }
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

    /// Aj pri pauze sa každú minútu posúva.
    private var endTime: some View {
        TimelineView(.everyMinute) { _ in
            Text(EndTime.text(remaining: vlc.duration - (scrubbing ? scrubTarget : vlc.position)) ?? " ")
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
                .fixedSize()
        }
    }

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
            // Počas ťahania sa mení len čas; film skočí až po pustení prsta.
            let shown = scrubbing ? scrubTarget : vlc.position
            Text(format(shown))
                .font(.footnote.monospacedDigit().weight(scrubbing ? .bold : .regular))
            Slider(value: Binding(get: { min(shown, max(vlc.duration, 1)) },
                                  set: { if scrubbing { scrubTarget = $0 } else { jump(to: $0) } }),
                   in: 0...max(vlc.duration, 1)) { editing in
                onTouched()
                if editing {
                    scrubTarget = vlc.position
                    scrubbing = true
                } else {
                    commitScrub()
                }
                scheduleHide()
            }
            .tint(.white)
            Text("−" + format(max(0, vlc.duration - shown)))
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
        jump(to: scrubTarget)
        scrubbing = false
        stepCount = 0
    }

    private func cancelScrub() {
        commitTask?.cancel()
        scrubbing = false
        stepCount = 0
    }

    private func format(_ seconds: Double) -> String { VLCController.clock(seconds) }

    // MARK: Životný cyklus

    private func start() {
        vlc.onProgress = { pos, dur in
            Task { @MainActor in onProgress(pos, dur) }
        }
        vlc.streamLang = lang
        vlc.onNearEnd = { if target.type == "movie" { showSimilarCard() } }
        vlc.onPlayingTick = { checkSleep() }
        vlc.onStutter = { offerSmaller() }
        vlc.onEnded = { onEnded(!nextCancelled) }
        vlc.onFailure = { pos, played in onFailure(pos, played) }
        vlc.choiceKey = "subtitleChoice.\(target.videoId)"
        vlc.delayKey = "subtitleDelay.\(target.videoId)"
        let saved = UserDefaults.standard.double(forKey: vlc.delayKey ?? "")
        if saved != 0 { vlc.subtitleDelay = saved }
        let t = target, u = url, f = filename, h = headers, own = ownSubtitles, a = subtitleAddons
        vlc.findSubtitles = {
            await SubtitleService.find(type: t.type, id: t.videoId, url: u, filename: f, headers: h, own: own, addons: a)
        }
        vlc.load(url: url, startAt: startAt, headers: headers, subtitleSize: subtitleSize, night: nightSound)
        if let notice { Task { @MainActor in vlc.flash(notice) } }
        scheduleHide()
    }

    private func checkSleep() {
        switch sleep.check() {
        case .warning:
            vlc.flash("Časovač: o minútu sa prehrávanie zastaví")
        case .stop:
            vlc.pause()
            vlc.flash("Časovač zastavil prehrávanie")
            showControls()
            Task { @MainActor in
                // Nech môže zariadenie zaspať (VLCKit pri prehrávaní drží obrazovku zapnutú).
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if !vlc.isPlaying { UIApplication.shared.isIdleTimerDisabled = false }
            }
        case nil:
            break
        }
    }

    private func finish() {
        hideTask?.cancel()
        skipTask?.cancel()
        vlc.stop()
        Task { @MainActor in
            // Počas prehrávania drží obrazovku zapnutú VLCKit; po zavretí to treba určite zrušiť.
            UIApplication.shared.isIdleTimerDisabled = false
            onClosed()
        }
    }

    private func showControls(focusing id: PlayerFocus = .play) {
        onTouched()
        if !controlsVisible {
            controlsVisible = true
            DispatchQueue.main.async { focus = id }
        }
        scheduleHide()
    }

    private func toggleControls() {
        onTouched()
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
    case surface, card, cardSimilar, cardClose
    case close, restart, back, play, fwd, next, jumpBack, scrub, openPanel
    case delayMinus, delayPlus, sizeMinus, sizePlus, placeDown, placeUp, night, panelRestart
    case audioTrack(Int32), subTrack(Int32), onlineSub(String), findSubs
    case sleep(SleepTimer.Choice?)
    case smaller, reason(FileReason)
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

#if os(tvOS)
/// Bez zvýraznenia; slúži len na zachytenie ovládača pri skrytom ovládaní.
struct InvisibleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Skutočné stlačenie ◀ ▶ na ovládači. `onMoveCommand` ho nerozozná od prejdenia prstom po ploche,
/// a náhodný dotyk nemá pretáčať film.
struct ArrowPressReader: UIViewRepresentable {
    let isActive: () -> Bool
    let onPress: (MoveCommandDirection) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.onWindow = { [weak c = context.coordinator] in c?.attach(to: $0) }
        return v
    }

    func updateUIView(_ uiView: Probe, context: Context) {
        context.coordinator.isActive = isActive
        context.coordinator.onPress = onPress
    }

    static func dismantleUIView(_ uiView: Probe, coordinator: Coordinator) { coordinator.attach(to: nil) }

    final class Probe: UIView {
        var onWindow: ((UIWindow?) -> Void)?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            onWindow?(window)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isActive: () -> Bool = { false }
        var onPress: (MoveCommandDirection) -> Void = { _ in }
        private var recognizers: [UIGestureRecognizer] = []

        func attach(to window: UIWindow?) {
            recognizers.forEach { $0.view?.removeGestureRecognizer($0) }
            recognizers = []
            guard let window else { return }
            for (type, action) in [(UIPress.PressType.leftArrow, #selector(left)), (.rightArrow, #selector(right))] {
                let r = UITapGestureRecognizer(target: self, action: action)
                r.allowedPressTypes = [NSNumber(value: type.rawValue)]
                r.cancelsTouchesInView = false
                r.delegate = self
                window.addGestureRecognizer(r)
                recognizers.append(r)
            }
        }

        @objc private func left() { onPress(.left) }
        @objc private func right() { onPress(.right) }

        // Pri viditeľnom ovládaní šípky len presúvajú fokus.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool { isActive() }
        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
#endif
