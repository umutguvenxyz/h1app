import SwiftUI

enum FeedScope: String, CaseIterable, Identifiable {
    case world
    case country
    case favorites
    var id: String { rawValue }
}

enum HacktivitySort: String, CaseIterable, Identifiable {
    case latest = "-latest_disclosable_activity_at"
    case disclosed = "-disclosed_at"
    case bounty = "-total_awarded_amount"
    case votes = "-votes"
    var id: String { rawValue }

    var label: String {
        switch self {
        case .latest: return L("Son aktivite")
        case .disclosed: return L("Açıklanma tarihi")
        case .bounty: return L("En yüksek ödül")
        case .votes: return L("En çok oy")
        }
    }
}

struct HacktivityView: View {
    @AppStorage(CountryHackers.key) private var hackersRaw = "{}"
    @AppStorage(SettingsKey.feedCountry) private var country = Countries.deviceRegion
    @AppStorage(SettingsKey.disclosedOnly) private var disclosedOnly = true
    @AppStorage(SettingsKey.sort) private var sort: HacktivitySort = .disclosed
    @AppStorage(SettingsKey.pageSize) private var pageSize = 25
    @Environment(BookmarkStore.self) private var bookmarks
    @State private var scope: FeedScope
    @State private var filter = HacktivityFilter()
    @State private var showingFilters = false
    @State private var searchText = ""
    @State private var submittedSearch = ""
    @State private var editingList = false
    @State private var pickingCountry = false

    init() {
        let saved = UserDefaults.standard.string(forKey: SettingsKey.defaultScope) ?? ""
        _scope = State(initialValue: FeedScope(rawValue: saved) ?? .world)
    }

    private var countryUsers: [String] { CountryHackers.decode(hackersRaw)[country] ?? [] }

    private var fullQuery: String {
        var parts: [String] = []
        if disclosedOnly { parts.append("disclosed:true") }
        parts.append(contentsOf: filter.clauses)
        if scope == .country, !countryUsers.isEmpty {
            parts.append("(" + countryUsers.map { "reporter:\($0)" }.joined(separator: " OR ") + ")")
        }
        let s = submittedSearch.trimmingCharacters(in: .whitespaces)
        if !s.isEmpty { parts.append("(\(s))") }
        return parts.joined(separator: " AND ")
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker(L("Kapsam"), selection: $scope) {
                    Text(L("🌍 Global")).tag(FeedScope.world)
                    Text("\(Countries.flag(country)) \(Countries.name(country))").tag(FeedScope.country)
                    Text("★ " + L("Favoriler")).tag(FeedScope.favorites)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 10)

                if scope == .country {
                    countryBar
                        .padding(.horizontal)
                        .padding(.bottom, 10)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if scope != .favorites {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { showingFilters = true } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "line.3.horizontal.decrease")
                                Text(L("Filtreler"))
                                if filter.activeCount > 0 {
                                    Text("\(filter.activeCount)")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .frame(minWidth: 18, minHeight: 18)
                                        .background(Color.accentColor, in: Circle())
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(filter.activeCount > 0 ? AnyShapeStyle(Color.accentColor.opacity(0.22)) : AnyShapeStyle(.fill.tertiary), in: Capsule())
                            .foregroundStyle(filter.activeCount > 0 ? Color.accentColor : .primary)
                        }
                        .buttonStyle(.plain)

                        ForEach(["critical", "high", "medium", "low"], id: \.self) { s in
                            FilterChip(title: s.capitalized, selected: filter.severities.contains(s), color: SeverityBadge.color(s)) {
                                if filter.severities.contains(s) { filter.severities.remove(s) } else { filter.severities.insert(s) }
                            }
                        }

                        ForEach(WeaknessType.all.filter { filter.weaknesses.contains($0.id) }) { w in
                            FilterChip(title: w.label + "  ✕", selected: true) { filter.weaknesses.remove(w.id) }
                        }

                        if !filter.isEmpty {
                            Button { withAnimation(.snappy) { filter = HacktivityFilter() } } label: {
                                Label(L("Temizle"), systemImage: "xmark")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)
                }
                .padding(.bottom, 6)
                .sensoryFeedback(.selection, trigger: filter)
                }

                if scope == .favorites {
                    FavoritesList(search: searchText)
                } else if scope == .country && countryUsers.isEmpty {
                    ContentUnavailableView {
                        Label(LF("%@ listesi boş", "\(Countries.name(country))"), systemImage: "person.3")
                    } description: {
                        Text(L("HackerOne API'si ülkeye göre filtrelemeye izin vermiyor. Takip etmek istediğin araştırmacıları ekle; bu akış onların raporlarını gösterir."))
                    } actions: {
                        Button(L("Araştırmacı ekle")) { editingList = true }.buttonStyle(.borderedProminent)
                        Button(L("Başka ülke seç")) { pickingCountry = true }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    HacktivityFeed(query: fullQuery, sort: sort.rawValue, pageSize: pageSize)
                        .id(fullQuery + "|" + sort.rawValue + "|\(pageSize)")
                }
            }
            .animation(.snappy, value: scope)
            .background(Theme.background)
            .navigationTitle(L("Hacktivity"))
            .navigationDestination(for: HacktivityItem.self) { HacktivityDetailView(item: $0) }
            .searchable(text: $searchText, prompt: L("Ara: XSS, SSRF, cwe:IDOR…"))
            .onSubmit(of: .search) { submittedSearch = searchText }
            .onChange(of: searchText) { _, new in if new.isEmpty { submittedSearch = "" } }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        WeaknessLibraryView()
                    } label: {
                        Image(systemName: "books.vertical")
                    }
                    .accessibilityLabel(L("Zafiyet kütüphanesi"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(L("Sıralama"), selection: $sort) {
                            ForEach(HacktivitySort.allCases) { Text($0.label).tag($0) }
                        }
                        Toggle(L("Sadece açıklananlar"), isOn: $disclosedOnly)
                        Divider()
                        Button(L("Ülke değiştir"), systemImage: "globe") { pickingCountry = true }
                        Button(LF("%@ listesini düzenle", "\(Countries.name(country))"), systemImage: "person.3") { editingList = true }
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .sheet(isPresented: $editingList) { HackerListEditor(country: country) }
            .sheet(isPresented: $pickingCountry) { CountryPickerView(selection: $country) }
            .sheet(isPresented: $showingFilters) { HacktivityFilterSheet(filter: $filter) }
            .onChange(of: country) { _, _ in scope = .country }
        }
    }

