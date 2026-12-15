import SwiftUI
import WidgetKit
import UserNotifications

/// Uygulama ön plandayken bildirimleri banner olarak göster.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    /// Bildirime dokunuldu: ilgili raporu/programı aç. App kapalıyken de çağrılır (açılışta).
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let route = NotificationRoute(userInfo: response.notification.request.content.userInfo) else { return }
        await MainActor.run { NotificationRouter.shared.pending = route }
    }
}

@main
struct H1AppApp: App {
    @State private var appState = AppState()
    @State private var bookmarks = BookmarkStore()
    @State private var directory = ProgramDirectory()
    @State private var follows = FollowStore()
    @State private var reads = ReadStore()

    init() {
        // Profil resimleri vb. için kalıcı görsel önbelleği (AsyncImage URLCache.shared kullanır).
        URLCache.shared = URLCache(memoryCapacity: 30 * 1024 * 1024, diskCapacity: 150 * 1024 * 1024)
        UIKitTint.apply()
        CountryHackers.migrateIfNeeded()
        // App açıkken gelen bildirimler de görünsün (varsayılan olarak iOS bunları gizler).
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(bookmarks)
                .environment(directory)
                .environment(follows)
                .environment(reads)
        }
        // Arka plan yenilemesi: raporlarını kontrol et, değişiklik varsa bildirim gönder.
        .backgroundTask(.appRefresh(Watchers.taskID)) {
            await Watchers.runAll()
            Watchers.schedule()
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(ProgramDirectory.self) private var directory
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(SettingsKey.theme) private var theme: AppTheme = .dark
    @AppStorage(SettingsKey.accent) private var accent: AccentChoice = .h1
    @AppStorage(SettingsKey.lock) private var lockEnabled = false
    @State private var locked = UserDefaults.standard.bool(forKey: SettingsKey.lock)
    @AppStorage(AppLanguage.key, store: AppLanguage.store) private var language = ""
    @State private var tab: AppTab = .profile
    @State private var presented: PresentedRoute?
    private let router = NotificationRouter.shared

    var body: some View {
        Group {
            if language.isEmpty {
                LanguagePickerView { chosen in
                    withAnimation { language = chosen.rawValue }
                }
            } else {
                main
                    .id(language)   // dil değişince bütün arayüzü yeniden kur
            }
        }
        .environment(\.locale, AppLanguage.current.locale)
        .preferredColorScheme(theme.scheme)
        .tint(accent.color)
        .onChange(of: language) { _, _ in WidgetCenter.shared.reloadAllTimelines() }
    }

    private var main: some View {
        ZStack {
            if app.api == nil {
                LoginView()
            } else {
                TabView(selection: $tab) {
                    ProfileView()
                        .tabItem { Label(L("Profil"), systemImage: "person.crop.circle") }
                        .tag(AppTab.profile)
                    HacktivityView()
                        .tabItem { Label(L("Raporlar"), systemImage: "globe") }
                        .tag(AppTab.reports)
                    ProgramsView()
                        .tabItem { Label(L("Programlar"), systemImage: "scope") }
                        .tag(AppTab.programs)
                    SettingsView()
                        .tabItem { Label(L("Ayarlar"), systemImage: "gearshape") }
                        .tag(AppTab.settings)
                }
                .sheet(item: $presented) { item in
                    RoutedView(route: item.route)
                }
            }

            if locked && lockEnabled && app.api != nil {
                LockView { withAnimation { locked = false } }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onAppear { UIKitTint.apply() }
        // Program listesi (logolar için): önbellekten yükle, eskiyse arka planda tazele.
        .task(id: app.credentials?.username) {
            guard let user = app.credentials?.username, let api = app.api else {
                directory.clear()
                return
            }
            await directory.restore(user: user)
            if directory.isStale {
                let dir = directory
                await Task { await dir.load(api: api) }.value
            }
        }
        // App açıkken yeni açıklanan raporları 5 dakikada bir kontrol et (arka plan görevi ön planda çalışmaz).
        .task(id: scenePhase == .active && app.api != nil) {
            guard scenePhase == .active, app.api != nil else { return }
            while !Task.isCancelled {
                await Task.detached { await Watchers.runForeground() }.value
                try? await Task.sleep(for: .seconds(5 * 60))
            }
        }
        .onChange(of: accent) { _, _ in UIKitTint.apply() }
        // Bildirime dokunma: kilit/giriş ekranı kalkınca da çalışsın diye her ilgili değişiklikte denenir.
        .onAppear { openPendingRoute() }
        .onChange(of: router.pending) { _, _ in openPendingRoute() }
        .onChange(of: locked) { _, _ in openPendingRoute() }
        .onChange(of: app.api != nil) { _, _ in openPendingRoute() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                if lockEnabled { locked = true }
                Watchers.schedule()
            }
        }
    }
}

extension RootView {
    /// Bekleyen bildirim yönlendirmesini, arayüz hazırsa açar.
    fileprivate func openPendingRoute() {
        guard let route = router.pending,
              app.api != nil, !language.isEmpty,
              !(locked && lockEnabled) else { return }
        router.pending = nil
        if case .tab(let raw) = route {
            presented = nil
            tab = AppTab(rawValue: raw) ?? .profile
            return
        }
        if presented != nil {
            // Açık bir bildirim sayfası varsa önce kapat, sonra yenisini aç (iki sheet aynı anda açılamaz).
            presented = nil
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450))
                presented = PresentedRoute(route: route)
            }
        } else {
            presented = PresentedRoute(route: route)
        }
    }
}

/// Bildirimden açılan sayfa: kendi gezinme yığını ve Kapat düğmesiyle.
struct RoutedView: View {
    let route: NotificationRoute
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("Kapat")) { dismiss() }
                    }
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .myReport(let id):
            ReportReaderView(reportID: id)
        case .hacktivity(let item):
            HacktivityDetailView(item: item)
        case .program(let handle, let name):
            RoutedProgramView(handle: handle, name: name)
        case .tab:
            EmptyView()
        }
    }
}

/// Program sayfası: program listesi henüz yüklenmediyse önce yükler.
struct RoutedProgramView: View {
    let handle: String
    let name: String
    @Environment(AppState.self) private var app
    @Environment(ProgramDirectory.self) private var directory
    @State private var tried = false

    var body: some View {
        if let program = directory.program(handle: handle) {
            ProgramDetailView(program: program)
        } else if !tried || directory.loading {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(name)
                .task {
                    if directory.programs.isEmpty, let api = app.api {
                        let dir = directory
                        await Task { await dir.load(api: api) }.value
                    }
                    tried = true
                }
        } else {
            ContentUnavailableView(name, systemImage: "scope",
                                   description: Text(L("Program bulunamadı. Artık katılımcısı olmayabilirsin.")))
        }
    }
}

struct LockView: View {
    let onUnlock: () -> Void
    @State private var failed = false

    var body: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                Text(L("H1 kilitli")).font(.title2.bold())
                if failed {
                    Text(L("Doğrulama başarısız")).font(.footnote).foregroundStyle(.secondary)
                }
                Button {
                    Task { await unlock() }
                } label: {
                    Label(LF("%@ ile aç", "\(Biometrics.label)"), systemImage: "faceid")
                        .padding(.horizontal, 8)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task { await unlock() }
    }

    private func unlock() async {
        if await Biometrics.authenticate(reason: L("H1 uygulamasının kilidini aç")) {
            onUnlock()
        } else {
            failed = true
        }
    }
}
