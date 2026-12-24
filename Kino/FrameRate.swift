import Foundation

/// Počet snímok za sekundu z údajov v súbore.
enum FrameRate {
    private static let standard: [Double] = [23.976, 24, 25, 29.97, 30, 50, 59.94, 60]

    /// Najbližšia bežná hodnota (súbory uvádzajú napr. 23,9762), alebo nil, keď je údaj nezmyselný.
    static func snap(_ fps: Double) -> Double? {
        guard fps.isFinite, let best = standard.min(by: { abs($0 - fps) < abs($1 - fps) }),
              abs(best - fps) / best < 0.01 else { return nil }
        return best
    }
}

#if os(tvOS)
import AVFoundation
import AVKit
import CoreMedia
import UIKit

/// Prepne telku na počet snímok filmu (24, 25…), aby sa obraz pri pomalých záberoch netrhal.
/// Systém to dovolí, len ak je v nastaveniach Apple TV zapnuté prispôsobenie obsahu.
@MainActor
enum DisplayMatcher {
    /// Naposledy vyžiadaná hodnota. Medzi časťami seriálu ostáva, aby telka zbytočne nezhasínala.
    private static var current: Double?

    private static var manager: AVDisplayManager? {
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        // Vlastnosť do okna pridáva až knižnica AVKit (pripája ju project.yml), bez nej by appka spadla.
        guard let window, window.responds(to: NSSelectorFromString("avDisplayManager")) else { return nil }
        return window.avDisplayManager
    }

    static var isEnabled: Bool { manager?.isDisplayCriteriaMatchingEnabled ?? false }

    /// `true` = telka sa začala prepínať a obraz bude chvíľu čierny.
    static func match(_ fps: Double) async -> Bool {
        guard fps != current, let manager, manager.isDisplayCriteriaMatchingEnabled,
              let format = standardRange else { return false }
        current = fps
        manager.preferredDisplayCriteria = AVDisplayCriteria(refreshRate: Float(fps), formatDescription: format)
        // Prepínanie sa nezačne hneď, a ak už telka túto frekvenciu má, nezačne sa vôbec.
        for _ in 0..<15 {
            if manager.isDisplayModeSwitchInProgress { return true }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        return false
    }

    /// Počká, kým sa telka prepne (najviac 8 sekúnd), a ešte chvíľu, kým znovu ukáže obraz.
    static func waitUntilReady() async {
        for _ in 0..<80 where manager?.isDisplayModeSwitchInProgress == true {
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        try? await Task.sleep(nanoseconds: 1_000_000_000)
    }

    /// Po zavretí prehrávača sa telka vráti do bežného režimu.
    static func reset() {
        guard current != nil else { return }
        current = nil
        manager?.preferredDisplayCriteria = nil
    }

    /// Obyčajné farby (BT.709): prehrávač HDR nevysiela, telka sa má prepnúť len na počet snímok.
    private static var standardRange: CMFormatDescription? {
        let colors: [CFString: Any] = [
            kCMFormatDescriptionExtension_ColorPrimaries: kCMFormatDescriptionColorPrimaries_ITU_R_709_2,
            kCMFormatDescriptionExtension_TransferFunction: kCMFormatDescriptionTransferFunction_ITU_R_709_2,
            kCMFormatDescriptionExtension_YCbCrMatrix: kCMFormatDescriptionYCbCrMatrix_ITU_R_709_2,
        ]
        var format: CMFormatDescription?
        CMVideoFormatDescriptionCreate(allocator: kCFAllocatorDefault, codecType: kCMVideoCodecType_H264,
                                       width: 1920, height: 1080, extensions: colors as CFDictionary,
                                       formatDescriptionOut: &format)
        return format
    }
}
#endif
