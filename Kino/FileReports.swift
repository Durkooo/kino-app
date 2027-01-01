import Foundation

/// Prečo sa súbor pri titule už nemá ponúkať.
enum FileReason: String, CaseIterable, Identifiable {
    case otherTitle = "title", sound, subtitles

    var id: String { rawValue }

    func label(isSeries: Bool) -> String {
        switch self {
        case .otherTitle: return isSeries ? "Iný seriál alebo časť" : "Iný film"
        case .sound: return "Zlý zvuk"
        case .subtitles: return "Zlé titulky"
        }
    }
}

/// Súbory nahlásené pri jednom filme alebo časti. Pri inom titule môže byť ten istý súbor správny.
struct ReportedFiles: Equatable {
    var video = ""
    private var reasons: [String: FileReason] = [:]

    init() {}

    init(_ list: SyncedList, for video: String) {
        self.video = video
        for m in list.items where m.id.hasPrefix(video + "#") { reasons[m.id] = FileReason(rawValue: m.type) ?? .otherTitle }
    }

    func reason(_ identity: String) -> FileReason? { reasons.isEmpty ? nil : reasons[Self.key(video, identity)] }

    /// „tt0133093#1y2p0ij32e8e7“. Krátke, aby sa ich do iCloudu zmestili stovky.
    static func key(_ video: String, _ identity: String) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in identity.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return "\(video)#\(String(h, radix: 36))"
    }
}
