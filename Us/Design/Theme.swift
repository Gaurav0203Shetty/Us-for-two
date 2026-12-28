import SwiftUI

// All design tokens live here. Values from us-handoff/design "Us - All Screens" (Rosso & Midnight).
extension Color {
    static let usBg = Color(light: 0xFAF5EE, dark: 0x10121C)
    static let usSurface = Color(light: 0xFFFFFF, dark: 0x1B1E2B)
    static let usSurface2 = Color(light: 0xF2EBE0, dark: 0x151824)
    static let usFill = Color(light: 0x78465A, dark: 0xFFE1EB, lightAlpha: 0.09, darkAlpha: 0.09)
    static let usFill2 = Color(light: 0x78465A, dark: 0xFFE1EB, lightAlpha: 0.17, darkAlpha: 0.2)
    static let usInk = Color(light: 0x2A1E22, dark: 0xF7EEF0)
    static let usInk2 = Color(light: 0x6F5F65, dark: 0xBDAEB3)
    static let usInk3 = Color(light: 0xA6979C, dark: 0x85777C)
    static let usSep = Color(light: 0x502837, dark: 0xFFE1EB, lightAlpha: 0.16, darkAlpha: 0.15)
    static let usTint = Color(light: 0xA50F18, dark: 0xFF7A72)
    static let usOnTint = Color(light: 0xFFFFFF, dark: 0x2A0A0A)

    static let usLive = Color(light: 0x16894E, dark: 0x45D492)
    static let usDelay = Color(light: 0xB35A00, dark: 0xFFAD5C)
    static let usCancel = Color(light: 0xC92F35, dark: 0xE0484E)
    static let usSched = Color(light: 0x7D7277, dark: 0xA0949A)

    static let modeTram = Color(light: 0xD2432A, dark: 0xD2432A)
    static let modeU = Color(light: 0x2B63CF, dark: 0x2B63CF)
    static let modeS = Color(light: 0x25883F, dark: 0x25883F)
    static let modeBus = Color(light: 0x0D8080, dark: 0x0D8080)
    static let modeRE = Color(light: 0x4A4856, dark: 0x5E5C6C)

    // Per-person colours: PartnerA is rosso, PartnerB is midnight, on both phones.
    static let partnerA = Color(light: 0xC8141E, dark: 0xFF5A55)
    static let partnerASoft = Color(light: 0xFBE2E1, dark: 0x3D1A1C)
    static let partnerAInk = Color(light: 0x9A0F17, dark: 0xFFB3AE)
    static let partnerB = Color(light: 0x2F3E7A, dark: 0x8E9CF0)
    static let partnerBSoft = Color(light: 0xE4E7F4, dark: 0x232A4A)
    static let partnerBInk = Color(light: 0x24306A, dark: 0xC9D0FF)

    /// --blushTall: top-of-screen wash used on Welcome.
    static let blushTall = [Color(light: 0xF5D9D5, dark: 0x2C1618), Color(light: 0xE6E3F0, dark: 0x1A1E38), .usBg]

    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) {
        func ui(_ hex: UInt32, _ a: CGFloat) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: a)
        }
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(dark, darkAlpha) : ui(light, lightAlpha) })
    }
}

enum Radius {
    static let badgeU: CGFloat = 3, field: CGFloat = 12, button: CGFloat = 16, choice: CGFloat = 18
    static let chip: CGFloat = 20, card: CGFloat = 22, widget: CGFloat = 24, sheet: CGFloat = 30
}

extension Font {
    static let heroTime = Font.system(size: 96, weight: .light)
    static let rideHero = Font.system(size: 92, weight: .bold, design: .rounded)
    static let feeling = Font.system(size: 30, design: .serif)
    static let screenTitle = Font.system(size: 32, weight: .bold)
    static let boardMinutes = Font.system(size: 32, weight: .bold, design: .rounded)
}
