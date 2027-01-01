import Foundation

/// „Pokojný zvuk“: výbuchy a hlasná hudba sú tichšie, reč ostane tam, kde bola.
enum NightSound {
    static let key = "nightSound"

    /// Zosilnenie pásiem 31 Hz až 16 kHz v dB. Dunenie ide cez steny najviac, zrozumiteľnosť reči je medzi 1 a 4 kHz.
    static let bands: [Float] = [-9, -8, -5, -2, 0, 2, 4, 3, 0, -1]
    /// Ekvalizér VLC zvuk sám stíši o 12 dB, preto je „bez zmeny“ 12. Tri chýbajú, aby zosilnená reč neskresľovala.
    static let preamp = 9.0
}

/// Ako veľmi treba zvuk práve stíšiť. Hlasitosť hlási prehrávač každých 0,4 s, už po predošlej úprave.
struct NightGain: Equatable {
    /// 0 až −14 dB
    private(set) var gain = 0.0
    /// Obvyklá hlasitosť reči v tomto filme (LUFS), zisťuje sa počas prehrávania.
    private(set) var speech = -24.0
    private var heard = 0

    static let deepest = -14.0
    /// Reč kolíše, stišuje sa až to, čo je hlasnejšie o viac.
    private static let margin = 4.0

    /// - Parameter loudness: LUFS za posledných 0,4 s
    mutating func update(loudness: Double) {
        let raw = loudness - gain
        guard raw.isFinite, raw > -55, raw < 20 else {
            // Ticho: nech sa reč po ňom ozve normálne.
            gain = min(0, gain + 1.5)
            return
        }
        heard += 1
        learn(raw)
        let over = raw - speech - Self.margin
        let wanted = over > 0 ? max(Self.deepest, -over * 0.8) : 0
        // Nadol hneď, nahor pomaly, aby hlasitosť medzi výbuchmi nepulzovala.
        gain = wanted < gain ? wanted : min(wanted, gain + 1.2)
    }

    /// Posúva sa k hlasnejšej štvrtine bežných chvíľ. Dlhá akcia ňou skoro nepohne, začiatok filmu sa učí rýchlejšie.
    private mutating func learn(_ raw: Double) {
        let pace = max(1, 8 - Double(heard) / 20)
        let step = raw <= speech ? -0.02 : raw <= speech + 7 ? 0.06 : 0.01
        speech = min(-18, max(-36, speech + step * pace))
    }
}
