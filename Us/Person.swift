import SwiftUI
import CoreLocation

/// Exactly two people use the app. The cases are the design's two colour roles (rosso, midnight);
/// names and pronouns are typed in at setup and learned from the partner at pairing, never assumed.
enum Person: String {
    case partnerA, partnerB   // ponytail: role ids from the design file; never shown to users

    private var isMe: Bool { self == Person.me }
    /// The app writes names to its own defaults; widgets can only read the shared App Group, so check both.
    private func stored(_ key: String) -> String? {
        let k = (isMe ? "my" : "partner") + key
        let v = UserDefaults.standard.string(forKey: k) ?? Store.defaults.string(forKey: k)
        return v?.isEmpty == false ? v : nil
    }

    /// What you call them ("my babygurl"), only on your phone; else their name; else "your person".
    var name: String { (isMe ? nil : stored("Nickname")) ?? stored("Name") ?? (isMe ? "You" : "your person") }

    /// Saves "what you call them" where both the app and the widgets can read it.
    static func setNickname(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        for d in [UserDefaults.standard, Store.defaults] { t.isEmpty ? d.removeObject(forKey: "partnerNickname") : d.set(t, forKey: "partnerNickname") }
    }
    var color: Color { self == .partnerA ? .partnerA : .partnerB }
    var soft: Color { self == .partnerA ? .partnerASoft : .partnerBSoft }
    var ink: Color { self == .partnerA ? .partnerAInk : .partnerBInk }

    /// "she" | "he" | "they", chosen at setup.
    var pronoun: String { stored("Pronouns") ?? "they" }
    var they: String { pronoun }
    var them: String { ["she": "her", "he": "him"][pronoun] ?? "them" }
    var their: String { ["she": "her", "he": "his"][pronoun] ?? "their" }
    var theyre: String { ["she": "she’s", "he": "he’s"][pronoun] ?? "they’re" }
    /// Verb agreement: verb("gets", "get") → "gets" for she/he, "get" for they.
    func verb(_ singular: String, _ plural: String) -> String { pronoun == "they" ? plural : singular }

    var city: CLLocationCoordinate2D {
        self == .partnerA ? .init(latitude: 51.507, longitude: -0.128) : .init(latitude: 40.713, longitude: -74.006)
    }
    var partner: Person { self == .partnerA ? .partnerB : .partnerA }

    // ponytail: colour role guessed from the phone's time zone; the phone that joins a code takes the other role.
    static var me: Person {
        if let raw = UserDefaults.standard.string(forKey: "me"), let p = Person(rawValue: raw) { return p }
        return TimeZone.current.identifier.hasPrefix("Europe/") ? .partnerA : .partnerB
    }
}
