import Foundation
import BackgroundTasks
import UserNotifications

// MARK: - Toplu bildirim gönderici

/// Bildirimleri toplu gönderir: az sayıda değişiklik tek tek, çok sayıda değişiklik TEK özet bildirim olur.
/// Aynı türdeki bildirimler `thread` ile Bildirim Merkezi'nde gruplanır.
enum Notifier {
    struct Item {
        let id: String
        let title: String
        let body: String
        var route: NotificationRoute? = nil
    }

    /// Bu sayıya kadar tek tek gönderilir; fazlası tek özet olur.
    static let individualLimit = 3

    /// - Parameter summaryRoute: çok sayıda değişiklik tek özette toplanınca dokununca açılacak yer.
    static func send(_ items: [Item], thread: String, summaryRoute: NotificationRoute,
                     summaryTitle: (Int) -> String) async {
        guard !items.isEmpty else { return }
        if items.count <= individualLimit {
            for item in items {
                await post(id: item.id, title: item.title, body: item.body, thread: thread, route: item.route)
            }
        } else {
            let preview = items.prefix(3).map { "• " + $0.body }.joined(separator: "\n")
            let more = items.count - 3
            let body = more > 0 ? preview + "\n" + LF("ve %@ tane daha", "\(more)") : preview
            await post(id: "\(thread)-summary-\(Int(Date().timeIntervalSince1970))",
                       title: summaryTitle(items.count), body: body, thread: thread, route: summaryRoute)
        }
    }

    static func post(id: String, title: String, body: String, thread: String, route: NotificationRoute? = nil) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.threadIdentifier = thread
        if let route { content.userInfo = route.userInfo }
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}

// MARK: - Ortak zamanlama

/// Bütün izleyicileri tek arka plan görevinde çalıştırır.
enum Watchers {
    /// Info.plist › BGTaskSchedulerPermittedIdentifiers ile aynı olmalı.
    static let taskID = "h1app.report-refresh"

    static var anyEnabled: Bool {
        ReportWatcher.isEnabled || HacktivityWatcher.isEnabled || ProgramWatcher.isEnabled || ProgramDiscovery.isEnabled
    }

    static func schedule() {
        guard anyEnabled else { cancel(); return }
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    static func cancel() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskID)
    }

    /// - Returns: gönderilen bildirim konusu sayısı (özetler tek sayılır değil, değişiklik sayısıdır).
    /// - Parameter manual: "Şimdi kontrol et" ise aralık sınırları yok sayılır.
    @discardableResult
    static func runAll(manual: Bool = false) async -> Int {
        guard let creds = Keychain.load() else { return 0 }
        let api = H1API(credentials: creds)
        var total = 0
        // iOS arka plan yenilemesini düzensiz çalıştırır; aralıklar kısa tutulur ki bir uyanış boşa gitmesin.
        if manual || due("reports", every: 10 * 60) { total += await ReportWatcher.check(api: api) }
        if manual || due("programs", every: 3 * 3600) { total += await ProgramWatcher.check(api: api) }
        if manual || due("hacktivity", every: 5 * 60) { total += await HacktivityWatcher.check(api: api) }
        // Program listesi büyük (30 sayfaya kadar): elle kontrolde bile en fazla saatte bir.
        if ProgramDiscovery.isEnabled && due("directory", every: manual ? 3600 : 12 * 3600) {
            total += await ProgramDiscovery.check(api: api, username: creds.username)
        }
        return total
    }

    /// App açıkken: iOS arka plan görevini ön planda çalıştırmaz, o yüzden burada periyodik kontrol yapılır.
    /// Yalnızca Hacktivity (tek istek) ve raporlar; program takibi arka plana kalır.
    static func runForeground() async {
        guard let creds = Keychain.load() else { return }
        let api = H1API(credentials: creds)
        if HacktivityWatcher.isEnabled && due("hacktivity", every: 4 * 60) { _ = await HacktivityWatcher.check(api: api) }
        if ReportWatcher.isEnabled && due("reports", every: 10 * 60) { _ = await ReportWatcher.check(api: api) }
    }

    /// Bu izleyici en son `every` saniyeden önce çalıştıysa true döner ve zamanı günceller.
    private static func due(_ name: String, every: TimeInterval) -> Bool {
        let key = "notify.lastRun.\(name)"
        if let last = UserDefaults.standard.object(forKey: key) as? Date, Date().timeIntervalSince(last) < every {
            return false
        }
        UserDefaults.standard.set(Date(), forKey: key)
        return true
    }

    static func resetAll() {
        ReportWatcher.isEnabled = false
        HacktivityWatcher.isEnabled = false
        ProgramWatcher.isEnabled = false
        ProgramDiscovery.isEnabled = false
        ProgramDiscovery.reset()
        ReportWatcher.reset()
        HacktivityWatcher.reset()
        ProgramWatcher.resetAll()
        cancel()
    }

    static func sendTest() async {
        await Notifier.post(id: "test-\(Date().timeIntervalSince1970)",
                            title: L("Bildirimler açık ✅"),
                            body: L("Raporlarında değişiklik olunca sana böyle haber vereceğim."),
                            thread: "test",
                            route: .tab(AppTab.reports.rawValue))
    }
}

