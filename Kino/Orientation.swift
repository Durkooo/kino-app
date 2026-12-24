#if os(iOS)
import SwiftUI
import UIKit

/// iPhone: prehrávač je vždy na šírku, zvyšok appky sa otáča normálne. iPad sa nemení.
final class OrientationDelegate: NSObject, UIApplicationDelegate {
    static var phoneMask: UIInterfaceOrientationMask = .allButUpsideDown

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .phone ? Self.phoneMask : .all
    }
}

@MainActor
enum PlayerOrientation {
    static func enterPlayer() { apply(mask: .landscape, request: .landscape) }
    static func leavePlayer() { apply(mask: .allButUpsideDown, request: .portrait) }

    private static func apply(mask: UIInterfaceOrientationMask, request: UIInterfaceOrientationMask) {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        OrientationDelegate.phoneMask = mask
        // Až po začatí prechodu medzi obrazovkami, inak systém žiadosť zahodí.
        DispatchQueue.main.async {
            guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
            var top = scene.keyWindow?.rootViewController
            while let vc = top {
                vc.setNeedsUpdateOfSupportedInterfaceOrientations()
                top = vc.presentedViewController
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: request)) { _ in }
        }
    }
}
#endif
