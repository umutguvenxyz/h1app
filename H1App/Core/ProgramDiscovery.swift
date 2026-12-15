import Foundation

/// Program listesine yeni düşen programlar (yeni özel davetler ve yeni açılan herkese açık programlar).
/// Liste zaten indirildiği için ek istek gerekmez; arka planda en fazla 12 saatte bir liste yenilenir.
enum ProgramDiscovery {
    static let enabledKey = "notify.newPrograms"
    private static let knownKey = "notify.newPrograms.known"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    static func reset() { UserDefaults.standard.removeObject(forKey: knownKey) }

    /// Tam program listesini bilinenlerle karşılaştırır; yeni olanlar için bildirim gönderir.
    /// Bilinen liste her zaman güncellenir (bildirim kapalıyken de), böylece açınca eski programlar için bildirim yağmaz.
    @discardableResult
    static func process(_ list: [Program]) async -> Int {
        let handles = list.map(\.handle).filter { !$0.isEmpty }
        guard !handles.isEmpty else { return 0 }
        let known = Set(UserDefaults.standard.stringArray(forKey: knownKey) ?? [])
        UserDefaults.standard.set(handles, forKey: knownKey)
        guard isEnabled, !known.isEmpty else { return 0 }   // ilk çalıştırma: yalnızca temel durum

        let fresh = list.filter { !$0.handle.isEmpty && !known.contains($0.handle) }
        guard !fresh.isEmpty else { return 0 }

        let items = fresh.map { p -> Notifier.Item in
            let isPrivate = p.state != nil && p.state != "public_mode"
            var meta = [p.offersBounties ? L("Bug bounty") : L("VDP (ödülsüz)")]
            if p.fastPayments { meta.append(L("Hızlı ödeme")) }
            if !p.isOpen { meta.append(L("Duraklatılmış")) }
            return .init(id: "newprogram-\(p.handle)",
                         title: isPrivate ? LF("🎟 Yeni özel program: %@", p.name) : LF("🆕 Yeni program: %@", p.name),
                         body: meta.joined(separator: " · "),
                         route: .program(handle: p.handle, name: p.name))
        }
        await Notifier.send(items, thread: "new-programs", summaryRoute: .tab(AppTab.programs.rawValue)) {
            LF("%@ yeni program listende", "\($0)")
        }
        return fresh.count
    }

    /// Arka plan: listeyi indir, önbelleğe yaz, yenileri bildir.
    static func check(api: H1API, username: String) async -> Int {
        guard isEnabled, let list = try? await api.allPrograms() else { return 0 }
        DiskCache.save(ProgramsCache(programs: list, updatedAt: Date()), key: "programs-\(username)")
        return await process(list)
    }
}
