import SwiftUI
import SafariServices

enum Fmt {
    // NumberFormatter oluşturmak pahalı; listelerde her satırda yeniden yaratmamak için önbellek.
    private static var moneyFormatters: [String: NumberFormatter] = [:]

    static func money(_ v: Double?, currency: String? = "USD") -> String {
        guard let v else { return "—" }
        let code = (currency ?? "USD").uppercased()
        let whole = v == v.rounded()
        let key = code + (whole ? "0" : "2")
        let f: NumberFormatter
        if let cached = moneyFormatters[key] {
            f = cached
        } else {
            f = NumberFormatter()
            f.numberStyle = .currency
            f.currencyCode = code
            f.maximumFractionDigits = whole ? 0 : 2
            moneyFormatters[key] = f
        }
        return f.string(from: NSNumber(value: v)) ?? "$\(v)"
    }

    static func number(_ v: Double?, digits: Int = 0) -> String {
        guard let v else { return "—" }
        return v.formatted(.number.precision(.fractionLength(digits)))
    }

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        return d.formatted(date: .abbreviated, time: .omitted)
    }

    static func relative(_ d: Date?) -> String {
        guard let d else { return "" }
        return d.formatted(.relative(presentation: .named))
    }

    static func bytes(_ n: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(n), countStyle: .file)
    }

    static func stateLabel(_ s: String) -> String {
        switch s {
        case "new": return "Yeni"
        case "triaged": return "Triaged"
        case "needs-more-info": return "Bilgi istendi"
        case "resolved": return "Çözüldü"
        case "informative": return "Informative"
        case "not-applicable": return "N/A"
        case "duplicate": return "Duplicate"
        case "spam": return "Spam"
        case "retesting": return "Retest"
        case "pending-program-review": return "İncelemede"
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
