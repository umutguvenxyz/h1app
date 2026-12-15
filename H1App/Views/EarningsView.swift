import SwiftUI
import Charts

/// Kazanç analizi + kazanç listesi + ödeme (payout) geçmişi.
struct EarningsView: View {
    let earnings: [Earning]
    var balance: Double? = nil

    enum Tab: String, CaseIterable, Identifiable {
        case summary, earnings, payouts
        var id: String { rawValue }
        var label: String {
            switch self {
            case .summary: return L("Özet")
            case .earnings: return L("Kazançlar")
            case .payouts: return L("Ödemeler")
            }
        }
    }

    @Environment(AppState.self) private var app
    @State private var tab: Tab = .summary
    @State private var payouts: [Payout] = []
    @State private var payoutsLoaded = false
    @State private var payoutsLoading = false
    @State private var payoutsError: String?

    private var sorted: [Earning] { earnings.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) } }

    private var total: Double { earnings.reduce(0) { $0 + $1.amount } }

    private func year(_ d: Date?) -> Int? { d.map { Calendar.current.component(.year, from: $0) } }

    private var yearly: [(Int, Double)] {
        var sums: [Int: Double] = [:]
        for e in earnings { if let y = year(e.createdAt) { sums[y, default: 0] += e.amount } }
        return sums.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    private var thisYear: Double {
        let y = Calendar.current.component(.year, from: Date())
        return yearly.first { $0.0 == y }?.1 ?? 0
    }

    private var lastYear: Double {
        let y = Calendar.current.component(.year, from: Date()) - 1
        return yearly.first { $0.0 == y }?.1 ?? 0
    }

    private var byProgram: [(String, Double, Int)] {
        let groups = Dictionary(grouping: earnings, by: { $0.programName ?? "—" })
        return groups.map { ($0.key, $0.value.reduce(0) { $0 + $1.amount }, $0.value.count) }
            .sorted { $0.1 > $1.1 }
    }

    private var bounties: [Earning] { earnings.filter { $0.kind == nil || $0.kind == "earning-bounty-earned" } }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            switch tab {
            case .summary: summary
            case .earnings: earningsList
            case .payouts: payoutsList
            }
        }
        .background(GlowBackground())
        .navigationTitle(L("Kazanç"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: tab) { _, t in
            if t == .payouts && !payoutsLoaded { Task { await Task { await loadPayouts() }.value } }
        }
    }

    // MARK: Özet

    private var summary: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    GlassCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("Toplam kazanç")).font(.caption).foregroundStyle(.secondary)
                            Text(Fmt.money(total)).font(.system(size: 24, weight: .bold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                    GlassCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("Bakiye")).font(.caption).foregroundStyle(.secondary)
                            Text(Fmt.money(balance)).font(.system(size: 24, weight: .bold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.6)
                        }
                    }
                }

                NavigationLink {
                    EarningsReportView(earnings: earnings)
                } label: {
                    GlassCard(padding: 0) {
                        GlassRow(icon: "tablecells", title: L("Kazanç raporu · TL karşılığı · CSV"))
                    }
                }
                .buttonStyle(.plain)

                GlassCard {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                        MiniStat(value: Fmt.money(thisYear), label: L("Bu yıl"))
                        MiniStat(value: Fmt.money(lastYear), label: L("Geçen yıl"))
                        MiniStat(value: "\(bounties.count)", label: L("Ödül sayısı"))
                        MiniStat(value: bounties.isEmpty ? "—" : Fmt.money(bounties.reduce(0) { $0 + $1.amount } / Double(bounties.count)), label: L("Ortalama ödül"))
                        MiniStat(value: Fmt.money(bounties.map(\.amount).max()), label: L("En yüksek ödül"))
                        MiniStat(value: "\(byProgram.count)", label: L("Program"))
                    }
                }

                if yearly.count > 0 {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("Yıllara göre")).font(.headline)
                            Chart(yearly, id: \.0) { y in
                                BarMark(x: .value("Yıl", String(y.0)), y: .value("USD", y.1))
                                    .foregroundStyle(Theme.gradient)
                                    .cornerRadius(5)
                                    .annotation(position: .top) {
                                        Text(WidgetSnapshot.compactMoney(y.1)).font(.caption2).foregroundStyle(.secondary)
                                    }
                            }
                            .chartYAxis(.hidden)
                            .frame(height: 170)
                        }
                    }
                }

                if !byProgram.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(L("En çok kazandıran programlar")).font(.headline)
                            let top = Array(byProgram.prefix(8))
                            let maxV = top.first?.1 ?? 1
                            ForEach(Array(top.enumerated()), id: \.offset) { _, p in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(p.0).font(.subheadline).lineLimit(1)
                                        Spacer()
                                        Text(Fmt.money(p.1)).font(.subheadline.weight(.semibold).monospacedDigit())
                                    }
                                    GeometryReader { geo in
                                        Capsule().fill(Theme.gradient)
                                            .frame(width: max(6, geo.size.width * CGFloat(p.1 / max(maxV, 1))))
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                    }
                }

                if earnings.isEmpty {
                    Text(L("Henüz kazanç yok")).foregroundStyle(.secondary).padding()
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    // MARK: Kazançlar

    private var earningsList: some View {
        List {
            Group {
                ForEach(sorted) { e in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.programName ?? "—").font(.subheadline.weight(.medium))
                            Text("\(e.kindLabel) · \(Fmt.date(e.createdAt))").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(Fmt.money(e.amount)).font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if earnings.isEmpty { ContentUnavailableView(L("Henüz kazanç yok"), systemImage: "dollarsign.circle") }
        }
    }

    // MARK: Ödemeler

    private var payoutsList: some View {
        List {
            Group {
                if payoutsLoading && payouts.isEmpty {
                    HStack { Spacer(); ProgressView(); Spacer() }
                }
                if let payoutsError {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(payoutsError).font(.footnote).foregroundStyle(.red)
                        Button(L("Tekrar dene")) { Task { await Task { await loadPayouts() }.value } }
                    }
                }
                if !payouts.isEmpty {
                    LabeledContent(L("Toplam ödenen"), value: Fmt.money(payouts.reduce(0) { $0 + $1.amount }))
                        .font(.subheadline.weight(.semibold))
                }
                ForEach(payouts.sorted { ($0.paidOutAt ?? .distantPast) > ($1.paidOutAt ?? .distantPast) }) { p in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(Fmt.money(p.amount)).font(.subheadline.weight(.semibold))
                            Text([p.provider, Fmt.date(p.paidOutAt)].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                            if let ref = p.reference {
                                Text(ref).font(.caption2.monospaced()).foregroundStyle(.tertiary).lineLimit(1).textSelection(.enabled)
                            }
                        }
                        Spacer()
                        PayoutStatusBadge(status: p.status)
                    }
                    .padding(.vertical, 2)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .refreshable { await Task { await loadPayouts() }.value }
        .overlay {
            if payoutsLoaded && payouts.isEmpty && payoutsError == nil {
                ContentUnavailableView(L("Henüz ödeme yok"), systemImage: "banknote")
            }
        }
    }

    private func loadPayouts() async {
        guard let api = app.api, !payoutsLoading else { return }
        payoutsLoading = true
        defer { payoutsLoading = false }
        do {
            payouts = try await api.allPayouts()
            payoutsLoaded = true
            payoutsError = nil
        } catch is CancellationError {
        } catch {
            payoutsError = error.localizedDescription
        }
    }
}

struct PayoutStatusBadge: View {
    let status: String?

    private var color: Color {
        switch status?.lowercased() {
        case "sent", "paid", "completed", "success": return .green
        case "pending", "processing", "queued": return .orange
        case "failed", "rejected", "cancelled", "canceled", "returned": return .red
        default: return .secondary
        }
    }

    private var label: String {
        switch status?.lowercased() {
        case "sent", "paid", "completed", "success": return L("Gönderildi")
        case "pending", "processing", "queued": return L("Bekliyor")
        case "failed", "rejected", "returned": return L("Başarısız")
        case "cancelled", "canceled": return L("İptal")
        case .none: return "—"
        default: return status!.capitalized
        }
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}
