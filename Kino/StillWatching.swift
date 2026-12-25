import Foundation

/// Po troch častiach, ktoré sa pustili samy a nikto sa medzitým ničoho nedotkol, sa pred ďalšou opýta,
/// či ešte niekto pozerá. Seriál tak nehrá celú noc a miesto, kde sa skončilo, sa nestratí.
struct StillWatching: Equatable {
    static let limit = 3

    private var automatic = 0

    var asks: Bool { automatic >= Self.limit }

    /// Ďalšia časť sa pustila sama.
    mutating func continued() { automatic += 1 }

    mutating func touched() { automatic = 0 }
}
