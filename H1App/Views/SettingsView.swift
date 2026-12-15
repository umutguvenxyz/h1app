import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(BookmarkStore.self) private var bookmarks
    @AppStorage(CountryHackers.key) private var hackersRaw = "{}"
    @AppStorage(SettingsKey.feedCountry) private var country = Countries.deviceRegion
    @AppStorage(SettingsKey.theme) private var theme: AppTheme = .dark
    @AppStorage(AppLanguage.key, store: AppLanguage.store) private var language = AppLanguage.current.rawValue
    @AppStorage(SettingsKey.accent) private var accent: AccentChoice = .h1
    @AppStorage(SettingsKey.lock) private var lockEnabled = false
    @AppStorage(SettingsKey.defaultScope) private var defaultScope: FeedScope = .world
    @AppStorage(SettingsKey.sort) private var sort: HacktivitySort = .disclosed
    @AppStorage(SettingsKey.disclosedOnly) private var disclosedOnly = true
    @AppStorage(SettingsKey.pageSize) private var pageSize = 25
    @AppStorage(SettingsKey.profileUsername) private var profileUsername = ""

    @State private var editingList = false
    @State private var pickingCountry = false
    @State private var confirmLogout = false
    @State private var cacheSize = 0
    @State private var lockError: String?
    @Environment(FollowStore.self) private var follows
    @State private var notifyReports = ReportWatcher.isEnabled
    @State private var notifyHacktivity = HacktivityWatcher.isEnabled
    @State private var notifyPrograms = ProgramWatcher.isEnabled
    @State private var notifyNewPrograms = ProgramDiscovery.isEnabled
    @Environment(ReadStore.self) private var reads
    @AppStorage(HacktivityWatcher.sourceKey) private var hvSource: HacktivityWatcher.Source = .followed
    @AppStorage(HacktivityWatcher.severityKey) private var hvSeverity: HacktivityWatcher.MinSeverity = .high
    @State private var notifyDenied = false
    @State private var checking = false
    @State private var checkResult: String?
    @State private var bgRefreshOff = false
    @State private var statusTick = Date()

    /// Hangi raporlar için bildirim geleceğini açıkça söyler (çoğu rapor bu filtreye takılır).
    private var hacktivityScopeHint: String {
        let src: String
        switch hvSource {
        case .global: src = L("Hacktivity'deki tüm raporlar")
        case .followed: src = LF("Yalnızca takip ettiğin %@ programın raporları", "\(follows.items.count)")
        case .country: src = L("Yalnızca ülke listendeki araştırmacıların raporları")
        }
        let sev = hvSeverity == .any ? L("her önem derecesi") : LF("yalnızca %@", hvSeverity.label)
        return "ℹ️ " + src + " · " + sev
    }

    private var hacktivityStatus: String? {
        _ = statusTick
        guard let date = UserDefaults.standard.object(forKey: HacktivityWatcher.lastCheckKey) as? Date else {
            return L("Henüz kontrol yapılmadı")
        }
        let when = date.formatted(.relative(presentation: .named))
        switch UserDefaults.standard.integer(forKey: HacktivityWatcher.lastResultKey) {
        case -1: return LF("Son kontrol %@ · bağlantı hatası", when)
        case -2: return LF("Son kontrol %@ · kaynak boş", when)
        case 0: return LF("Son kontrol %@ · yeni rapor yok", when)
        case let n: return LF("Son kontrol %@ · %@ yeni rapor bildirildi", when, "\(n)")
        }
    }

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        LabeledContent(L("Giriş yapılan hesap"), value: app.credentials?.username ?? "—")
                        TextField(L("HackerOne kullanıcı adı (otomatik)"), text: $profileUsername)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text(L("Hesap"))
                    } footer: {
                        Text(L("Boş bırakırsan raporlarından otomatik bulunur. Profil linkleri için farklı bir kullanıcı adı göstermek istersen buraya yaz."))
                    }

                    Section(L("Görünüm")) {
                        Picker(L("Dil"), selection: $language) {
                            ForEach(AppLanguage.allCases) { lang in
                                Text("\(lang.flag) \(lang.nativeName)").tag(lang.rawValue)
                            }
                        }
                        Picker(L("Tema"), selection: $theme) {
                            ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        VStack(alignment: .leading, spacing: 10) {
                            Text(L("Vurgu rengi"))
                            HStack(spacing: 14) {
                                ForEach(AccentChoice.allCases) { c in
                                    Button {
                                        accent = c
                                    } label: {
                                        Circle()
                                            .fill(c.color)
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                if accent == c {
                                                    Image(systemName: "checkmark")
                                                        .font(.caption.bold())
                                                        .foregroundStyle(.white)
                                                }
                                            }
                                            .overlay(Circle().strokeBorder(.primary.opacity(accent == c ? 0.4 : 0), lineWidth: 2).padding(-4))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(c.label)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .sensoryFeedback(.selection, trigger: accent)
                    }

                    Section {
                        Toggle(isOn: Binding(
                            get: { lockEnabled },
                            set: { newValue in Task { await setLock(newValue) } }
                        )) {
                            Label(LF("%@ ile kilitle", "\(Biometrics.label)"), systemImage: "faceid")
                        }
                        if let lockError {
                            Text(lockError).font(.caption).foregroundStyle(.red)
                        }
                    } header: {
                        Text(L("Güvenlik"))
                    } footer: {
                        Text(L("Açıkken uygulama her arka plandan dönüşte kilitlenir. API token'ın zaten Keychain'de şifreli saklanıyor."))
                    }

                    Section {
                        Toggle(isOn: Binding(get: { notifyReports }, set: { v in Task { await setWatcher(.reports, v) } })) {
                            Label(L("Raporlarım"), systemImage: "bell.badge")
                        }
                        Toggle(isOn: Binding(get: { notifyHacktivity }, set: { v in Task { await setWatcher(.hacktivity, v) } })) {
                            Label(L("Yeni açıklanan raporlar"), systemImage: "newspaper")
                        }
                        if notifyHacktivity {
                            Picker(L("Kaynak"), selection: $hvSource) {
                                ForEach(HacktivityWatcher.Source.allCases) { Text($0.label).tag($0) }
                            }
                            Picker(L("En az önem derecesi"), selection: $hvSeverity) {
                                ForEach(HacktivityWatcher.MinSeverity.allCases) { Text($0.label).tag($0) }
                            }
                            if hvSource == .followed && follows.items.isEmpty {
                                Text(L("Henüz program takip etmiyorsun. Programlar sekmesinde bir programı açıp 🔔 ile takip et."))
                                    .font(.caption).foregroundStyle(.orange)
                            }
                            if hvSource == .country && (CountryHackers.decode(hackersRaw)[country] ?? []).isEmpty {
                                Text(L("Ülke listen boş. Raporlar sekmesinde ülke akışına araştırmacı ekle."))
                                    .font(.caption).foregroundStyle(.orange)
                            }
                            Text(hacktivityScopeHint)
                                .font(.caption).foregroundStyle(.secondary)
                            if let status = hacktivityStatus {
                                Text(status).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Toggle(isOn: Binding(get: { notifyNewPrograms }, set: { v in Task { await setWatcher(.newPrograms, v) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(L("Yeni programlar ve davetler"), systemImage: "sparkles")
                                Text(L("Program listene yeni bir özel program ya da yeni açılan bir program düşünce"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Toggle(isOn: Binding(get: { notifyPrograms }, set: { v in Task { await setWatcher(.programs, v) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label(L("Takip ettiğim programlar"), systemImage: "scope")
                                Text(LF("%@ / %@ program · kapsam ve duyurular", "\(follows.items.count)", "\(FollowStore.maxCount)"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        if bgRefreshOff && (notifyReports || notifyHacktivity || notifyPrograms || notifyNewPrograms) {
                            Button(L("Arka Planda Yenileme kapalı — app kapalıyken kontrol yapılamaz. Aç")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                            .font(.footnote).tint(.orange)
                        }
                        if notifyDenied {
                            Button(L("Bildirim izni kapalı — iOS Ayarları'nı aç")) {
                                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                            }
                            .font(.footnote)
                        }
                        if notifyReports || notifyHacktivity || notifyPrograms || notifyNewPrograms {
                            Button(L("Test bildirimi gönder")) { Task { await Watchers.sendTest() } }
                            Button {
                                Task {
                                    checking = true
                                    let n = await Task { await Watchers.runAll(manual: true) }.value
                                    checking = false
                                    checkResult = n == 0 ? L("Değişiklik yok") : LF("%@ değişiklik bildirildi", "\(n)")
                                    statusTick = Date()
                                }
                            } label: {
                                HStack {
                                    Text(L("Şimdi kontrol et"))
                                    Spacer()
                                    if checking { ProgressView() } else if let checkResult { Text(checkResult).foregroundStyle(.secondary) }
                                }
                            }
                            .disabled(checking)
                        }
                    } header: {
                        Text(L("Bildirimler"))
                    } footer: {
                        Text(L("Aynı anda çok sayıda değişiklik olursa tek tek değil, tek bir özet bildirim gelir. App açıkken 5 dakikada bir kontrol edilir. App kapalıyken ne zaman kontrol edileceğine iOS karar verir; bildirimler gecikebilir. App'i uygulama değiştiriciden yukarı kaydırıp kapatırsan veya Düşük Güç Modu açıksa iOS arka planda hiç kontrol yapmaz."))
                    }

                    Section(L("Raporlar")) {
                        Picker(L("Açılış sekmesi"), selection: $defaultScope) {
                            Text(L("🌍 Global")).tag(FeedScope.world)
                            Text("\(Countries.flag(country)) \(Countries.name(country))").tag(FeedScope.country)
                            Text("★ " + L("Favoriler")).tag(FeedScope.favorites)
                        }
                        Picker(L("Varsayılan sıralama"), selection: $sort) {
                            ForEach(HacktivitySort.allCases) { Text($0.label).tag($0) }
                        }
                        Picker(L("Sayfa başına"), selection: $pageSize) {
                            Text("25").tag(25)
                            Text("50").tag(50)
                            Text("100").tag(100)
                        }
                        Toggle(L("Sadece açıklanan raporlar"), isOn: $disclosedOnly)
                    }

                    Section {
                        Button { pickingCountry = true } label: {
                            HStack {
                                Text(L("Ülke")).foregroundStyle(.primary)
                                Spacer()
                                Text("\(Countries.flag(country)) \(Countries.name(country))").foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        Button { editingList = true } label: {
                            HStack {
                                Text(L("Takip edilen araştırmacılar")).foregroundStyle(.primary)
                                Spacer()
                                Text("\((CountryHackers.decode(hackersRaw)[country] ?? []).count)").foregroundStyle(.secondary)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                    } header: {
                        Text(L("Ülke akışı"))
                    } footer: {
                        Text(L("Herhangi bir ülkeyi seçip o ülkenin araştırmacılarını takip edebilirsin. Her ülkenin listesi ayrı saklanır."))
                    }

                    Section {
                        LabeledContent(L("Önbellek"), value: Fmt.bytes(cacheSize))
                        LabeledContent(L("Favori rapor"), value: "\(bookmarks.items.count)")
                        if !reads.ids.isEmpty {
                            Button(LF("Okundu işaretlerini temizle (%@)", "\(reads.ids.count)")) { reads.clear() }
                        }
                        Button(L("Önbelleği temizle")) {
                            DiskCache.clear()
                            cacheSize = DiskCache.sizeBytes()
                        }
                    } header: {
                        Text(L("Veri"))
                    } footer: {
                        Text(L("Önbellek, uygulamanın açılışta verileri anında göstermesini sağlar. Favorilerin silinmez."))
                    }

                    Section {
                        LabeledContent(L("Sürüm"), value: version)
                        LabeledContent(L("API"), value: "Salt okunur · 600 istek/dk")
                        Link(destination: URL(string: "https://api.hackerone.com/getting-started-hacker-api/")!) {
                            Label(L("Hacker API belgeleri"), systemImage: "book")
                        }
                    } header: {
                        Text(L("Hakkında"))
                    } footer: {
                        Text(L("Sıralama (leaderboard) ve kullanıcı profili için resmi API uç noktası yok. Profil istatistikleri kendi raporlarından hesaplanır."))
                    }

                    Section {
                        Button(L("Çıkış yap"), role: .destructive) { confirmLogout = true }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .h1Background()
            .navigationTitle(L("Ayarlar"))
            .onAppear {
                cacheSize = DiskCache.sizeBytes()
                bgRefreshOff = UIApplication.shared.backgroundRefreshStatus != .available
                statusTick = Date()
            }
            .onChange(of: hvSource) { _, _ in HacktivityWatcher.reset() }
            .onChange(of: hvSeverity) { _, _ in HacktivityWatcher.reset() }
            .sheet(isPresented: $editingList) { HackerListEditor(country: country) }
            .sheet(isPresented: $pickingCountry) { CountryPickerView(selection: $country) }
            .confirmationDialog(L("Token ve önbellek bu cihazdan silinecek."), isPresented: $confirmLogout, titleVisibility: .visible) {
                Button(L("Çıkış yap"), role: .destructive) { follows.clear(); app.logout() }
            }
        }
    }

    private enum WatcherKind { case reports, hacktivity, programs, newPrograms }

    private func setWatcher(_ kind: WatcherKind, _ on: Bool) async {
        notifyDenied = false
        if on {
            guard await Notifier.requestPermission() else {
                notifyDenied = true
                return
            }
        }
        switch kind {
        case .reports:
            ReportWatcher.isEnabled = on
            ReportWatcher.reset()
            notifyReports = on
        case .hacktivity:
            HacktivityWatcher.isEnabled = on
            HacktivityWatcher.reset()
            notifyHacktivity = on
        case .programs:
            ProgramWatcher.isEnabled = on
            notifyPrograms = on
        case .newPrograms:
            // Bilinen liste program listesi her yüklendiğinde güncellenir; açınca eski programlar için bildirim gelmez.
            ProgramDiscovery.isEnabled = on
            notifyNewPrograms = on
        }
        if on {
            // İlk çalıştırma yalnızca temel durumu kaydeder; eski şeyler için bildirim gelmez.
            _ = await Task { await Watchers.runAll(manual: true) }.value
        }
        Watchers.schedule()
    }

    /// Kilidi açmadan/kapatmadan önce kimlik doğrula (kapatmayı başkası yapamasın).
    private func setLock(_ enabled: Bool) async {
        lockError = nil
        guard Biometrics.isAvailable else {
            lockError = L("Bu cihazda Face ID / şifre ayarlı değil.")
            return
        }
        let ok = await Biometrics.authenticate(reason: enabled ? L("Uygulama kilidini etkinleştir") : L("Uygulama kilidini kapat"))
        if ok { lockEnabled = enabled } else { lockError = L("Doğrulama başarısız.") }
    }
}
