import SwiftUI
import SafariServices

enum Fmt {
    // NumberFormatter oluşturmak pahalı; listelerde her satırda yeniden yaratmamak için önbellek.
    private static var moneyFormatters: [String: NumberFormatter] = [:]
    private static let moneyLock = NSLock()

    static func money(_ v: Double?, currency: String? = "USD") -> String {
        guard let v else { return "—" }
        let code = (currency ?? "USD").uppercased()
        let whole = v == v.rounded()
        let key = AppLanguage.current.rawValue + code + (whole ? "0" : "2")
        moneyLock.lock()
        defer { moneyLock.unlock() }
        let f: NumberFormatter
        if let cached = moneyFormatters[key] {
            f = cached
        } else {
            f = NumberFormatter()
            f.numberStyle = .currency
            f.locale = AppLanguage.current.locale
            f.currencyCode = code
            f.maximumFractionDigits = whole ? 0 : 2
            moneyFormatters[key] = f
        }
        return f.string(from: NSNumber(value: v)) ?? "$\(v)"
    }

    static func number(_ v: Double?, digits: Int = 0) -> String {
        guard let v else { return "—" }
        return v.formatted(.number.precision(.fractionLength(digits)).locale(AppLanguage.current.locale))
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        return d.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: AppLanguage.current.locale))
    }

    static func relative(_ d: Date?) -> String {
        guard let d else { return "" }
        return d.formatted(.relative(presentation: .named).locale(AppLanguage.current.locale))
    }

    static func bytes(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    static func stateLabel(_ s: String) -> String {
        switch s {
        case "new": return L("Yeni")
        case "triaged": return L("Triaged")
        case "needs-more-info": return L("Bilgi istendi")
        case "resolved": return L("Çözüldü")
        case "informative": return L("Informative")
        case "not-applicable": return L("N/A")
        case "duplicate": return L("Duplicate")
        case "spam": return L("Spam")
        case "retesting": return L("Retest")
        case "pending-program-review": return L("İncelemede")
        default: return s.capitalized
        }
    }
}

struct SeverityBadge: View {
    let rating: String?

    static func color(_ r: String?) -> Color {
        switch r?.lowercased() {
        case "critical": return .purple
        case "high": return .red
        case "medium": return .orange
        case "low": return .yellow
        case "none": return .gray
        default: return .secondary
        }
    }

    var body: some View {
        if let rating {
            Text(rating.uppercased())
                .font(.caption2.weight(.bold))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Self.color(rating).opacity(0.18), in: Capsule())
                .foregroundStyle(Self.color(rating))
        }
    }
}

struct Chip: View {
    let text: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.caption2.weight(.medium))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(.quaternary, in: Capsule())
    }
}

struct FilterChip: View {
    let title: String
    let selected: Bool
    var color: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? AnyShapeStyle(color.opacity(0.22)) : AnyShapeStyle(.fill.tertiary), in: Capsule())
                .foregroundStyle(selected ? color : .primary)
                .overlay(Capsule().strokeBorder(selected ? color.opacity(0.6) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        // Safari penceresi SwiftUI .tint'ini almaz; rengi elle ver.
        vc.preferredControlTintColor = UIKitTint.current
        vc.preferredBarTintColor = UIColor(hex: 0x1C1F35)
        return vc
    }
    func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}

/// UIKit parçaları (Safari penceresi, aşağı çekip yenileme, uyarılar) SwiftUI'nin .tint'ini görmez.
/// Seçili vurgu rengini bunlara da uygular.
enum UIKitTint {
    static var current: UIColor {
        let raw = UserDefaults.standard.string(forKey: SettingsKey.accent) ?? AccentChoice.h1.rawValue
        return UIColor((AccentChoice(rawValue: raw) ?? .h1).color)
    }

    static func apply() {
        let color = current
        UIRefreshControl.appearance().tintColor = color
        UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor = color
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach { $0.tintColor = color }
        }
    }
}

/// Şirket (program) logosu. Logo yoksa harf yerine sade bir bina simgesi gösterir.
struct CompanyLogo: View {
    let url: URL?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(Theme.surface2)
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(.white.opacity(0.08)))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: "building.2")
            .font(.system(size: size * 0.4))
            .foregroundStyle(.secondary)
    }
}
