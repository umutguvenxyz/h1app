import SwiftUI
import Charts
import WidgetKit

struct ProfileData: Codable {
    var profile: ReporterProfile?
    var reports: [MyReport] = []
    var balance: Double?
    var earnings: [Earning] = []
    var earningsError: String?
    var updatedAt = Date()
}

struct MonthlyEarning: Identifiable {
    let month: Date
    let total: Double
    var id: Date { month }
}

/// İstatistikler veriler geldiğinde bir kez hesaplanır (her çizimde yeniden filtrelenmez).
struct ProfileStats {
    let total: Int
    let byState: [String: Int]
    let open: Int
    let validRatio: Double?
    let severity: [(String, Int)]
    let topPrograms: [(String, Int)]
    let earningsTotal: Double
    let monthly: [MonthlyEarning]
    let hasMonthly: Bool

    init(_ d: ProfileData) {
        total = d.reports.count
        let states = Dictionary(grouping: d.reports, by: \.state).mapValues(\.count)
        byState = states
        open = ["new", "triaged", "needs-more-info", "retesting", "pending-program-review"]
            .reduce(0) { $0 + (states[$1] ?? 0) }
        let valid = (states["resolved"] ?? 0) + (states["triaged"] ?? 0)
        let judged = valid + ["duplicate", "informative", "not-applicable", "spam"].reduce(0) { $0 + (states[$1] ?? 0) }
        validRatio = judged == 0 ? nil : Double(valid) / Double(judged)

        let sev = Dictionary(grouping: d.reports, by: { ($0.severity ?? "").lowercased() }).mapValues(\.count)
        var buckets = ["critical", "high", "medium", "low", "none"].map { ($0, sev[$0] ?? 0) }
        let rated = buckets.reduce(0) { $0 + $1.1 }
        buckets.append(("unrated", d.reports.count - rated))
        severity = buckets

        topPrograms = Dictionary(grouping: d.reports, by: { $0.programName ?? "?" })
            .map { ($0.key, $0.value.count) }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
            .map { $0 }

        earningsTotal = d.earnings.isEmpty
            ? d.reports.reduce(0) { $0 + $1.bountyTotal }
            : d.earnings.reduce(0) { $0 + $1.amount }

        let cal = Calendar.current
        let startOfMonth = { (date: Date) in cal.date(from: cal.dateComponents([.year, .month], from: date))! }
        let thisMonth = startOfMonth(Date())
        let months = (0..<12).compactMap { cal.date(byAdding: .month, value: -$0, to: thisMonth) }.reversed()
        var sums: [Date: Double] = [:]
        for e in d.earnings {
            guard let c = e.createdAt else { continue }
            sums[startOfMonth(c), default: 0] += e.amount
        }
        monthly = months.map { MonthlyEarning(month: $0, total: sums[$0] ?? 0) }
        hasMonthly = monthly.contains { $0.total > 0 }
    }

    func count(_ state: String) -> Int { byState[state] ?? 0 }
}

struct ProfileView: View {
    @Environment(AppState.self) private var app
    @AppStorage(SettingsKey.profileUsername) private var usernameOverride = ""
    @State private var data: ProfileData?
    @State private var stats: ProfileStats?
    @State private var loading = false
    @State private var error: String?
    @State private var safariURL: URL?

    private var cacheKey: String { "profile-\(app.credentials?.username ?? "")" }

