import Foundation
import Observation

/// Hacktivity'de açtığın raporlar. Listede soluk görünürler; yeniler öne çıkar.
/// Yalnızca herkese açık rapor kimlikleri tutulur (son 3000).
@MainActor
@Observable
final class ReadStore {
    nonisolated static let key = "hacktivity.read"
    private static let limit = 3000

    private(set) var ids: Set<String>
    private var order: [String]

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.key) ?? []
        order = saved
        ids = Set(saved)
    }

    func isRead(_ id: String) -> Bool { ids.contains(id) }

    func mark(_ id: String) {
        guard !ids.contains(id) else { return }
        ids.insert(id)
        order.append(id)
        if order.count > Self.limit {
            let drop = order.prefix(order.count - Self.limit)
            ids.subtract(drop)
            order.removeFirst(drop.count)
        }
        UserDefaults.standard.set(order, forKey: Self.key)
    }

    func clear() {
        ids = []
        order = []
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}