// MARK: - Kendi raporlarım

enum ReportWatcher {
    private static let enabledKey = "notify.enabled"
    private static let snapshotKey = "notify.snapshot"

    struct Entry: Codable, Equatable {
        var state: String
        var bounty: Double
    }

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    private static func loadSnapshot() -> [String: Entry] {
        guard let data = UserDefaults.standard.data(forKey: snapshotKey),
              let dict = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return dict
    }

    private static func saveSnapshot(_ reports: [MyReport]) {
        let dict = Dictionary(reports.map { ($0.id, Entry(state: $0.state, bounty: $0.bountyTotal)) }, uniquingKeysWith: { a, _ in a })
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: snapshotKey)
        }
    }

    /// App açıkken profil yüklenince: kullanıcı değişikliği zaten görüyor, bildirim gönderme.
    static func baseline(_ reports: [MyReport]) {
        guard isEnabled else { return }
        saveSnapshot(reports)
    }

    static func reset() { UserDefaults.standard.removeObject(forKey: snapshotKey) }

    static func check(api: H1API) async -> Int {
        guard isEnabled, let reports = try? await api.allMyReports(maxPages: 5) else { return 0 }
        let old = loadSnapshot()
        defer { saveSnapshot(reports) }
        guard !old.isEmpty else { return 0 }   // ilk çalıştırma: sadece temel durum

        var bounties: [Notifier.Item] = []
        var states: [Notifier.Item] = []
        for r in reports {
            guard let prev = old[r.id] else { continue }
            if r.bountyTotal > prev.bounty + 0.009 {
                bounties.append(.init(id: "bounty-\(r.id)-\(Int(r.bountyTotal))",
                                      title: L("Ödül aldın 🎉"),
                                      body: LF("%@ · %@", Fmt.money(r.bountyTotal - prev.bounty), r.title),
                                      route: .myReport(id: r.id)))
            }
            if r.state != prev.state {
                let title = r.state == "needs-more-info" ? L("Program senden bilgi istiyor") : L("Rapor durumu değişti")
                states.append(.init(id: "state-\(r.id)-\(r.state)", title: title,
                                    body: LF("%@ → %@", r.title, Fmt.stateLabel(r.state)),
                                    route: .myReport(id: r.id)))
            }
        }
        await Notifier.send(bounties, thread: "my-bounties", summaryRoute: .tab(AppTab.profile.rawValue)) { LF("%@ ödül aldın 🎉", "\($0)") }
        await Notifier.send(states, thread: "my-reports", summaryRoute: .tab(AppTab.profile.rawValue)) { LF("%@ raporunun durumu değişti", "\($0)") }
        return bounties.count + states.count
    }
}

// MARK: - Yeni açıklanan raporlar (Hacktivity)

