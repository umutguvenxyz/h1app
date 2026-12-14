import Foundation
import CryptoKit
import Observation

/// Basit disk önbelleği: son yüklenen veriler açılışta anında gösterilir,
/// ardından arka planda tazelenir.
enum DiskCache {
    static var dir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("H1Cache", isDirectory: true)
    }

    private static func file(_ key: String) -> URL {
        let hash = SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent(hash + ".json")
    }

    static func save<T: Encodable>(_ value: T, key: String) {
        let url = file(key)
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(value) {
                try? data.write(to: url, options: [.atomic, .completeFileProtection])
            }
        }
    }

    static func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: dir)
        URLCache.shared.removeAllCachedResponses()
    }

    static func sizeBytes() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let own = files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return own + URLCache.shared.currentDiskUsage
    }
}

/// Kaydedilen (yer imi eklenen) raporlar — Application Support'ta kalıcı tutulur.
@MainActor
@Observable
final class BookmarkStore {
    private(set) var items: [HacktivityItem] = [] {
        didSet { ids = Set(items.map(\.id)) }
    }
    /// Hızlı "favori mi?" kontrolü (her satırda listeyi taramamak için).
    private(set) var ids: Set<String> = []

    private var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("bookmarks.json")
    }

    init() {
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([HacktivityItem].self, from: data) {
            items = saved
            ids = Set(saved.map(\.id))   // init içinde didSet çalışmaz
        }
    }

    func contains(_ item: HacktivityItem) -> Bool { ids.contains(item.id) }

    func toggle(_ item: HacktivityItem) {
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: i)
        } else {
            items.insert(item, at: 0)
        }
        persist()
    }

    func remove(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
        persist()
    }

    private func persist() {
        let snapshot = items
        let url = url
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: url, options: [.atomic, .completeFileProtection]) }
        }
    }
}
