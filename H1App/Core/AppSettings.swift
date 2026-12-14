import SwiftUI
import LocalAuthentication

enum SettingsKey {
    static let theme = "appearance.theme"
    static let accent = "appearance.accent"
    static let lock = "security.lock"
    static let defaultScope = "feed.defaultScope"
    static let pageSize = "feed.pageSize"
    static let profileUsername = "profile.username"
    static let trHackers = "trHackers"          // eski (v1.5 ve öncesi), yalnızca taşıma için
    static let feedCountry = "feed.country"
    static let sort = "hacktivity.sort"
    static let disclosedOnly = "hacktivity.disclosedOnly"
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return L("Sistem")
        case .light: return L("Açık")
        case .dark: return L("Koyu")
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Uygulamanın renk paleti.
enum Theme {
    static let purple = Color(hex: 0x8046F2)      // ana mor
    static let violet = Color(hex: 0xC43BF6)      // canlı mor / eflatun
    static let indigo = Color(hex: 0x542BEC)      // koyu indigo-mor
    static let navy = Color(hex: 0x1C1F35)        // koyu arka plan

    static let gradient = LinearGradient(colors: [indigo, purple, violet], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Koyu modda HackerOne lacivert tonları, açık modda sistem renkleri.
    static let background = dynamic(dark: 0x1C1F35, light: .systemGroupedBackground)
    static let surface = dynamic(dark: 0x2C2F44, light: .secondarySystemGroupedBackground)
    static let surface2 = dynamic(dark: 0x30344B, light: .tertiarySystemGroupedBackground)
    static let border = dynamic(dark: 0x494C5D, light: .separator)

    private static func dynamic(dark: UInt32, light: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : light })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(uiColor: UIColor(hex: hex)) }
}

extension View {
    /// List/Form arka planını HackerOne lacivertine çevirir.
    func h1Background() -> some View {
        scrollContentBackground(.hidden).background(Theme.background)
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case h1, violet, crimson, blue, green, orange
    var id: String { rawValue }
    var label: String {
        switch self {
        case .h1: return L("HackerOne moru")
        case .violet: return L("Eflatun")
        case .crimson: return L("Kırmızı")
        case .blue: return L("Mavi")
        case .green: return L("Yeşil")
        case .orange: return L("Turuncu")
        }
    }
    var color: Color {
        switch self {
        case .h1: return Theme.purple
        case .violet: return Theme.violet
        case .crimson: return Color(red: 0.91, green: 0.0, blue: 0.29)
        case .blue: return Color(hex: 0x124DDB)
        case .green: return .green
        case .orange: return .orange
        }
    }
}

enum Biometrics {
    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    static var label: String {
        let ctx = LAContext()
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        switch ctx.biometryType {
        case .faceID: return L("Face ID")
        case .touchID: return L("Touch ID")
        default: return L("Cihaz şifresi")
        }
    }

    /// Face ID başarısız olursa cihaz şifresine düşer.
    static func authenticate(reason: String) async -> Bool {
        let ctx = LAContext()
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}
