import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class AppState {
    private(set) var credentials: H1Credentials?
    private(set) var api: H1API?

    init() {
        if let saved = Keychain.load() {
            credentials = saved
            api = H1API(credentials: saved)
        }
    }

    /// Bilgileri tek bir hafif istekle doğrular, sonra Keychain'e kaydeder.
    func login(username: String, token: String) async throws {
        let creds = H1Credentials(
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            token: token.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let client = H1API(credentials: creds)
        _ = try await client.myReports(page: 1, size: 1)
        Keychain.save(creds)
        credentials = creds
        api = client
    }

    func logout() {
        Keychain.delete()
        DiskCache.clear()
        WidgetSnapshot.clear()
        Watchers.resetAll()
        ReportMemoryCache.shared.clear()
        UserDefaults.standard.removeObject(forKey: "follow.programs")
        UserDefaults.standard.removeObject(forKey: ReadStore.key)
        WidgetCenter.shared.reloadAllTimelines()
        credentials = nil
        api = nil
    }
}