    private var username: String {
        let o = usernameOverride.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "@", with: "")
        if !o.isEmpty { return o }
        return data?.profile?.username ?? app.credentials?.username ?? ""
    }

    var body: some View {
        NavigationStack {
            Group {
                if let data, let stats {
                    content(data, stats)
                } else if let error {
                    ContentUnavailableView {
                        Label("Yüklenemedi", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Tekrar dene") { Task { await load() } }
                    }
                } else {
                    ProgressView("Profil yükleniyor…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(GlowBackground())
            .navigationTitle("Profil")
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if loading && data != nil {
                        ProgressView()
                    } else {
                        Button {
                            safariURL = URL(string: "https://hackerone.com/\(username)")
                        } label: {
                            Image(systemName: "arrow.up.right")
                        }
                        .accessibilityLabel("Profili web'de aç")
                    }
                }
            }
            .navigationDestination(for: MyReport.self) { MyReportDetailView(report: $0) }
            .navigationDestination(for: HacktivityItem.self) { HacktivityDetailView(item: $0) }
            .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
            .task {
                if data == nil, let cached = DiskCache.load(ProfileData.self, key: cacheKey) {
                    apply(cached)
                    if WidgetSnapshot.load() == nil, let stats { updateWidget(cached, stats) }
                }
                // Önbellek 2 dakikadan eskiyse arka planda tazele
                if data == nil || Date().timeIntervalSince(data!.updatedAt) > 120 {
                    await load()
                }
            }
        }
    }

    private func content(_ d: ProfileData, _ s: ProfileStats) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error {
                    Label("Güncellenemedi: \(error)", systemImage: "wifi.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                }

                heroCard(d, s)

                HStack(spacing: 12) {
                    GlassCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Kazanç", systemImage: "dollarsign")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color(hex: 0xB794FF))
                            Text(Fmt.money(s.earningsTotal))
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .contentTransition(.numericText())
                            Text(thisMonthLabel(s))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    GlassCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Çözüldü", systemImage: "checkmark")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color(hex: 0x6EE7A8))
                            (Text("\(s.count("resolved"))")
                                .font(.system(size: 26, weight: .bold, design: .rounded))
                             + Text(" / \(s.total)")
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .foregroundColor(.secondary))
                                .lineLimit(1)
                            Text(s.validRatio.map { "%\(Int(($0 * 100).rounded())) geçerli oran" } ?? "Henüz değerlendirme yok")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }

                if s.total > 0 {
                    GlassCard {
                        SeverityBarCard(items: s.severity, total: s.total)
                    }
                }

                if s.hasMonthly {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .firstTextBaseline) {
                                Text("Kazanç").font(.headline)
                                Spacer()
                                Text("Son 12 ay").font(.footnote).foregroundStyle(.secondary)
                            }
                            Chart(s.monthly) { m in
                                BarMark(x: .value("Ay", m.month, unit: .month), y: .value("USD", m.total))
                                    .foregroundStyle(Theme.gradient)
                                    .cornerRadius(4)
                            }
                            .chartXAxis {
                                AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                                }
                            }
                            .chartYAxis {
                                AxisMarks { _ in
                                    AxisGridLine().foregroundStyle(.white.opacity(0.08))
                                    AxisValueLabel()
                                }
                            }
                            .frame(height: 140)
                        }
                    }
                }

                GlassCard {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Raporlar").font(.headline)
                            Spacer()
                            Text("\(s.open) açık").font(.footnote).foregroundStyle(.secondary)
                        }
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            MiniStat(value: "\(s.count("triaged"))", label: "Triaged")
                            MiniStat(value: "\(s.count("duplicate"))", label: "Duplicate")
                            MiniStat(value: "\(s.count("informative"))", label: "Informative")
                            MiniStat(value: "\(s.count("not-applicable"))", label: "N/A")
                            MiniStat(value: "\(s.count("new"))", label: "Yeni")
                            MiniStat(value: "\(s.count("needs-more-info"))", label: "Bilgi istendi")
                        }
                    }
                }

                if !s.topPrograms.isEmpty {
                    GlassCard {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("En çok rapor verdiğin programlar").font(.headline)
                            ForEach(Array(s.topPrograms.enumerated()), id: \.offset) { idx, p in
                                HStack {
                                    Text(p.0).lineLimit(1)
                                    Spacer()
                                    Text("\(p.1)").font(.subheadline.weight(.semibold).monospacedDigit())
                                }
                                .font(.subheadline)
                                if idx < s.topPrograms.count - 1 { Divider().overlay(.white.opacity(0.08)) }
                            }
                        }
                    }
                }

                GlassCard(padding: 0) {
                    VStack(spacing: 0) {
                        GlassLink(icon: "eye", title: "Herkese açık raporlarım") {
                            HacktivityFeed(query: "reporter:\(username) AND disclosed:true", sort: "-disclosed_at")
                                .navigationTitle("Açıklanan raporlarım")
                                .navigationBarTitleDisplayMode(.inline)
                        }
                        Divider().overlay(.white.opacity(0.08)).padding(.leading, 56)
                        if !d.earnings.isEmpty {
                            GlassLink(icon: "list.bullet.rectangle", title: "Kazanç geçmişi") {
                                EarningsListView(earnings: d.earnings)
                            }
                            Divider().overlay(.white.opacity(0.08)).padding(.leading, 56)
                        }
                        Button {
                            safariURL = URL(string: "https://hackerone.com/leaderboard")
                        } label: {
                            GlassRow(icon: "trophy", title: "Sıralama", trailing: "arrow.up.right")
                        }
                        .buttonStyle(.plain)
                    }
                }

                GlassCard(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Son raporlarım")
                            .font(.headline)
                            .padding([.horizontal, .top], 18)
                            .padding(.bottom, 6)
                        if d.reports.isEmpty {
                            Text("Henüz rapor yok")
                                .foregroundStyle(.secondary)
                                .padding(18)
                        }
                        ForEach(Array(d.reports.prefix(8).enumerated()), id: \.element.id) { idx, r in
                            NavigationLink(value: r) {
                                HStack {
                                    MyReportRow(report: r)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if idx < min(d.reports.count, 8) - 1 { Divider().overlay(.white.opacity(0.08)).padding(.leading, 18) }
                        }
                        if d.reports.count > 8 {
                            Divider().overlay(.white.opacity(0.08))
                            NavigationLink {
                                AllReportsView(reports: d.reports)
                            } label: {
                                Text("Tüm raporlarım (\(d.reports.count))")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(14)
                            }
                        }
                    }
                }

                Text("Son güncelleme: \(Fmt.relative(d.updatedAt))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
        }
        .scrollIndicators(.hidden)
        .refreshable { await load() }
    }

    private func heroCard(_ d: ProfileData, _ s: ProfileStats) -> some View {
        GlassCard(padding: 20, radius: 28) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    AsyncImage(url: d.profile?.pictureURL) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        Text(String(username.prefix(1)).uppercased())
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.gradient)
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 3))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.profile?.name ?? username)
                            .font(.title2.bold())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(subtitle(d))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    if let p = d.profile, p.reputation != nil || p.signal != nil || p.impact != nil {
                        MiniStat(value: Fmt.number(p.reputation), label: "Reputation")
                        MiniStat(value: Fmt.number(p.signal, digits: 2), label: "Signal")
                        MiniStat(value: Fmt.number(p.impact, digits: 1), label: "Impact")
                    } else {
                        MiniStat(value: "\(s.total)", label: "Rapor")
                        MiniStat(value: "\(s.open)", label: "Açık")
                        MiniStat(value: Fmt.money(d.balance), label: "Bakiye")
                    }
                }
            }
        }
    }

    private func subtitle(_ d: ProfileData) -> String {
        var parts = ["@\(username)"]
        if let year = d.profile?.createdAt?.formatted(.dateTime.year()) { parts.append("\(year)'den beri") }
        if let loc = d.profile?.location { parts.append(loc) }
        return parts.joined(separator: " · ")
    }

    private func thisMonthLabel(_ s: ProfileStats) -> String {
        let m = s.monthly.last?.total ?? 0
        return m > 0 ? "Bu ay +\(Fmt.money(m))" : "Bu ay ödül yok"
    }

    /// Ana ekran widget'ı için özeti App Group'a yaz ve widget'ı yenile.
    private func updateWidget(_ d: ProfileData, _ s: ProfileStats) {
        WidgetSnapshot(
            username: username,
            name: d.profile?.name,
            reputation: d.profile?.reputation,
            signal: d.profile?.signal,
            impact: d.profile?.impact,
            rank: d.profile?.rank,
            balance: d.balance,
            totalEarnings: s.earningsTotal,
            totalReports: s.total,
            resolved: s.count("resolved"),
            open: s.open,
            duplicate: s.count("duplicate"),
            validRatio: s.validRatio,
            severity: Dictionary(uniqueKeysWithValues: s.severity.map { ($0.0, $0.1) }),
            recent: d.reports.prefix(3).map { .init(id: $0.id, title: $0.title, state: $0.state, severity: $0.severity) },
            updatedAt: d.updatedAt
        ).save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func apply(_ d: ProfileData) {
        stats = ProfileStats(d)
        data = d
    }

    private static func fetchEarnings(_ api: H1API) async -> Result<[Earning], Error> {
        do { return .success(try await api.allEarnings()) } catch { return .failure(error) }
    }

    private func load() async {
        guard let api = app.api, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            // Üç istek paralel
            async let reportsTask = api.allMyReports()
            async let balanceTask: Double? = try? api.balance()
            async let earningsTask = Self.fetchEarnings(api)

            var newData = ProfileData()
            newData.reports = try await reportsTask
            newData.balance = await balanceTask
            switch await earningsTask {
            case .success(let e): newData.earnings = e
            case .failure(let err): newData.earningsError = "Kazanç geçmişi alınamadı: \(err.localizedDescription)"
            }
            if let first = newData.reports.first, !first.reporter.isNull {
                newData.profile = ReporterProfile(json: first.reporter)
            } else {
                newData.profile = data?.profile
            }
            newData.updatedAt = Date()
            apply(newData)
            DiskCache.save(newData, key: cacheKey)
            if let stats { updateWidget(newData, stats) }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(compact ? .title3.bold() : .title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Tüm raporlarım

enum ReportFilter: String, CaseIterable, Identifiable {
    case all = "Tümü", open = "Açık", resolved = "Çözüldü", other = "Kapalı"
    var id: String { rawValue }

    func matches(_ r: MyReport) -> Bool {
        switch self {
        case .all: return true
        case .open: return ["new", "triaged", "needs-more-info", "retesting", "pending-program-review"].contains(r.state)
        case .resolved: return r.state == "resolved"
        case .other: return ["duplicate", "informative", "not-applicable", "spam"].contains(r.state)
        }
    }
}

struct AllReportsView: View {
    let reports: [MyReport]
    @State private var filter: ReportFilter = .all
    @State private var search = ""

    private var filtered: [MyReport] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return reports.filter { r in
            filter.matches(r) && (q.isEmpty
                || r.title.lowercased().contains(q)
                || (r.programName ?? "").lowercased().contains(q)
                || r.id.contains(q))
        }
    }

    var body: some View {
        List {
            Group {
                Section {
                    Picker("Filtre", selection: $filter) {
                        ForEach(ReportFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                Section("\(filtered.count) rapor") {
                    ForEach(filtered) { r in
                        NavigationLink(value: r) { MyReportRow(report: r) }
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .h1Background()
        .searchable(text: $search, prompt: "Başlık, program veya #")
        .navigationTitle("Raporlarım")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct EarningsListView: View {
    let earnings: [Earning]

    var body: some View {
        List(earnings.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }) { e in
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.programName ?? "—").font(.subheadline.weight(.medium))
                    Text(Fmt.date(e.createdAt)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text(Fmt.money(e.amount)).font(.subheadline.weight(.semibold)).foregroundStyle(.green)
            }
            .listRowBackground(Theme.surface)
        }
        .h1Background()
        .navigationTitle("Kazanç geçmişi")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct MyReportRow: View {
    let report: MyReport

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(report.title).font(.subheadline.weight(.semibold)).lineLimit(2)
            HStack(spacing: 6) {
                SeverityBadge(rating: report.severity)
                Chip(text: Fmt.stateLabel(report.state))
                if report.bountyTotal > 0 { Chip(text: Fmt.money(report.bountyTotal), systemImage: "dollarsign") }
                Spacer()
            }
            Text("\(report.programName ?? "?") · \(Fmt.relative(report.submittedAt ?? report.createdAt))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct MyReportDetailView: View {
    let report: MyReport
    var body: some View { ReportReaderView(reportID: report.id, seed: report) }
}

// MARK: - Cam (glass) bileşenleri

/// Arkadan mor ışık: profil ekranının zemini.
struct GlowBackground: View {
    var body: some View {
        ZStack {
            Theme.background
            Circle()
                .fill(Theme.purple)
                .frame(width: 380, height: 380)
                .blur(radius: 110)
                .opacity(0.55)
                .offset(x: 150, y: -330)
            Circle()
                .fill(Theme.indigo)
                .frame(width: 320, height: 320)
                .blur(radius: 110)
                .opacity(0.5)
                .offset(x: -180, y: 40)
            Circle()
                .fill(Theme.violet)
                .frame(width: 280, height: 280)
                .blur(radius: 120)
                .opacity(0.32)
                .offset(x: 140, y: 380)
        }
        .ignoresSafeArea()
    }
}

/// Buzlu cam kart.
struct GlassCard<Content: View>: View {
    var padding: CGFloat = 18
    var radius: CGFloat = 24
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content()
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape.fill(.ultraThinMaterial)
                shape.fill(Color.white.opacity(0.05))
            }
            .overlay(shape.strokeBorder(.white.opacity(0.14), lineWidth: 1))
            .clipShape(shape)
    }
}

/// Cam kart içinde küçük istatistik kutusu.
struct MiniStat: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct GlassRow: View {
    let icon: String
    let title: String
    var trailing: String = "chevron.right"

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
            Spacer()
            Image(systemName: trailing)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

struct GlassLink<Destination: View>: View {
    let icon: String
    let title: String
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            GlassRow(icon: icon, title: title)
        }
        .buttonStyle(.plain)
    }
}

/// Önem derecesi: oransal şerit + iki sütunlu lejant.
struct SeverityBarCard: View {
    let items: [(String, Int)]
    let total: Int

    private var visible: [(String, Int)] { items.filter { $0.1 > 0 } }

    static func label(_ k: String) -> String {
        switch k {
        case "unrated": return "Derecesiz"
        default: return k.capitalized
        }
    }

    static func color(_ k: String) -> Color {
        switch k {
        case "critical": return Color(hex: 0xA879FF)
        case "high": return Color(hex: 0xFF5468)
        case "medium": return Color(hex: 0xFFA53A)
        case "low": return Color(hex: 0xFFD84D)
        default: return Color.white.opacity(0.35)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Önem derecesi").font(.headline)
                Spacer()
                Text("\(total) rapor").font(.footnote).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                HStack(spacing: 3) {
                    ForEach(visible, id: \.0) { item in
                        Self.color(item.0)
                            .frame(width: max(6, (geo.size.width - CGFloat(max(visible.count - 1, 0)) * 3) * CGFloat(item.1) / CGFloat(max(total, 1))))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], alignment: .leading, spacing: 10) {
                ForEach(visible, id: \.0) { item in
                    HStack(spacing: 8) {
                        Circle().fill(Self.color(item.0)).frame(width: 8, height: 8)
                        Text(Self.label(item.0)).font(.subheadline)
                        Spacer(minLength: 4)
                        Text("\(item.1)").font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                }
            }
        }
    }
}
