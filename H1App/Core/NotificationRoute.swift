import Foundation
import Observation

/// Bildirime dokununca açılacak yer. Bildirimin userInfo'suna JSON olarak gömülür.
enum NotificationRoute: Codable, Hashable {
    case myReport(id: String)
    case hacktivity(HacktivityItem)
    case program(handle: String, name: String)
    case tab(Int)          // özet bildirimler: ilgili sekme

    static let userInfoKey = "route"

    var userInfo: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [Self.userInfoKey: data]
    }

    init?(userInfo: [AnyHashable: Any]) {
        guard let data = userInfo[Self.userInfoKey] as? Data,
              let route = try? JSONDecoder().decode(NotificationRoute.self, from: data) else { return nil }
        self = route
    }
}

enum AppTab: Int {
    case profile = 0, reports = 1, programs = 2, settings = 3
}

/// Dokunulan bildirimi arayüze taşır. App kapalıyken dokunulduysa açılışta bekler;
/// kilit ekranı veya giriş ekranı açıkken de bekler, sonra açılır.
@MainActor
@Observable
final class NotificationRouter {
    static let shared = NotificationRouter()
    var pending: NotificationRoute?
}

/// Sheet için kimlikli sarmalayıcı (aynı rapora iki kez dokunulsa da yeniden açılır).
struct PresentedRoute: Identifiable {
    let id = UUID()
    let route: NotificationRoute
}