enum HacktivityWatcher {
    enum Source: String, CaseIterable, Identifiable {
        case global, followed, country
        var id: String { rawValue }
        var label: String {
            switch self {
            case .global: return L("Tüm Hacktivity")
            case .followed: return L("Takip ettiğim programlar")
            case .country: return L("Ülke listem")
            }
        }
    }

    enum MinSeverity: String, CaseIterable, Identifiable {
        case any, medium, high, critical
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: return L("Hepsi")
            case .medium: return "Medium+"
            case .high: return "High+"
            case .critical: return "Critical"
            }
        }
        var clause: String? {
            switch self {
            case .any: return nil
            case .medium: return "(severity_rating:medium OR severity_rating:high OR severity_rating:critical)"
            case .high: return "(severity_rating:high OR severity_rating:critical)"
            case .critical: return "severity_rating:critical"
            }
        }
    }

    static let enabledKey = "notify.hacktivity"
    static let sourceKey = "notify.hacktivity.source"
    static let severityKey = "notify.hacktivity.severity"
    private static let lastSeenKey = "notify.hacktivity.lastSeen"
    static let lastCheckKey = "notify.hacktivity.lastCheck"
    static let lastResultKey = "notify.hacktivity.lastResult"   // >=0 yeni sayısı, -1 hata, -2 kaynak boş

    private static func record(_ result: Int) {
        UserDefaults.standard.set(Date(), forKey: lastCheckKey)
        UserDefaults.standard.set(result, forKey: lastResultKey)
    }

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static var source: Source { Source(rawValue: UserDefaults.standard.string(forKey: sourceKey) ?? "") ?? .followed }
    static var minSeverity: MinSeverity { MinSeverity(rawValue: UserDefaults.standard.string(forKey: severityKey) ?? "") ?? .high }

    static func reset() {
        UserDefaults.standard.removeObject(forKey: lastSeenKey)
        UserDefaults.standard.removeObject(forKey: lastCheckKey)
        UserDefaults.standard.removeObject(forKey: lastResultKey)
    }

    /// Seçilen kaynağa göre sorgu; kaynak boşsa (takip/ülke listesi yok) nil.
    static func query() -> String? {
        var parts = ["disclosed:true"]
        switch source {
        case .global:
            break
        case .followed:
            let names = FollowStore.load().map(\.name)
            guard !names.isEmpty else { return nil }
            parts.append("(" + names.map { "team:" + HacktivityFilter.quote($0) }.joined(separator: " OR ") + ")")
        case .country:
            let code = UserDefaults.standard.string(forKey: SettingsKey.feedCountry) ?? Countries.deviceRegion
            let users = CountryHackers.decode(UserDefaults.standard.string(forKey: CountryHackers.key) ?? "{}")[code] ?? []
            guard !users.isEmpty else { return nil }
            parts.append("(" + users.map { "reporter:" + HacktivityFilter.quote($0) }.joined(separator: " OR ") + ")")
        }
        if let s = minSeverity.clause { parts.append(s) }
        return parts.joined(separator: " AND ")
    }

    static func check(api: H1API) async -> Int {
        guard isEnabled else { return 0 }
        guard let q = query() else { record(-2); return 0 }
        guard let page = try? await api.hacktivity(query: q, sort: "-disclosed_at", page: 1, size: 25) else {
            record(-1)
            return 0
        }
        let newest = page.items.compactMap(\.disclosedAt).max()
        guard let lastSeen = UserDefaults.standard.object(forKey: lastSeenKey) as? Date else {
            // İlk çalıştırma: sadece nerede kaldığımızı kaydet.
            UserDefaults.standard.set(newest ?? Date(), forKey: lastSeenKey)
            record(0)
            return 0
        }
        let fresh = page.items.filter { ($0.disclosedAt ?? .distantPast) > lastSeen }
        if let newest, newest > lastSeen { UserDefaults.standard.set(newest, forKey: lastSeenKey) }
        record(fresh.count)
        guard !fresh.isEmpty else { return 0 }

        let items = fresh.map { r -> Notifier.Item in
            var meta = [r.programName, r.severity?.capitalized].compactMap { $0 }
            if let b = r.bounty, b > 0 { meta.append(Fmt.money(b, currency: r.currency)) }
            return .init(id: "hacktivity-\(r.id)",
                         title: LF("Yeni açıklanan rapor · %@", meta.joined(separator: " · ")),
                         body: r.title,
                         route: .hacktivity(r))
        }
        let full = fresh.count >= page.items.count && page.hasNext   // sayfa doldu: muhtemelen daha fazlası var
        await Notifier.send(items, thread: "hacktivity", summaryRoute: .tab(AppTab.reports.rawValue)) { n in
            full ? LF("%@+ yeni rapor açıklandı", "\(n)") : LF("%@ yeni rapor açıklandı", "\(n)")
        }
        return fresh.count
    }
}

