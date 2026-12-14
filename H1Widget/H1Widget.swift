import WidgetKit
import SwiftUI

// MARK: - Timeline

struct ProfileEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct ProfileProvider: TimelineProvider {
    func placeholder(in context: Context) -> ProfileEntry {
        ProfileEntry(date: .now, snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (ProfileEntry) -> Void) {
        let snap = WidgetSnapshot.load() ?? (context.isPreview ? .placeholder : nil)
        completion(ProfileEntry(date: .now, snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ProfileEntry>) -> Void) {
        let entry = ProfileEntry(date: .now, snapshot: WidgetSnapshot.load())
        // App her profil yüklemesinde widget'ı yeniler; bu sadece yedek yenileme.
        completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3600))))
    }
}

// MARK: - Widget

@main
struct H1WidgetBundle: WidgetBundle {
    var body: some Widget {
        ProfileWidget()
    }
}

struct ProfileWidget: Widget {
    let kind = "ProfileWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ProfileProvider()) { entry in
            ProfileWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
        }
        .configurationDisplayName("H1")
        .description(L("Profil özetin, kazancın ve raporların."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

// MARK: - Style

enum WStyle {
    // HackerOne paleti
    static let crimson = Color(red: 0x80 / 255, green: 0x46 / 255, blue: 0xF2 / 255)   // #8046F2 ana mor
    static let violet = Color(red: 0xC4 / 255, green: 0x3B / 255, blue: 0xF6 / 255)    // #C43BF6
    static let bgTop = Color(red: 0x1C / 255, green: 0x1F / 255, blue: 0x35 / 255)     // #1C1F35
    static let bgBottom = Color(red: 0x24 / 255, green: 0x1B / 255, blue: 0x4A / 255)  // mora kayan lacivert

    static func severityColor(_ s: String) -> Color {
        switch s {
        case "critical": return Color(red: 0.62, green: 0.35, blue: 1.0)
        case "high": return Color(red: 1.0, green: 0.27, blue: 0.33)
        case "medium": return Color(red: 1.0, green: 0.62, blue: 0.18)
        case "low": return Color(red: 1.0, green: 0.85, blue: 0.25)
        case "none": return Color(white: 0.6)
        default: return Color(white: 0.4)
        }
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
        default: return s.capitalized
        }
    }
}

struct WidgetBackground: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryRectangular, .accessoryInline, .accessoryCircular:
            AccessoryWidgetBackground()
        default:
            ZStack {
                LinearGradient(colors: [WStyle.bgTop, WStyle.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .fill(WStyle.violet.opacity(0.28))
                    .frame(width: 180)
                    .blur(radius: 60)
                    .offset(x: 70, y: -60)
            }
        }
    }
}

// MARK: - Views

struct ProfileWidgetView: View {
    let entry: ProfileEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let s = entry.snapshot {
            switch family {
            case .systemSmall: SmallView(s: s)
            case .systemMedium: MediumView(s: s)
            case .systemLarge: LargeView(s: s)
            case .accessoryRectangular: RectangularView(s: s)
            case .accessoryCircular: CircularView(s: s)
            case .accessoryInline:
                Text(LF("H1 · %@ açık · %@", "\(s.open)", "\(WidgetSnapshot.compactMoney(s.totalEarnings))"))
            default: SmallView(s: s)
            }
        } else {
            EmptyStateView()
        }
    }
}

struct EmptyStateView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryInline || family == .accessoryCircular || family == .accessoryRectangular {
            Text(L("H1: app'i aç"))
        } else {
            VStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled").font(.title).foregroundStyle(WStyle.crimson)
                Text(L("Profilini görmek için H1 uygulamasını bir kez aç."))
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
    }
}

struct BrandHeader: View {
    let s: WidgetSnapshot
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.caption.weight(.bold))
                .foregroundStyle(WStyle.crimson)
            Text("@\(s.username)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.9))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

struct SeverityBar: View {
    let s: WidgetSnapshot
    var height: CGFloat = 8

    var body: some View {
        let parts = WidgetSnapshot.severityOrder.compactMap { k -> (String, Int)? in
            let v = s.severity[k] ?? 0
            return v > 0 ? (k, v) : nil
        }
        let total = max(parts.reduce(0) { $0 + $1.1 }, 1)
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(parts, id: \.0) { p in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(WStyle.severityColor(p.0))
                        .frame(width: max(3, (geo.size.width - CGFloat(parts.count - 1) * 2) * CGFloat(p.1) / CGFloat(total)))
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
    }
}

struct Metric: View {
    let value: String
    let label: String
    var color: Color = .white

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
        }
    }
}

