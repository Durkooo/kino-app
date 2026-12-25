import SwiftUI
import UIKit

/// Stiahnutý obrázok a farba, do ktorej prechádza jeho okolie.
final class Picture: @unchecked Sendable {
    let url: URL
    let image: UIImage
    let tint: StageTint

    init(url: URL, image: UIImage, tint: StageTint) {
        self.url = url
        self.image = image
        self.tint = tint
    }
}

/// Obrázky titulov: najprv z pamäte, potom z disku a až nakoniec z internetu.
@MainActor
final class PictureStore {
    static let shared = PictureStore()

    private enum Answer: Sendable {
        case picture(Picture)
        /// Na adrese žiadny obrázok nie je.
        case missing
        case failed
    }

    private let memory = NSCache<NSString, Picture>()
    private var running: [String: Task<Answer, Never>] = [:]
    private var missing = Set<URL>()
    private let session: URLSession

    init() {
        memory.totalCostLimit = 130_000_000
        let config = URLSessionConfiguration.default
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("pictures")
        config.urlCache = URLCache(memoryCapacity: 4_000_000, diskCapacity: 200_000_000, directory: folder)
        // Obrázok na jednej adrese sa nemení, netreba sa pýtať, či ešte platí.
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 15
        session = URLSession(configuration: config)
    }

    /// Prvý z obrázkov, ktorý sa podarí načítať.
    /// - Parameter height: najviac toľko bodov na výšku; väčší sa zmenší, aby nezaberal pamäť.
    func first(of urls: [URL], height: CGFloat) async -> Picture? {
        for url in urls where !missing.contains(url) {
            if let p = await load(url, height: height) { return p }
            if Task.isCancelled { return nil }
        }
        return nil
    }

    /// Obrázok, ktorý už je v pamäti, takže sa môže ukázať hneď.
    func ready(_ urls: [URL], height: CGFloat) -> Picture? {
        urls.first { !missing.contains($0) }.flatMap { memory.object(forKey: Self.key($0, height)) }
    }

    private static func key(_ url: URL, _ height: CGFloat) -> NSString { "\(Int(height)) \(url.absoluteString)" as NSString }

    private func load(_ url: URL, height: CGFloat) async -> Picture? {
        let key = Self.key(url, height)
        if let p = memory.object(forKey: key) { return p }
        let task: Task<Answer, Never>
        if let t = running[key as String] {
            task = t
        } else {
            let session = session
            task = Task.detached(priority: .userInitiated) { await Self.fetch(url, height: height, session: session) }
            running[key as String] = task
        }
        let answer = await task.value
        running[key as String] = nil
        switch answer {
        case .picture(let p):
            let size = p.image.size, scale = p.image.scale
            memory.setObject(p, forKey: key, cost: Int(size.width * scale * size.height * scale * 4))
            return p
        case .missing:
            missing.insert(url)
            return nil
        case .failed:
            return nil
        }
    }

    private nonisolated static func fetch(_ url: URL, height: CGFloat, session: URLSession) async -> Answer {
        guard let (data, response) = try? await session.data(from: url) else { return .failed }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(code) else { return (400..<500).contains(code) && code != 429 ? .missing : .failed }
        guard let full = UIImage(data: data), full.size.height > 0 else { return .missing }
        let ratio = height / full.size.height
        // Rozbalí sa tu, nie až pri kreslení, inak by posúvanie zatrhlo.
        let image = ratio < 0.9 ? full.preparingThumbnail(of: CGSize(width: full.size.width * ratio, height: height)) : full.preparingForDisplay()
        return .picture(Picture(url: url, image: image ?? full, tint: tint(of: image ?? full)))
    }

    private nonisolated static func tint(of image: UIImage) -> StageTint {
        guard let source = image.cgImage else { return .neutral }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? StageTint(pixels: pixels) : .neutral
    }
}

/// Veľký obrázok titulu. Nový sa cez predchádzajúci plynule prelína.
struct StagePicture: View {
    let title: StageTitle?
    let use: StageTitle.Use
    @Binding var tint: StageTint

    private struct Layer: Identifiable {
        let id = UUID()
        let picture: Picture
        /// Titul iný obrázok nemá.
        let isPoster: Bool
    }

    private struct Key: Equatable {
        let id: String?, credential: String
    }