    /// Seçili ülke kartı: bayrak, ad, takip edilen kişi sayısı ve hızlı eylemler.
    private var countryBar: some View {
        HStack(spacing: 12) {
            Text(Countries.flag(country))
                .font(.system(size: 30))
                .frame(width: 44, height: 44)
                .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 2) {
                Text(Countries.name(country)).font(.subheadline.weight(.semibold))
                Text(countryUsers.isEmpty ? L("Henüz kimse takip edilmiyor") : LF("%@ araştırmacı takip ediliyor", "\(countryUsers.count)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button { editingList = true } label: {
                Image(systemName: "person.badge.plus")
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.15), in: Circle())
            }
            .accessibilityLabel(L("Listeyi düzenle"))
            Button { pickingCountry = true } label: {
                Image(systemName: "globe")
                    .frame(width: 34, height: 34)
                    .background(Color.accentColor.opacity(0.15), in: Circle())
            }
            .accessibilityLabel(L("Ülke değiştir"))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .padding(10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border.opacity(0.5), lineWidth: 0.5))
    }
}

struct HacktivityFeed: View {
    let query: String
    let sort: String
    var pageSize: Int = 25

    @Environment(AppState.self) private var app
    @Environment(BookmarkStore.self) private var bookmarks
    @State private var items: [HacktivityItem] = []
    @State private var page = 1
    @State private var hasNext = true
    @State private var loading = false
    @State private var showingCached = false
    @State private var error: String?
    @State private var safariURL: URL?

    private var cacheKey: String { "feed|\(query)|\(sort)" }

