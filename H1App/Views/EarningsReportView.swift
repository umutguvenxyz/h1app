import SwiftUI

/// Yıllık / aylık kazanç tablosu, TCMB kuruyla TL karşılığı ve CSV dışa aktarma.
struct EarningsReportView: View {
    let earnings: [Earning]

    struct Line: Identifiable {
        let earning: Earning
        let rate: FXRates.Rate?
        var id: String { earning.id }
        var tl: Double? { rate.map { $0.value * earning.amount } }
    }

    struct MonthRow: Identifiable {
        let month: Int
        let usd: Double
        let tl: Double?
        let count: Int
        var id: Int { month }
    }

    @State private var year: Int
    @State private var lines: [Line] = []
    @State private var loadingRates = false
    @State private var missingRates = 0
    @State private var csvURL: URL?

    init(earnings: [Earning]) {
        self.earnings = earnings
        let years = Set(earnings.compactMap { $0.createdAt.map { Calendar.current.component(.year, from: $0) } })
        _year = State(initialValue: years.max() ?? Calendar.current.component(.year, from: Date()))
    }

    private var years: [Int] {
        Set(earnings.compactMap { $0.createdAt.map { Calendar.current.component(.year, from: $0) } })
            .sorted(by: >)
    }

    private var yearEarnings: [Earning] {
        earnings
            .filter { $0.createdAt.map { Calendar.current.component(.year, from: $0) } == year }
            .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }
    }

    private var months: [MonthRow] {
        let grouped = Dictionary(grouping: lines) { l in
            l.earning.createdAt.map { Calendar.current.component(.month, from: $0) } ?? 0
        }
        return grouped.keys.sorted().map { m in
            let ls = grouped[m] ?? []
            let usd = ls.reduce(0) { $0 + $1.earning.amount }
            let tl: Double? = ls.allSatisfy { $0.tl != nil } ? ls.reduce(0) { $0 + ($1.tl ?? 0) } : nil
            return MonthRow(month: m, usd: usd, tl: tl, count: ls.count)
        }
    }

    private var totalUSD: Double { lines.reduce(0) { $0 + $1.earning.amount } }
    private var totalTL: Double { lines.reduce(0) { $0 + ($1.tl ?? 0) } }

    private func monthName(_ m: Int) -> String {
        var cal = Calendar.current
        cal.locale = AppLanguage.current.locale
        guard m >= 1 && m <= 12 else { return "—" }
        return cal.standaloneMonthSymbols[m - 1].capitalized(with: AppLanguage.current.locale)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if years.isEmpty {
                    ContentUnavailableView(L("Henüz kazanç yok"), systemImage: "dollarsign.circle")
                } else {
                    Picker(L("Yıl"), selection: $year) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    HStack(spacing: 12) {
                        GlassCard(padding: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(LF("%@ toplam", String(year))).font(.caption).foregroundStyle(.secondary)
                                Text(Fmt.money(totalUSD)).font(.system(size: 22, weight: .bold, design: .rounded))
                                    .lineLimit(1).minimumScaleFactor(0.6)
                            }
                        }
                        GlassCard(padding: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L("TL karşılığı")).font(.caption).foregroundStyle(.secondary)
                                if loadingRates {
                                    ProgressView().frame(height: 28)
                                } else {
                                    Text(Fmt.money(totalTL, currency: "TRY"))
                                        .font(.system(size: 22, weight: .bold, design: .rounded))
                                        .lineLimit(1).minimumScaleFactor(0.6)
                                }
                            }
                        }
                    }

                    if missingRates > 0 && !loadingRates {
                        Label(LF("%@ kazancın kuru alınamadı (internet?). TL toplamı eksik olabilir.", "\(missingRates)"),
                              systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    GlassCard {
                        VStack(spacing: 0) {
                            HStack {
                                Text(L("Ay")).frame(maxWidth: .infinity, alignment: .leading)
                                Text("USD").frame(width: 90, alignment: .trailing)
                                Text("TL").frame(width: 110, alignment: .trailing)
                            }
                            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .padding(.bottom, 8)
                            ForEach(months) { m in
                                Divider().overlay(.white.opacity(0.08))
                                HStack {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(monthName(m.month)).font(.subheadline)
                                        Text(LF("%@ kazanç", "\(m.count)")).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(Fmt.money(m.usd)).frame(width: 90, alignment: .trailing)
                                    Text(m.tl.map { Fmt.money($0, currency: "TRY") } ?? "—").frame(width: 110, alignment: .trailing)
                                }
                                .font(.subheadline.monospacedDigit())
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .padding(.vertical, 8)
                            }
                        }
                    }

                    GlassCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Kazançlar")).font(.headline)
                            ForEach(lines.reversed()) { l in
                                HStack(alignment: .top) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(l.earning.programName ?? "—").font(.subheadline).lineLimit(1)
                                        Text(Fmt.date(l.earning.createdAt) + " · " + l.earning.kindLabel)
                                            .font(.caption2).foregroundStyle(.secondary)
                                        if let r = l.rate {
                                            Text(LF("Kur %@ (%@)", String(format: "%.4f", r.value), r.bulletin))
                                                .font(.caption2).foregroundStyle(.tertiary)
                                        }
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text(Fmt.money(l.earning.amount)).font(.subheadline.weight(.semibold))
                                        Text(l.tl.map { Fmt.money($0, currency: "TRY") } ?? "—")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .monospacedDigit()
                                }
                                if l.id != lines.first?.id { Divider().overlay(.white.opacity(0.08)) }
                            }
                        }
                    }

                    Text(L("TL karşılığı, her kazancın tarihindeki TCMB USD döviz alış kurundan hesaplanır (o gün bülten yoksa önceki iş günü). Vergi beyanı için kesin değerleri mali müşavirinle doğrula."))
                        .font(.caption2).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16)
        }
        .background(GlowBackground())
        .navigationTitle(L("Kazanç raporu"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let csvURL, !loadingRates {
                    ShareLink(item: csvURL) { Label(L("CSV"), systemImage: "square.and.arrow.up") }
                }
            }
        }
        .task(id: year) { await loadRates() }
        .onDisappear { removeCSV() }
    }

    private func loadRates() async {
        let items = yearEarnings
        lines = items.map { Line(earning: $0, rate: nil) }
        csvURL = nil
        guard !items.isEmpty else { return }
        loadingRates = true
        defer { loadingRates = false }

        // Aynı gün birden çok kazanç olabilir: her gün için tek istek, en fazla 4 paralel.
        let days = Array(Set(items.compactMap { $0.createdAt.map(FXRates.key) }))
        let dates: [String: Date] = Dictionary(items.compactMap { e in e.createdAt.map { (FXRates.key($0), $0) } },
                                               uniquingKeysWith: { a, _ in a })
        var rates: [String: FXRates.Rate] = [:]
        await withTaskGroup(of: (String, FXRates.Rate?).self) { group in
            var it = days.makeIterator()
            func addNext() -> Bool {
                guard let day = it.next(), let date = dates[day] else { return false }
                group.addTask { (day, await FXRates.shared.usdTry(on: date)) }
                return true
            }
            for _ in 0..<4 { _ = addNext() }
            for await (day, rate) in group {
                if let rate { rates[day] = rate }
                _ = addNext()
            }
        }
        guard !Task.isCancelled else { return }
        lines = items.map { e in Line(earning: e, rate: e.createdAt.flatMap { rates[FXRates.key($0)] }) }
        missingRates = lines.filter { $0.rate == nil }.count
        csvURL = writeCSV()
    }

    // MARK: CSV

    /// Türkçede Excel ";" ayırıcı ve virgüllü ondalık bekler; İngilizcede "," ve nokta.
    private func writeCSV() -> URL? {
        let tr = AppLanguage.current == .tr
        let sep = tr ? ";" : ","
        func num(_ v: Double?, _ digits: Int) -> String {
            guard let v else { return "" }
            let s = String(format: "%.\(digits)f", v)
            return tr ? s.replacingOccurrences(of: ".", with: ",") : s
        }
        func field(_ s: String) -> String {
            s.contains(sep) || s.contains("\"") || s.contains("\n")
                ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        let iso = DateFormatter()
        iso.locale = Locale(identifier: "en_US_POSIX")
        iso.dateFormat = "yyyy-MM-dd"

        var rows = [[L("Tarih"), L("Program"), L("Tür"), L("Tutar (USD)"), L("Kur (TCMB USD alış)"),
                     L("Kur tarihi"), L("Tutar (TL)")].map(field).joined(separator: sep)]
        for l in lines {
            rows.append([
                l.earning.createdAt.map(iso.string) ?? "",
                field(l.earning.programName ?? ""),
                field(l.earning.kindLabel),
                num(l.earning.amount, 2),
                num(l.rate?.value, 4),
                l.rate?.bulletin ?? "",
                num(l.tl, 2),
            ].joined(separator: sep))
        }
        rows.append([field(L("TOPLAM")), "", "", num(totalUSD, 2), "", "", num(totalTL, 2)].joined(separator: sep))

        let text = "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"   // BOM: Excel Türkçe karakterleri doğru açsın
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(LF("H1-kazanc-%@", String(year)) + ".csv")
        do {
            try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            return nil
        }
    }

    /// Paylaşım bitince geçici dosyayı bırakma.
    private func removeCSV() {
        if let csvURL { try? FileManager.default.removeItem(at: csvURL) }
    }
}