    @EnvironmentObject private var addons: AddonStore
    @EnvironmentObject private var tmdb: TMDBStore
    @State private var layers: [Layer] = []

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(layers) { l in
                    layer(l, size: geo.size).transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .task(id: Key(id: title?.id, credential: tmdb.credential)) { await load() }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func layer(_ l: Layer, size: CGSize) -> some View {
        if l.isPoster && use == .screen {
            // Plagát je na výšku: rozmazaný vyplní obrazovku, ostrý je vpravo.
            ZStack(alignment: .trailing) {
                image(l.picture, width: size.width, height: size.height)
                    .blur(radius: 60)
                    .overlay(Color.black.opacity(0.35))
                image(l.picture, width: size.height * 0.42, height: size.height * 0.63)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .padding(.trailing, size.width * 0.1)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        } else {
            image(l.picture, width: size.width, height: size.height)
        }
    }

    private func image(_ p: Picture, width: CGFloat, height: CGFloat) -> some View {
        Image(uiImage: p.image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: width, height: height)
            .clipped()
    }

    private func load() async {
        guard let title else {
            layers = []
            tint = .neutral
            return
        }
        let store = StageStore.shared, credential = tmdb.credential, addons = addons
        let entry = store.entry(title)
        if use == .screen, entry.loaded == nil, title.base.wide != nil {
            // Obrázok zo zoznamu sa ukáže hneď, podrobnosti sa zisťujú popri ňom.
            async let more: Void = store.load(title, addons: addons, credential: credential)
            await show(title, title.base)
            await more
        } else {
            await store.load(title, addons: addons, credential: credential)
        }
        if !Task.isCancelled { await show(title, entry.info(title)) }
    }

    private func show(_ title: StageTitle, _ info: StageInfo) async {
        let store = PictureStore.shared, height: CGFloat = use == .screen ? 1080 : 1920
        var isPoster = false
        var picture = await store.first(of: title.pictures(info, for: use), height: height)
        if picture == nil, !Task.isCancelled, let poster = title.poster(info) {
            picture = await store.first(of: [poster], height: height)
            isPoster = true
        }
        guard !Task.isCancelled, layers.isEmpty || layers.last?.picture.url != picture?.url else { return }
        withAnimation(.easeInOut(duration: layers.isEmpty ? 0.3 : 0.6)) {
            // Bez obrázka nesmie ostať ten, čo patrí inému titulu.
            if let picture { layers.append(Layer(picture: picture, isPoster: isPoster)) } else { layers = [] }
            tint = picture?.tint ?? .neutral
        }
        // Predchádzajúci je pod novým, kým sa ten celý neobjaví.
        try? await Task.sleep(nanoseconds: 700_000_000)
        if !Task.isCancelled && layers.count > 1 { layers.removeFirst(layers.count - 1) }
    }
}

/// Obrázok titulu na karte na šírku. Titul, ktorý ho nemá, je na nej plagátom.
struct CardPicture: View {
    let title: StageTitle
    let size: CGSize
    /// Podrobnosti sa zistia hneď, nielen keď je karta zvolená. Pre krátke riadky.
    var asks = false
    /// nil = názov je napísaný inde.
    let name: String?

    private struct Key: Equatable {
        let id: String, wide: String?, credential: String
    }

    @EnvironmentObject private var addons: AddonStore
    @EnvironmentObject private var tmdb: TMDBStore
    @Environment(\.displayScale) private var scale
    @State private var picture: Picture?
    @State private var isPoster = false

    /// V bodoch displeja; zvolená karta je o šestinu väčšia.
    private var height: CGFloat { size.height * 1.2 * scale }

    var body: some View {
        let info = StageStore.shared.entry(title).info(title)
        ZStack {
            Color(red: 0.13, green: 0.13, blue: 0.15)
            // Čo je v pamäti, je na karte hneď.
            if let p = picture ?? PictureStore.shared.ready(title.pictures(info, for: .card), height: height) {
                shown(p).transition(.opacity)
            }
            if !isPoster, let name { label(name) }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .task(id: Key(id: title.id, wide: info.wide, credential: tmdb.credential)) { await load() }
        .onDisappear {
            // V dlhom riadku by si obrázky mimo obrazovky držali pamäť.
            guard !asks else { return }
            picture = nil
            isPoster = false
        }
    }

    @ViewBuilder private func shown(_ p: Picture) -> some View {
        if isPoster {
            ZStack(alignment: .leading) {
                fill(p, size.width, size.height).blur(radius: 24).overlay(Color.black.opacity(0.45))
                fill(p, size.height * 2 / 3, size.height)
                Text(title.title.name)
                    .font(.system(size: size.height * 0.125, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .padding(.leading, size.height * 2 / 3 + 14)
                    .padding(.trailing, 10)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        } else {
            fill(p, size.width, size.height)
        }
    }

    /// Názov dole, aj pod ním nech je miesto na priebeh pozerania.
    private func label(_ name: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            StageShade(tint: StageTint(red: 0, green: 0, blue: 0), edge: .bottom, stops: [(0, 0.8), (0.34, 0.52), (0.74, 0)])
            Text(name)
                .font(.system(size: size.height * 0.143, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, size.width * 0.065)
                .padding(.bottom, size.height * 0.16)
        }
    }

    private func fill(_ p: Picture, _ width: CGFloat, _ height: CGFloat) -> some View {
        Image(uiImage: p.image).resizable().aspectRatio(contentMode: .fill).frame(width: width, height: height).clipped()
    }

    private func load() async {
        let store = PictureStore.shared, entry = StageStore.shared.entry(title)
        if asks && entry.loaded == nil { await StageStore.shared.load(title, addons: addons, credential: tmdb.credential) }
        if Task.isCancelled { return }
        let info = entry.info(title), height = height
        var found = await store.first(of: title.pictures(info, for: .card), height: height)
        var poster = false
        if found == nil, !Task.isCancelled, let url = title.poster(info) {
            found = await store.first(of: [url], height: height)
            poster = true
        }
        guard !Task.isCancelled, let found, found.url != picture?.url else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            picture = found
            isPoster = poster
        }
    }
}

extension StageTint {
    var color: Color { Color(red: red, green: green, blue: blue) }
}

/// Zaliatie obrázka jeho vlastnou farbou, aby bol na ňom text čitateľný.
struct StageShade: View {
    let tint: StageTint
    /// Odkiaľ sa zalieva.
    let edge: Edge
    /// Miesto od okraja (0 až 1) a krytie.
    let stops: [(at: CGFloat, opacity: Double)]

    var body: some View {
        LinearGradient(stops: stops.map { Gradient.Stop(color: tint.color.opacity($0.opacity), location: $0.at) },
                       startPoint: start, endPoint: end)
            .allowsHitTesting(false)
    }

    private var start: UnitPoint {
        switch edge {
        case .top: return .top
        case .bottom: return .bottom
        case .leading: return .leading
        case .trailing: return .trailing
        }
    }

    private var end: UnitPoint {
        switch edge {
        case .top: return .bottom
        case .bottom: return .top
        case .leading: return .trailing
        case .trailing: return .leading
        }
    }
}
