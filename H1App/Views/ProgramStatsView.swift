import SwiftUI

/// Program bazında istatistiklerin: yanıt/triage/ödül süreleri, kabul oranı, kazanç.
/// Tamamen kendi rapor listenden hesaplanır; ek API isteği yapmaz.
struct ProgramStatsView: View {
    let reports: [MyReport]

    enum Sort: String, CaseIterable, Identifiable {
        case reports, acceptance, triage, bounty
        var id: String { rawValue }
        var label: String {
            switch self {
            case .reports: return L("Rapor sayısı")
            case .acceptance: return L("Kabul oranı")
            case .triage: return L("En hızlı triage")
            case .bounty: return L("Kazanç")
            }
        }
    }

    @State private var sort: Sort = .reports
    @State private var stats: [ProgramStats] = []
    @State private var overall: ProgramStats?

    private var sorted: [ProgramStats] {
        switch sort {
        case .reports:
            return stats.sorted { $0.total > $1.total }
        case .acceptance:
            return stats.sorted { ($0.acceptanceRate ?? -1, $0.total) > ($1.acceptanceRate ?? -1, $1.total) }
        case .triage:
            return stats.sorted { ($0.timeToTriage ?? .infinity) < ($1.timeToTriage ?? .infinity) }
        case .bounty:
            return stats.sorted { $0.bountyTotal > $1.bountyTotal }
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if let overall, !reports.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("Genel")).font(.headline)
                            StatsGrid(stats: overall)
                        }
                    }
                }

                Picker(L("Sırala"), selection: $sort) {
                    ForEach(Sort.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)

                if reports.isEmpty {
                    ContentUnavailableView(L("Henüz rapor yok"), systemImage: "chart.bar")
                }

                LazyVStack(spacing: 10) {
                    ForEach(sorted) { p in
                        NavigationLink {
                            ProgramStatsDetailView(stats: p)
                        } label: {
                            ProgramStatsRow(stats: p)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(L("Süreler, raporu gönderdiğin andan itibaren medyan değerlerdir. Yalnızca o bilgiye sahip raporlar hesaba katılır. Kabul oranı: Triaged + Çözüldü / karara bağlanmış raporlar."))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            .padding(16)
        }
        .background(GlowBackground())
        .navigationTitle(L("Program istatistiklerin"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reports.count) {
            // Gruplama bir kez yapılır, her çizimde değil.
            stats = ProgramStats.group(reports)
            overall = ProgramStats(name: L("Genel"), handle: nil, reports: reports)
        }
    }
}

struct ProgramStatsRow: View {
    let stats: ProgramStats
    @Environment(ProgramDirectory.self) private var directory

    var body: some View {
        GlassCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    CompanyLogo(url: directory.logo(handle: stats.handle), size: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(stats.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(LF("%@ rapor · %@ kabul", "\(stats.total)", "\(stats.accepted)"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let rate = stats.acceptanceRate {
                        Text(rate.formatted(.percent.precision(.fractionLength(0))))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(rate >= 0.5 ? .green : (rate >= 0.25 ? .orange : .red))
                    }
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                }
                HStack(spacing: 0) {
                    pill(L("İlk yanıt"), ProgramStats.duration(stats.firstResponse))
                    pill(L("Triage"), ProgramStats.duration(stats.timeToTriage))
                    pill(L("Ödül"), ProgramStats.duration(stats.timeToBounty))
                    pill(L("Kazanç"), stats.bountyTotal > 0 ? WidgetSnapshot.compactMoney(stats.bountyTotal) : "—")
                }
            }
        }
    }

    private func pill(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.footnote.weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatsGrid: View {
    let stats: ProgramStats

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
            MiniStat(value: "\(stats.total)", label: L("Rapor"))
            MiniStat(value: stats.acceptanceRate.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—",
                     label: LF("Kabul oranı (%@/%@)", "\(stats.accepted)", "\(stats.decided)"))
            MiniStat(value: ProgramStats.duration(stats.firstResponse), label: L("İlk yanıt (medyan)"))
            MiniStat(value: ProgramStats.duration(stats.timeToTriage), label: L("Triage süresi (medyan)"))
            MiniStat(value: ProgramStats.duration(stats.timeToBounty), label: L("Ödül süresi (medyan)"))
            MiniStat(value: ProgramStats.duration(stats.timeToResolve), label: L("Çözülme süresi (medyan)"))
            MiniStat(value: Fmt.money(stats.bountyTotal), label: LF("Kazanç (%@ ödül)", "\(stats.bountyCount)"))
            MiniStat(value: "\(stats.duplicates)", label: L("Duplicate"))
        }
    }
}

struct ProgramStatsDetailView: View {
    let stats: ProgramStats

    private var byState: [(String, Int)] {
        Dictionary(grouping: stats.reports, by: \.state)
            .map { ($0.key, $0.value.count) }
            .sorted { $0.1 > $1.1 }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                GlassCard { StatsGrid(stats: stats) }

                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Durumlar")).font(.headline)
                        ForEach(byState, id: \.0) { st in
                            HStack {
                                StateBadge(state: st.0)
                                Spacer()
                                Text("\(st.1)").font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                        }
                        if let last = stats.lastSubmitted {
                            Divider().overlay(.white.opacity(0.08))
                            HStack {
                                Text(L("Son gönderim")).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(Fmt.date(last)).font(.caption.weight(.medium))
                            }
                        }
                    }
                }

                NavigationLink {
                    AllReportsView(reports: stats.reports, title: stats.name)
                } label: {
                    GlassCard(padding: 0) {
                        GlassRow(icon: "doc.text.magnifyingglass", title: LF("Bu programdaki %@ raporun", "\(stats.total)"),
                                 trailing: "chevron.right")
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(16)
        }
        .background(GlowBackground())
        .navigationTitle(stats.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
