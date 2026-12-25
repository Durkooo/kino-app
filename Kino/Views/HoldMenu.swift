import SwiftUI
import UIKit

/// Jedna možnosť z ponuky, ktorú otvorí podržanie.
struct HoldItem: Identifiable {
    let name: String
    let icon: String
    var isDestructive = false
    let action: () -> Void

    var id: String { name }
}

/// Tlačidlo, ktoré po podržaní ponúkne viac. Na iPhone systémová ponuka, na telke otázka cez celú obrazovku:
/// systémová ponuka sa tam pri kartách s vlastným vzhľadom nemusí ukázať.
struct HoldButton<Content: View>: View {
    /// Názov titulu; na telke je nad možnosťami.
    let name: String
    let menu: [HoldItem]
    let action: () -> Void
    @ViewBuilder let label: Content

    #if os(tvOS)
    @State private var isOpen = false

    var body: some View {
        Button {
            if !RemoteHold.shared.isHeld { action() }
        } label: {
            label.modifier(HoldTarget { isOpen = true })
        }
        .accessibilityAction(named: "Viac možností") { isOpen = true }
        .confirmationDialog(name, isPresented: $isOpen, titleVisibility: .visible) {
            ForEach(menu) { i in
                Button(i.name, role: i.isDestructive ? .destructive : nil) { run(i) }
            }
            Button("Zrušiť", role: .cancel) {}
        }
    }

    /// Kým sa otázka zatvára, nová obrazovka by sa nemusela otvoriť.
    private func run(_ item: HoldItem) {
        Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            item.action()
        }
    }
    #else
    var body: some View {
        Button(action: action) { label }
            .contextMenu {
                ForEach(menu) { i in
                    Button(role: i.isDestructive ? .destructive : nil, action: i.action) { Label(i.name, systemImage: i.icon) }
                }
            }
    }
    #endif
}

/// Titul, ktorý sa podržaním uloží do zoznamu.
struct TitleButton<Content: View>: View {
    let title: PosterTitle
    var onSave: () -> Void = {}
    /// Zoznam, z ktorého titul je; ponúkne sa tiež.
    var onAll: (() -> Void)? = nil
    let action: () -> Void
    @ViewBuilder let label: Content

    @Environment(WatchlistManager.self) private var watchlist
    @EnvironmentObject private var tmdb: TMDBStore
    @EnvironmentObject private var addons: AddonStore

    var body: some View {
        HoldButton(name: title.name, menu: menu, action: action) { label }
    }

    private var menu: [HoldItem] {
        let isSaved = watchlist.marks(for: title).isSaved
        var items = [HoldItem(name: isSaved ? "Odstrániť zo zoznamu" : "Uložiť do zoznamu", icon: isSaved ? "bookmark.slash" : "bookmark") {
            if !isSaved { onSave() }
            Task { await watchlist.set(title, saved: !isSaved, credential: tmdb.credential, addons: addons) }
        }]
        if let onAll { items.append(HoldItem(name: "Celý zoznam", icon: "square.grid.2x2", action: onAll)) }
        return items
    }
}

#if os(tvOS)
/// Podržanie patrí tlačidlu, na ktorom je výber.
private struct HoldTarget: ViewModifier {
    let open: () -> Void
    @Environment(\.isFocused) private var focused
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onChange(of: focused, initial: true) { _, now in
                if now { RemoteHold.shared.aim(id, open) } else { RemoteHold.shared.leave(id) }
            }
            .onDisappear { RemoteHold.shared.leave(id) }
    }
}

/// Podržanie stredného tlačidla ovládača. Tlačidlá SwiftUI ho nehlásia, `onLongPressGesture` sa na nich na telke nespustí.
@MainActor
final class RemoteHold: NSObject, UIGestureRecognizerDelegate {
    static let shared = RemoteHold()

    /// Tlačidlo sa podržalo. Po pustení príde ešte obyčajné stlačenie a to sa má vynechať.
    private(set) var isHeld = false
    private var target: (id: UUID, open: () -> Void)?
    private weak var window: UIWindow?

    func aim(_ id: UUID, _ open: @escaping () -> Void) {
        target = (id, open)
        listen()
    }

    func leave(_ id: UUID) {
        if target?.id == id { target = nil }
    }

    /// Stačí raz pre celú appku; je v okne, aby nezáležalo na tom, ktorá obrazovka je otvorená.
    private func listen() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard window == nil, let found = scenes.compactMap({ $0.keyWindow }).first else { return }
        let hold = UILongPressGestureRecognizer(target: self, action: #selector(changed))
        hold.allowedPressTypes = [NSNumber(value: UIPress.PressType.select.rawValue)]
        // Prst položený na ploche ovládača nie je podržanie.
        hold.allowedTouchTypes = []
        hold.minimumPressDuration = 0.5
        // Obyčajné stlačenie musí všade ostať také, ako bolo.
        hold.cancelsTouchesInView = false
        hold.delaysTouchesEnded = false
        hold.delegate = self
        found.addGestureRecognizer(hold)
        window = found
    }

    @objc private func changed(_ hold: UILongPressGestureRecognizer) {
        switch hold.state {
        case .began:
            guard let target else { return }
            isHeld = true
            target.open()
        case .ended, .cancelled, .failed:
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                isHeld = false
            }
        default:
            break
        }
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive press: UIPress) -> Bool {
        isHeld = false
        return target != nil
    }

    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
#endif