// MARK: - Takip edilen programlar (kapsam + duyurular)

enum ProgramWatcher {
    static let enabledKey = "notify.programs"
    private static let lastKey = "notify.programs.last"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    private static func lastChecks() -> [String: Date] {
        (UserDefaults.standard.dictionary(forKey: lastKey) as? [String: Date]) ?? [:]
    }

    private static func saveLastChecks(_ d: [String: Date]) {
        UserDefaults.standard.set(d, forKey: lastKey)
    }

    static func markChecked(_ handle: String, at date: Date = Date()) {
        var d = lastChecks()
        d[handle] = date
        saveLastChecks(d)
    }

    static func forget(_ handle: String) {
        var d = lastChecks()
        d.removeValue(forKey: handle)
        saveLastChecks(d)
    }

    static func resetAll() { UserDefaults.standard.removeObject(forKey: lastKey) }

    static func check(api: H1API) async -> Int {
        guard isEnabled else { return 0 }
        let followed = FollowStore.load().prefix(FollowStore.maxCount)
        guard !followed.isEmpty else { return 0 }
        var last = lastChecks()
        var scopeItems: [Notifier.Item] = []
        var updateItems: [Notifier.Item] = []
        let now = Date()

        for p in followed {
            guard let since = last[p.handle] else {
                last[p.handle] = now
                continue
            }
            if let changed = try? await api.structuredScopes(handle: p.handle, updatedAfter: since, maxPages: 2),
               !changed.isEmpty {
                let added = changed.filter { ($0.createdAt ?? .distantPast) > since }
                if !added.isEmpty {
                    scopeItems.append(.init(id: "scope-\(p.handle)-\(Int(now.timeIntervalSince1970))",
                                            title: LF("🎯 %@ kapsamına %@ yeni varlık eklendi", p.name, "\(added.count)"),
                                            body: added.prefix(4).map(\.assetIdentifier).joined(separator: ", "),
                                            route: .program(handle: p.handle, name: p.name)))
                } else {
                    scopeItems.append(.init(id: "scope-upd-\(p.handle)-\(Int(now.timeIntervalSince1970))",
                                            title: LF("%@ kapsamı güncellendi", p.name),
                                            body: changed.prefix(4).map(\.assetIdentifier).joined(separator: ", "),
                                            route: .program(handle: p.handle, name: p.name)))
                }
            }
            if let updates = try? await api.programUpdates(handle: p.handle) {
                for u in updates where (u.createdAt ?? .distantPast) > since {
                    updateItems.append(.init(id: "update-\(p.handle)-\(u.id)",
                                             title: LF("📣 %@: yeni duyuru", p.name),
                                             body: u.title ?? String((u.message ?? "").prefix(140)),
                                             route: .program(handle: p.handle, name: p.name)))
                }
            }
            last[p.handle] = now
        }
        saveLastChecks(last)
        await Notifier.send(scopeItems, thread: "program-scope", summaryRoute: .tab(AppTab.programs.rawValue)) { LF("%@ programın kapsamı değişti", "\($0)") }
        await Notifier.send(updateItems, thread: "program-updates", summaryRoute: .tab(AppTab.programs.rawValue)) { LF("%@ yeni program duyurusu", "\($0)") }
        return scopeItems.count + updateItems.count
    }
}