struct SmallView: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BrandHeader(s: s)
            Spacer(minLength: 0)
            if let rep = s.reputation {
                Text(rep.formatted(.number.precision(.fractionLength(0)).locale(AppLanguage.current.locale)))
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                Text(L("Reputation")).font(.caption2).foregroundStyle(.white.opacity(0.6))
            } else {
                Text(WidgetSnapshot.compactMoney(s.totalEarnings))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .privacySensitive()
                Text(L("Toplam kazanç")).font(.caption2).foregroundStyle(.white.opacity(0.6))
            }
            Spacer(minLength: 0)
            SeverityBar(s: s, height: 6)
            HStack(spacing: 8) {
                Label("\(s.resolved)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                Label("\(s.open)", systemImage: "clock.fill").foregroundStyle(.orange)
                Spacer(minLength: 0)
            }
            .font(.caption2.weight(.semibold))
            .labelStyle(CompactLabel())
        }
    }
}

struct CompactLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon; configuration.title }
    }
}

struct MediumView: View {
    let s: WidgetSnapshot

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                BrandHeader(s: s)
                Spacer(minLength: 0)
                Text(WidgetSnapshot.compactMoney(s.totalEarnings))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
                    .privacySensitive()
                Text(L("Toplam kazanç")).font(.caption2).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
                SeverityBar(s: s, height: 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Metric(value: "\(s.totalReports)", label: L("Rapor"))
                    Spacer(minLength: 0)
                    Metric(value: "\(s.resolved)", label: L("Çözüldü"), color: .green)
                }
                HStack {
                    Metric(value: "\(s.open)", label: L("Açık"), color: .orange)
                    Spacer(minLength: 0)
                    if let rep = s.reputation {
                        Metric(value: rep.formatted(.number.precision(.fractionLength(0)).locale(AppLanguage.current.locale)), label: L("Rep."))
                    } else {
                        Metric(value: WidgetSnapshot.compactMoney(s.balance), label: L("Bakiye"))
                            .privacySensitive()
                    }
                }
                if let v = s.validRatio {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(L("Geçerli oran")).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                            Spacer()
                            Text(v.formatted(.percent.precision(.fractionLength(0)).locale(AppLanguage.current.locale))).font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                        }
                        ProgressView(value: v).tint(v >= 0.5 ? .green : .orange)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct LargeView: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MediumView(s: s).frame(height: 130)

            VStack(alignment: .leading, spacing: 6) {
                Text(L("ÖNEM DERECESİ")).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                SeverityBar(s: s, height: 8)
                HStack(spacing: 10) {
                    ForEach(["critical", "high", "medium", "low"], id: \.self) { k in
                        HStack(spacing: 3) {
                            Circle().fill(WStyle.severityColor(k)).frame(width: 6, height: 6)
                            Text("\(s.severity[k] ?? 0)").font(.caption2.weight(.semibold)).foregroundStyle(.white)
                            Text(k.prefix(1).uppercased() + k.dropFirst(1).prefix(2)).font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L("SON RAPORLAR")).font(.system(size: 10, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                ForEach(s.recent.prefix(3)) { r in
                    HStack(spacing: 6) {
                        Circle().fill(WStyle.severityColor(r.severity?.lowercased() ?? "")).frame(width: 7, height: 7)
                        Text(r.title).font(.caption).foregroundStyle(.white).lineLimit(1).privacySensitive()
                        Spacer(minLength: 4)
                        Text(WStyle.stateLabel(r.state)).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            Spacer(minLength: 0)
            Text(LF("Güncellendi: %@", "\(s.updatedAt.formatted(.relative(presentation: .named).locale(AppLanguage.current.locale)))"))
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.4))
        }
    }
}

struct RectangularView: View {
    let s: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(LF("H1 · @%@", "\(s.username)")).font(.caption.weight(.bold)).lineLimit(1)
            Text(LF("%@ rapor · %@ açık", "\(s.totalReports)", "\(s.open)")).font(.caption2)
            Text(LF("%@ kazanç", WidgetSnapshot.compactMoney(s.totalEarnings))).font(.caption2).privacySensitive()
        }
    }
}

struct CircularView: View {
    let s: WidgetSnapshot

    var body: some View {
        Gauge(value: s.validRatio ?? 0) {
            Image(systemName: "shield.lefthalf.filled")
        } currentValueLabel: {
            Text("\(s.open)")
        }
        .gaugeStyle(.accessoryCircular)
    }
}