    var body: some View {
        List {
            Group {
                // Favorilenen raporlar ana akışta gösterilmez; Favoriler sekmesinde durur.
                let saved = bookmarks.ids
                let visible = items.filter { !saved.contains($0.id) }
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, item in
                    NavigationLink { HacktivityDetailView(item: item) } label: { HacktivityRow(item: item) }
                        .onAppear {
                            // Listenin sonuna 5 öğe kala sonraki sayfayı önceden yükle
                            if index >= visible.count - 5 && !showingCached { Task { await loadMore() } }
                        }
                        .swipeActions(edge: .trailing) {
                            Button {
                                withAnimation { bookmarks.toggle(item) }
                            } label: {
                                Label(L("Favori"), systemImage: "star.fill")
                            }
                            .tint(.yellow)
                        }
                        .contextMenu {
                            Button(L("Favorilere ekle"), systemImage: "star") {
                                withAnimation { bookmarks.toggle(item) }
                            }
                            if let url = item.url {
                                ShareLink(item: url) { Label(L("Paylaş"), systemImage: "square.and.arrow.up") }
                                Button(L("Safari'de aç"), systemImage: "safari") { safariURL = url }
                            }
                        }
                }
                if loading {
                    HStack { Spacer(); ProgressView(); Spacer() }.listRowSeparator(.hidden)
                }
                if let error {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(error).foregroundStyle(.red).font(.footnote)
                        Button(L("Tekrar dene")) { Task { await loadMore() } }
                    }
                }
                if !loading && visible.isEmpty && error == nil && !hasNext {
                    ContentUnavailableView(L("Sonuç yok"), systemImage: "tray")
                        .listRowSeparator(.hidden)
                }
            }
            .listRowBackground(Theme.background)
        }
        .h1Background()
        .listStyle(.plain)
        .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
        .task {
            // Önbellekten gösterilen ya da hiç yüklenmemiş liste tazelenir.
            guard items.isEmpty || showingCached else { return }
            if items.isEmpty, let cached = DiskCache.load([HacktivityItem].self, key: cacheKey), !cached.isEmpty {
                items = cached
                showingCached = true
            }
            await Task { await reload() }.value
        }
        .refreshable { await Task { await reload() }.value }
    }

    private func reload() async {
        guard let api = app.api, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let result = try await api.hacktivity(query: query, sort: sort, page: 1, size: pageSize)
            items = result.items
            hasNext = result.hasNext && !result.items.isEmpty
            page = 2
            error = nil
            showingCached = false
            DiskCache.save(result.items, key: cacheKey)
        } catch is CancellationError {
            // İptal: hata gösterme.
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadMore() async {
        guard let api = app.api, hasNext, !loading else { return }
        if items.isEmpty { return await reload() }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let result = try await api.hacktivity(query: query, sort: sort, page: page, size: pageSize)
            let existing = Set(items.map(\.id))
            items += result.items.filter { !existing.contains($0.id) }
            hasNext = result.hasNext && !result.items.isEmpty
            page += 1
        } catch is CancellationError {
            // İptal: hata gösterme.
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct HacktivityRow: View {
    let item: HacktivityItem
    var saved = false
    @Environment(ProgramDirectory.self) private var directory
    @Environment(ReadStore.self) private var reads

    var body: some View {
        let read = reads.isRead(item.id)
        HStack(alignment: .top, spacing: 12) {
            CompanyLogo(url: directory.logo(handle: item.programHandle))
                .opacity(read ? 0.5 : 1)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 4) {
                    Text(item.programName ?? "—").fontWeight(.semibold)
                    Text("·")
                    Text(Fmt.relative(item.disclosedAt ?? item.submittedAt))
                    Spacer(minLength: 4)
                    if saved { Image(systemName: "bookmark.fill").foregroundStyle(.orange) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if !read {
                        Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                            .accessibilityLabel(L("Okunmadı"))
                    }
                    Text(item.title)
                        .font(.subheadline.weight(read ? .regular : .semibold))
                        .foregroundStyle(read ? .secondary : .primary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 6) {
                    SeverityBadge(rating: item.severity)
                    if let b = item.bounty, b > 0 { Chip(text: Fmt.money(b, currency: item.currency), systemImage: "dollarsign") }
                    if item.votes > 0 { Chip(text: "\(item.votes)", systemImage: "arrow.up") }
                    Spacer(minLength: 4)
                    if let r = item.reporterUsername {
                        Text("@\(r)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

struct HacktivityDetailView: View {
    let item: HacktivityItem
    @Environment(AppState.self) private var app
    @Environment(BookmarkStore.self) private var bookmarks
    @AppStorage(SettingsKey.profileUsername) private var usernameOverride = ""
    @Environment(ReadStore.self) private var reads
    @State private var safariURL: URL?

    /// Rapor bana aitse tam içeriği API'den okunabilir; başkasınınki için API yalnızca özet verir.
    private var isMine: Bool {
        guard let r = item.reporterUsername?.lowercased() else { return false }
        let mine = [usernameOverride, app.credentials?.username ?? ""].map { $0.lowercased() }.filter { !$0.isEmpty }
        return mine.contains(r)
    }

    var body: some View {
        List {
            Group {
                Section {
                    Text(item.title).font(.headline)
                    HStack {
                        SeverityBadge(rating: item.severity)
                        if let s = item.substate { Chip(text: Fmt.stateLabel(s)) }
                        if item.disclosed { Chip(text: "Disclosed", systemImage: "eye") }
                    }
                }
                if let summary = item.summary {
                    Section {
                        Text(summary).font(.callout).textSelection(.enabled)
                    } header: {
                        Text(L("Özet"))
                    } footer: {
                        Text(L("HackerOne API'si başkalarının raporları için yalnızca bu özeti verir; tam metin HackerOne sayfasında okunur."))
                    }
                }
                Section(L("Detaylar")) {
                    LabeledContent(L("Rapor #"), value: item.id)
                    if let r = item.reporterUsername {
                        NavigationLink {
                            HacktivityFeed(query: "reporter:\(r) AND disclosed:true", sort: "-disclosed_at")
                                .navigationTitle("@\(r)")
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            LabeledContent(L("Araştırmacı"), value: "@\(r)")
                        }
                    }
                    if let p = item.programName {
                        NavigationLink {
                            // team: alanı programın ADINI bekler (büyük/küçük harfe duyarlı), handle'ı değil.
                            HacktivityFeed(query: "team:\(HacktivityFilter.quote(p)) AND disclosed:true", sort: "-disclosed_at")
                                .navigationTitle(p)
                                .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            LabeledContent(L("Program"), value: p)
                        }
                    }
                    if let b = item.bounty, b > 0 { LabeledContent(L("Ödül"), value: Fmt.money(b, currency: item.currency)) }
                    LabeledContent(L("Oy"), value: "\(item.votes)")
                    if let c = item.cwe { LabeledContent(L("CWE"), value: c) }
                    if !item.cveIds.isEmpty { LabeledContent(L("CVE"), value: item.cveIds.joined(separator: ", ")) }
                    if item.submittedAt != nil { LabeledContent(L("Gönderildi"), value: Fmt.date(item.submittedAt)) }
                    if item.disclosedAt != nil { LabeledContent(L("Açıklandı"), value: Fmt.date(item.disclosedAt)) }
                }
                Section {
                    if isMine {
                        NavigationLink {
                            ReportReaderView(reportID: item.id)
                        } label: {
                            Label(L("Raporumu app'te oku"), systemImage: "doc.text.magnifyingglass")
                        }
                    }
                    if let url = item.url {
                        Button { safariURL = url } label: { Label(L("Raporun tamamını HackerOne'da oku"), systemImage: "safari") }
                    }
                    if let r = item.reporterUsername, let url = URL(string: "https://hackerone.com/\(r)") {
                        Button { safariURL = url } label: { Label(LF("@%@ profili", "\(r)"), systemImage: "person") }
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .h1Background()
        .navigationTitle("#\(item.id)")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reads.mark(item.id) }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let url = item.url {
                    ShareLink(item: url)
                }
                Button {
                    bookmarks.toggle(item)
                } label: {
                    Image(systemName: bookmarks.contains(item) ? "star.fill" : "star")
                        .foregroundStyle(bookmarks.contains(item) ? Color.yellow : Color.accentColor)
                }
                .accessibilityLabel(bookmarks.contains(item) ? L("Favorilerden çıkar") : L("Favorilere ekle"))
                .sensoryFeedback(.selection, trigger: bookmarks.contains(item))
            }
        }
        .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
    }
}

/// Favoriler sekmesi: favorilenen raporlar (ana akışta görünmezler).
struct FavoritesList: View {
    var search: String = ""
    @Environment(BookmarkStore.self) private var bookmarks

    private var visible: [HacktivityItem] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return bookmarks.items }
        return bookmarks.items.filter {
            $0.title.localizedCaseInsensitiveContains(q)
                || ($0.programName ?? "").localizedCaseInsensitiveContains(q)
                || ($0.cwe ?? "").localizedCaseInsensitiveContains(q)
                || ($0.reporterUsername ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            Group {
                if !bookmarks.items.isEmpty {
                    Text(LF("%@ favori rapor", "\(bookmarks.items.count)"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .listRowSeparator(.hidden)
                }
                ForEach(visible) { item in
                    NavigationLink { HacktivityDetailView(item: item) } label: { HacktivityRow(item: item) }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                withAnimation { bookmarks.toggle(item) }
                            } label: {
                                Label(L("Favorilerden çıkar"), systemImage: "star.slash")
                            }
                        }
                }
            }
            .listRowBackground(Theme.background)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if bookmarks.items.isEmpty {
                ContentUnavailableView(L("Henüz favori yok"),
                                       systemImage: "star",
                                       description: Text(L("Bir raporu sola kaydırarak ya da rapor sayfasındaki yıldıza dokunarak favorilere ekleyebilirsin.")))
            } else if visible.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }
}
