import Foundation
import Observation

/// Katılabildiğin programların paylaşılan listesi.
/// Programlar sekmesi ve rapor satırlarındaki şirket logoları bunu kullanır.
/// Hacktivity verisi logo içermez; logo, programın handle'ı ile bu listeden bulunur (ek istek yok).
@MainActor
@Observable
final class ProgramDirectory {
    private(set) var programs: [Program] = []
    private(set) var updatedAt: Date?
    private(set) var loading = false
    var error: String?

    private var byHandle: [String: Program] = [:]
    private var cacheKey = ""

    /// Liste 12 saatte bir tazelenir.
    var isStale: Bool {
        programs.isEmpty || Date().timeIntervalSince(updatedAt ?? .distantPast) > 12 * 3600
    }

    func program(handle: String?) -> Program? {
        guard let h = handle?.lowercased(), !h.isEmpty else { return nil }
        return byHandle[h]
    }

    func logo(handle: String?) -> URL? { program(handle: handle)?.pictureURL }

    /// Giriş yapan kullanıcının önbelleğini yükler (dosya okuma ve çözme arka planda).
    func restore(user: String) async {
        let key = "programs-\(user)"
        guard key != cacheKey || programs.isEmpty else { return }
        cacheKey = key
        let cached = await Task.detached(priority: .userInitiated) {
            DiskCache.load(ProgramsCache.self, key: key)
        }.value
        if let cached, programs.isEmpty {
            set(cached.programs, cached.updatedAt)
        }
    }

    func load(api: H1API) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let list = try await api.allPrograms()
            set(list, Date())
            error = nil
            if !cacheKey.isEmpty {
                DiskCache.save(ProgramsCache(programs: list, updatedAt: Date()), key: cacheKey)
            }
            // Yeni programlar / davetler (liste zaten elimizde, ek istek yok).
            await ProgramDiscovery.process(list)
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    func clear() {
        programs = []
        byHandle = [:]
        updatedAt = nil
        cacheKey = ""
    }

    private func set(_ list: [Program], _ date: Date) {
        programs = list
        updatedAt = date
        byHandle = Dictionary(list.map { ($0.handle.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
    }
}
