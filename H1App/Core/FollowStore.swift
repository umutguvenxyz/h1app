import Foundation
import Observation

/// Takip edilen programlar (kapsam ve duyuru bildirimleri için). UserDefaults'ta saklanır;
/// arka plan kontrolü de aynı yerden okur.
struct FollowedProgram: Codable, Hashable, Identifiable {
    var handle: String
    var name: String
    var since: Date
    var id: String { handle }
}

@MainActor
@Observable
final class FollowStore {
    nonisolated static let maxCount = 20      // kapsam uç noktasının limiti (50/dk) için üst sınır
    nonisolated private static let key = "follow.programs"

    private(set) var items: [FollowedProgram] = []

    init() { items = Self.load() }

    nonisolated static func load() -> [FollowedProgram] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([FollowedProgram].self, from: data) else { return [] }
        return list
    }

    func isFollowing(_ handle: String) -> Bool { items.contains { $0.handle == handle } }

    var isFull: Bool { items.count >= Self.maxCount }

    /// - Returns: false, üst sınıra ulaşıldıysa.
    @discardableResult
    func toggle(_ program: Program) -> Bool {
        if let i = items.firstIndex(where: { $0.handle == program.handle }) {
            items.remove(at: i)
            ProgramWatcher.forget(program.handle)
        } else {
            guard !isFull else { return false }
            items.append(FollowedProgram(handle: program.handle, name: program.name, since: Date()))
            ProgramWatcher.markChecked(program.handle)   // takip anından sonrası bildirilir
        }
        persist()
        return true
    }

    func clear() {
        items = []
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}
