import SwiftUI

/// Zafiyet türüne göre öğrenme: bir tür seç, o türdeki en çok oy almış / en yüksek ödüllü açıklanmış raporları gör.
struct WeaknessLibraryView: View {
    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 10)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(WeaknessType.all) { w in
                    NavigationLink {
                        WeaknessReportsView(weakness: w)
                    } label: {
                        HStack {
                            Text(w.label)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)

            Text(L("Raporların tam metni HackerOne sitesinde; burada API'nin verdiği özet ve bilgiler gösterilir."))
                .font(.caption2).foregroundStyle(.secondary)
                .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .background(Theme.background)
        .navigationTitle(L("Zafiyet kütüphanesi"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WeaknessReportsView: View {
    let weakness: WeaknessType

    enum Order: String, CaseIterable, Identifiable {
        case votes, bounty, newest
        var id: String { rawValue }
        var label: String {
            switch self {
            case .votes: return L("En çok oy")
            case .bounty: return L("En yüksek ödül")
            case .newest: return L("En yeni")
            }
        }
        var sort: String {
            switch self {
            case .votes: return HacktivitySort.votes.rawValue
            case .bounty: return HacktivitySort.bounty.rawValue
            case .newest: return HacktivitySort.disclosed.rawValue
            }
        }
    }

    @State private var order: Order = .votes
    @State private var severity = ""   // "" = hepsi

    private var query: String {
        var parts = [weakness.query, "disclosed:true"]
        if !severity.isEmpty { parts.append("severity_rating:\(severity)") }
        return parts.joined(separator: " AND ")
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker(L("Sıralama"), selection: $order) {
                ForEach(Order.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.bottom, 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(title: L("Hepsi"), selected: severity.isEmpty) { severity = "" }
                    ForEach(["critical", "high", "medium", "low"], id: \.self) { s in
                        FilterChip(title: s.capitalized, selected: severity == s, color: SeverityBadge.color(s)) {
                            severity = severity == s ? "" : s
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 6)

            HacktivityFeed(query: query, sort: order.sort)
                .id(query + "|" + order.rawValue)
        }
        .background(Theme.background)
        .navigationTitle(weakness.label)
        .navigationBarTitleDisplayMode(.inline)
    }
}
