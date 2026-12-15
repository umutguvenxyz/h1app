import SwiftUI

enum ProgramSort: String, CaseIterable, Identifiable {
    case name, myReports, myEarnings, newest
    var id: String { rawValue }
    var label: String {
        switch self {
        case .name: return L("Ada göre")
        case .myReports: return L("Rapor sayıma göre")
        case .myEarnings: return L("Kazancıma göre")
        case .newest: return L("En yeni")
        }
    }
}

struct ProgramsView: View {
    @Environment(AppState.self) private var app
    @Environment(ProgramDirectory.self) private var directory
    @Environment(FollowStore.self) private var follows
    @State private var search = ""
    @State private var sort: ProgramSort = .name
    @State private var filter = ProgramFilter()
    @State private var showingFilters = false

    /// Filtrele + sırala. Gövdede bir kez hesaplanır.
    /// Arama varken sonuçlar alakaya göre sıralanır: "tik" → önce TikTok, sonra adında "tik" geçenler.
    private func compute() -> (list: [Program], hiddenByFilter: Int) {
        let q = ProgramSearch.normalize(search)
        guard !q.isEmpty else {
            return (sorted(directory.programs.filter { filter.matches($0, isFollowed: follows.isFollowing) }), 0)
        }
        var hits: [(Program, Int)] = []
        var hidden = 0
        for p in directory.programs {
            guard let score = ProgramSearch.score(p, query: q) else { continue }
            if filter.matches(p, isFollowed: follows.isFollowing) {
                hits.append((p, score))
            } else {
                hidden += 1
            }
        }
        hits.sort { a, b in
            a.1 != b.1 ? a.1 < b.1 : a.0.name.localizedCaseInsensitiveCompare(b.0.name) == .orderedAscending
        }
        return (hits.map(\.0), hidden)
    }

    private func sorted(_ input: [Program]) -> [Program] {
        var list = input
        switch sort {
        case .name: list.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .myReports: list.sort { ($0.reportsForUser, $1.name) > ($1.reportsForUser, $0.name) }
        case .myEarnings: list.sort { ($0.bountyEarnedForUser, $1.name) > ($1.bountyEarnedForUser, $0.name) }
        case .newest: list.sort { ($0.startedAcceptingAt ?? .distantPast) > ($1.startedAcceptingAt ?? .distantPast) }
        }
        return list
    }

    var body: some View {
        let result = compute()
        let list = result.list
        NavigationStack {
            VStack(spacing: 0) {
                chipBar
                List {
                    Group {
                        if !directory.programs.isEmpty {
                            Text(LF("%@ program", "\(list.count)"))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .listRowSeparator(.hidden)
                        }
                        if result.hiddenByFilter > 0 {
                            Button {
                                withAnimation(.snappy) { filter = ProgramFilter(); filter.submission = .any }
                            } label: {
                                Label(LF("Filtreler %@ sonucu gizliyor — hepsini göster", "\(result.hiddenByFilter)"),
                                      systemImage: "eye.slash")
                                    .font(.footnote.weight(.semibold))
                            }
                            .listRowSeparator(.hidden)
                        }
                        if directory.programs.isEmpty && directory.loading {
                            ForEach(0..<8, id: \.self) { _ in ProgramRowSkeleton() }
                        }
                        ForEach(list) { p in
                            NavigationLink(value: p) { ProgramRow(program: p) }
                        }
                        if let error = directory.error {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(error).font(.footnote).foregroundStyle(.red)
                                Button(L("Tekrar dene")) { Task { await runLoad() } }
                            }
                        }
                    }
                    .listRowBackground(Theme.background)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .overlay {
                    if !directory.programs.isEmpty && list.isEmpty && result.hiddenByFilter == 0 {
                        ContentUnavailableView {
                            Label(L("Sonuç yok"), systemImage: "line.3.horizontal.decrease.circle")
                        } description: {
                            Text(search.isEmpty ? L("Filtreleri azaltmayı dene.")
                                 : L("Bu adla bir program listende yok. Listede yalnızca katılabildiğin programlar (herkese açık + davet edildiğin özel programlar) bulunur."))
                        } actions: {
                            Button(L("Filtreleri sıfırla")) { withAnimation(.snappy) { filter = ProgramFilter() } }
                        }
                    }
                }
                .refreshable { await runLoad() }
            }
            .background(Theme.background)
            .navigationTitle(L("Programlar"))
            // Arama çubuğu her zaman görünür (aşağı çekmeye gerek yok).
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Program ara: tik, git, shop…"))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .navigationDestination(for: Program.self) { ProgramDetailView(program: $0) }
            .navigationDestination(for: HacktivityItem.self) { HacktivityDetailView(item: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(L("Sıralama"), selection: $sort) {
                            ForEach(ProgramSort.allCases) { Text($0.label).tag($0) }
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                    .accessibilityLabel(L("Sıralama"))
                }
            }
            .sheet(isPresented: $showingFilters) { ProgramFilterSheet(filter: $filter) }
            .task {
                // Program listesi sık değişmez: 12 saatte bir tazelenir (önbellek açılışta yüklenir).
                if directory.isStale { await runLoad() }
            }
        }
    }

    private var chipBar: some View {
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

                FilterChip(title: "🔔 " + L("Takip ettiklerim"), selected: filter.followed) { filter.followed.toggle() }
                FilterChip(title: L("Bug bounty"), selected: filter.kind == .bounty, color: .green) {
                    filter.kind = filter.kind == .bounty ? .any : .bounty
                }
                FilterChip(title: L("Raporladıklarım"), selected: filter.history == .reported) {
                    filter.history = filter.history == .reported ? .any : .reported
                }
                FilterChip(title: L("Yeni"), selected: filter.launchedWithinDays == 90, color: .teal) {
                    filter.launchedWithinDays = filter.launchedWithinDays == 90 ? 0 : 90
                }
                FilterChip(title: L("Hızlı ödeme"), selected: filter.fastPayments, color: .orange) { filter.fastPayments.toggle() }
                FilterChip(title: L("Yer imli"), selected: filter.bookmarked, color: .yellow) { filter.bookmarked.toggle() }

                if !filter.isDefault {
                    Button { withAnimation(.snappy) { filter = ProgramFilter() } } label: {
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
        .padding(.vertical, 6)
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func runLoad() async {
        guard let api = app.api else { return }
        let dir = directory
        await Task { await dir.load(api: api) }.value
    }
}

/// Programlar için gelişmiş filtreler.
struct ProgramFilterSheet: View {
    @Binding var filter: ProgramFilter
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ProgramFilter()

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section(L("Program türü")) {
                        Picker(L("Tür"), selection: $draft.kind) {
                            ForEach(ProgramFilter.Kind.allCases) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        Picker(L("Görünürlük"), selection: $draft.visibility) {
                            ForEach(ProgramFilter.Visibility.allCases) { Text($0.label).tag($0) }
                        }
                        Picker(L("Gönderim durumu"), selection: $draft.submission) {
                            ForEach(ProgramFilter.Submission.allCases) { Text($0.label).tag($0) }
                        }
                        Picker(L("Başlangıç"), selection: $draft.launchedWithinDays) {
                            ForEach(ProgramFilter.launchOptions, id: \.self) { Text(ProgramFilter.launchLabel($0)).tag($0) }
                        }
                    }

                    Section {
                        Toggle(isOn: $draft.fastPayments) { Label(L("Hızlı ödeme"), systemImage: "bolt.fill") }
                        Toggle(isOn: $draft.goldStandard) { Label(L("Gold Standard Safe Harbor"), systemImage: "checkmark.shield.fill") }
                        Toggle(isOn: $draft.openScope) { Label(L("Açık kapsam (open scope)"), systemImage: "square.dashed") }
                        Toggle(isOn: $draft.triageActive) { Label(L("HackerOne triage hizmeti"), systemImage: "person.badge.shield.checkmark") }
                        Toggle(isOn: $draft.bountySplitting) { Label(L("Ödül paylaşımına izin veriyor"), systemImage: "person.2") }
                    } header: {
                        Text(L("Program özellikleri"))
                    }

                    Section(L("Senin geçmişin")) {
                        Picker(L("Rapor geçmişi"), selection: $draft.history) {
                            ForEach(ProgramFilter.History.allCases) { Text($0.label).tag($0) }
                        }
                        Toggle(isOn: $draft.bookmarked) { Label(L("Yer imli"), systemImage: "bookmark.fill") }
                        Toggle(isOn: $draft.followed) { Label(L("Takip ettiklerim"), systemImage: "bell.fill") }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .h1Background()
            .navigationTitle(L("Program filtreleri"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Sıfırla")) { draft = ProgramFilter() }.disabled(draft.isDefault)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Uygula")) { filter = draft; dismiss() }.bold()
                }
            }
            .onAppear { draft = filter }
        }
    }
}

/// Yüklenirken gösterilen iskelet satır.
struct ProgramRowSkeleton: View {
    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 11).fill(Theme.surface2).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 6) {
                Text("Program name placeholder").font(.subheadline.weight(.semibold))
                Text("Bounty · Fast").font(.caption)
            }
            .redacted(reason: .placeholder)
        }
        .padding(.vertical, 4)
        .opacity(0.6)
    }
}

struct ProgramRow: View {
    let program: Program
    @Environment(FollowStore.self) private var follows

    var body: some View {
        HStack(spacing: 12) {
            CompanyLogo(url: program.pictureURL, size: 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(program.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if program.bookmarked { Image(systemName: "bookmark.fill").font(.caption2).foregroundStyle(.yellow) }
                    if follows.isFollowing(program.handle) { Image(systemName: "bell.fill").font(.caption2).foregroundStyle(.tint) }
                }
                HStack(spacing: 6) {
                    if program.offersBounties { Chip(text: L("Ödül"), systemImage: "dollarsign") }
                    if !program.isOpen { Chip(text: L("Kapalı"), systemImage: "pause.fill") }
                    if program.fastPayments { Chip(text: L("Hızlı"), systemImage: "bolt.fill") }
                    if program.goldStandard { Chip(text: "Gold", systemImage: "checkmark.shield.fill") }
                }
                if program.reportsForUser > 0 {
                    Text(program.bountyEarnedForUser > 0
                         ? LF("%@ rapor · %@ kazanç", "\(program.reportsForUser)", Fmt.money(program.bountyEarnedForUser))
                         : LF("%@ rapor", "\(program.reportsForUser)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Program detayı

struct ProgramDetailView: View {
    let program: Program
    @Environment(AppState.self) private var app
    @Environment(FollowStore.self) private var follows
    @State private var followLimitAlert = false
    @State private var scopes: [ScopeItem] = []
    @State private var exclusions: [ScopeExclusion] = []
    @State private var updates: [ProgramUpdate] = []
    @State private var loading = false
    @State private var error: String?
    @State private var showOutOfScope = false
    @State private var safariURL: URL?
    @State private var copiedMessage: String?
    @State private var loaded = false
    @State private var scopeLimit = Self.scopePage
    @State private var scopeSearch = ""
    @State private var exclusionLimit = Self.exclusionPage
    @State private var recentLimit = 10

    /// Son 30 günde eklenen ya da güncellenen varlıklar (zaten indirilen kapsamdan, ek istek yok).
    private var recentChanges: [(item: ScopeItem, added: Bool, date: Date)] {
        let since = Date().addingTimeInterval(-30 * 86_400)
        return scopes.compactMap { s in
            if let c = s.createdAt, c >= since { return (s, true, c) }
            if let u = s.updatedAt, u >= since { return (s, false, u) }
            return nil
        }
        .sorted { $0.date > $1.date }
    }

    /// Uzun listeler (200+ alan adı) parça parça gösterilir; "daha fazla" ile açılır.
    private static let scopePage = 15
    private static let exclusionPage = 10

    private var inScope: [ScopeItem] { scopes.filter(\.eligibleForSubmission) }
    private var outOfScope: [ScopeItem] { scopes.filter { !$0.eligibleForSubmission } }

    /// Seçili sekme (kapsam içi/dışı) + arama.
    private var filteredScope: [ScopeItem] {
        let base = showOutOfScope ? outOfScope : inScope
        let q = scopeSearch.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.assetIdentifier.localizedCaseInsensitiveContains(q)
                || $0.typeLabel.localizedCaseInsensitiveContains(q)
                || ($0.instruction ?? "").localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            Group {
                Section {
                    header
                    Button {
                        if !follows.toggle(program) { followLimitAlert = true }
                    } label: {
                        Label(follows.isFollowing(program.handle) ? L("Takip ediliyor — kapsam ve duyuru bildirimleri açık") : L("Takip et: kapsam ve duyuru bildirimleri"),
                              systemImage: follows.isFollowing(program.handle) ? "bell.fill" : "bell")
                            .font(.subheadline.weight(.semibold))
                    }
                }

                if program.reportsForUser > 0 {
                    Section(L("Bu programdaki istatistiklerin")) {
                        HStack(spacing: 8) {
                            MiniStat(value: "\(program.reportsForUser)", label: L("Rapor"))
                            MiniStat(value: "\(program.validReportsForUser)", label: L("Geçerli"))
                            MiniStat(value: Fmt.money(program.bountyEarnedForUser), label: L("Kazanç"))
                        }
                        .listRowInsets(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12))
                    }
                }

                Section {
                    if loading && scopes.isEmpty {
                        HStack { Spacer(); ProgressView(); Spacer() }
                    } else if let error, scopes.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(error).font(.footnote).foregroundStyle(.red)
                            Button(L("Tekrar dene")) { Task { await runLoad() } }
                        }
                    } else if scopes.isEmpty {
                        Text(L("Bu program kapsam listesi yayınlamıyor.")).foregroundStyle(.secondary)
                    } else {
                        Picker("", selection: $showOutOfScope) {
                            Text(LF("Kapsam içi (%@)", "\(inScope.count)")).tag(false)
                            Text(LF("Kapsam dışı (%@)", "\(outOfScope.count)")).tag(true)
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())

                        if (showOutOfScope ? outOfScope : inScope).count > Self.scopePage {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                                TextField(L("Kapsamda ara (ör. api., *.)"), text: $scopeSearch)
                                    .textInputAutocapitalization(.never)
                                    .autocorrectionDisabled()
                                if !scopeSearch.isEmpty {
                                    Button { scopeSearch = "" } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }

                        let list = filteredScope
                        if list.isEmpty {
                            Text(scopeSearch.isEmpty ? L("Bu bölümde varlık yok.") : L("Aramayla eşleşen varlık yok."))
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        ForEach(list.prefix(scopeLimit)) { s in
                            ScopeRow(item: s) { copy([s.assetIdentifier], message: L("Kopyalandı")) }
                        }
                        if list.count > scopeLimit {
                            moreButtons(remaining: list.count - scopeLimit, page: Self.scopePage,
                                        more: { scopeLimit += Self.scopePage },
                                        all: { scopeLimit = list.count })
                        } else if scopeLimit > Self.scopePage && list.count > Self.scopePage {
                            Button(L("Daha az göster")) { withAnimation(.snappy) { scopeLimit = Self.scopePage } }
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                } header: {
                    HStack {
                        Text(L("Kapsam"))
                        Spacer()
                        if !inScope.isEmpty {
                            Menu {
                                Button(L("Kapsam içindeki tümü"), systemImage: "doc.on.doc") {
                                    copy(inScope.map(\.assetIdentifier), message: LF("%@ varlık kopyalandı", "\(inScope.count)"))
                                }
                                let domains = inScope.filter(\.isDomain)
                                if !domains.isEmpty {
                                    Button(L("Sadece alan adları"), systemImage: "globe") {
                                        copy(domains.map(\.assetIdentifier), message: LF("%@ alan adı kopyalandı", "\(domains.count)"))
                                    }
                                }
                                let bounty = inScope.filter(\.eligibleForBounty)
                                if !bounty.isEmpty {
                                    Button(L("Sadece ödüle uygun olanlar"), systemImage: "dollarsign.circle") {
                                        copy(bounty.map(\.assetIdentifier), message: LF("%@ varlık kopyalandı", "\(bounty.count)"))
                                    }
                                }
                            } label: {
                                Label(L("Kopyala"), systemImage: "doc.on.doc").font(.caption.weight(.semibold))
                            }
                        }
                    }
                } footer: {
                    if !scopes.isEmpty {
                        Text(L("Kopyalanan liste her satırda bir varlık içerir; keşif araçlarına doğrudan yapıştırabilirsin."))
                    }
                }

                let recent = recentChanges
                if !recent.isEmpty {
                    Section {
                        ForEach(recent.prefix(recentLimit), id: \.item.id) { change in
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: change.added ? "plus.circle.fill" : "pencil.circle.fill")
                                    .foregroundStyle(change.added ? .green : .orange)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(change.item.assetIdentifier)
                                        .font(.system(.subheadline, design: .monospaced).weight(.medium))
                                        .lineLimit(2)
                                        .textSelection(.enabled)
                                    HStack(spacing: 6) {
                                        Text(change.added ? L("Eklendi") : L("Güncellendi"))
                                            .foregroundStyle(change.added ? .green : .orange)
                                        Text("·")
                                        Text(Fmt.relative(change.date))
                                        Text("·")
                                        Text(change.item.typeLabel)
                                        if !change.item.eligibleForSubmission { Text("· " + L("kapsam dışı")) }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Button { copy([change.item.assetIdentifier], message: L("Kopyalandı")) } label: {
                                    Image(systemName: "doc.on.doc").font(.caption)
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.vertical, 2)
                        }
                        if recent.count > recentLimit {
                            moreButtons(remaining: recent.count - recentLimit, page: 10,
                                        more: { recentLimit += 10 },
                                        all: { recentLimit = recent.count })
                        }
                    } header: {
                        Text(LF("Son 30 günde kapsam değişiklikleri (%@)", "\(recent.count)"))
                    } footer: {
                        Text(L("Yeni eklenen varlıklar genelde en az test edilmiş olanlardır."))
                    }
                }

                if !exclusions.isEmpty {
                    Section(LF("Kapsam dışı bulgular (%@)", "\(exclusions.count)")) {
                        ForEach(exclusions.prefix(exclusionLimit)) { e in
                            VStack(alignment: .leading, spacing: 4) {
                                if let c = e.category { Text(c).font(.subheadline.weight(.semibold)) }
                                if let d = e.details { Text(d).font(.caption).foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 2)
                        }
                        if exclusions.count > exclusionLimit {
                            moreButtons(remaining: exclusions.count - exclusionLimit, page: Self.exclusionPage,
                                        more: { exclusionLimit += Self.exclusionPage },
                                        all: { exclusionLimit = exclusions.count })
                        } else if exclusionLimit > Self.exclusionPage {
                            Button(L("Daha az göster")) { withAnimation(.snappy) { exclusionLimit = Self.exclusionPage } }
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                }

                Section {
                    if let policy = program.policy, !policy.isEmpty {
                        NavigationLink {
                            ScrollView {
                                MarkdownView(policy, onLink: { safariURL = $0 })
                                    .padding()
                            }
                            .background(Theme.background)
                            .navigationTitle(L("Program kuralları"))
                            .navigationBarTitleDisplayMode(.inline)
                        } label: {
                            Label(L("Program kuralları"), systemImage: "doc.text")
                        }
                    }
                    NavigationLink {
                        ProgramUpdatesView(updates: updates, program: program)
                    } label: {
                        Label(updates.isEmpty ? L("Duyurular") : LF("Duyurular (%@)", "\(updates.count)"), systemImage: "megaphone")
                    }
                    NavigationLink {
                        HacktivityFeed(query: "team:\(HacktivityFilter.quote(program.name)) AND disclosed:true", sort: "-disclosed_at")
                            .navigationTitle(program.name)
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label(L("Açıklanan raporları"), systemImage: "eye")
                    }
                    if let url = program.url {
                        Button { safariURL = url } label: {
                            Label(L("HackerOne'da aç"), systemImage: "safari")
                        }
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .h1Background()
        .navigationTitle(program.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if !follows.toggle(program) { followLimitAlert = true }
                } label: {
                    Image(systemName: follows.isFollowing(program.handle) ? "bell.fill" : "bell")
                }
                .accessibilityLabel(follows.isFollowing(program.handle) ? L("Takibi bırak") : L("Takip et"))
                .sensoryFeedback(.selection, trigger: follows.isFollowing(program.handle))
            }
        }
        .alert(L("Takip sınırı"), isPresented: $followLimitAlert) {
            Button(L("Tamam"), role: .cancel) {}
        } message: {
            Text(LF("En fazla %@ program takip edebilirsin. Bu sınır HackerOne'ın kapsam uç noktası limitine uymak için var.", "\(FollowStore.maxCount)"))
        }
        .refreshable { await runLoad() }
        .task { if !loaded { await runLoad() } }
        // Sekme ya da arama değişince listeyi yine ilk sayfadan göster.
        .onChange(of: showOutOfScope) { _, _ in scopeLimit = Self.scopePage; scopeSearch = "" }
        .onChange(of: scopeSearch) { _, _ in scopeLimit = Self.scopePage }
        .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
        .overlay(alignment: .bottom) {
            if let copiedMessage {
                Label(copiedMessage, systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sensoryFeedback(.success, trigger: copiedMessage) { _, new in new != nil }
    }

    /// "15 tane daha" + "Tümünü göster (N)" satırı.
    private func moreButtons(remaining: Int, page: Int, more: @escaping () -> Void, all: @escaping () -> Void) -> some View {
        HStack {
            Button {
                withAnimation(.snappy) { more() }
            } label: {
                Label(LF("%@ tane daha", "\(min(page, remaining))"), systemImage: "chevron.down")
            }
            .buttonStyle(.borderless)
            Spacer()
            if remaining > page {
                Button {
                    withAnimation(.snappy) { all() }
                } label: {
                    Text(LF("Tümünü göster (%@ kaldı)", "\(remaining)"))
                }
                .buttonStyle(.borderless)
            }
        }
        .font(.subheadline.weight(.semibold))
    }

    private var header: some View {
        HStack(spacing: 14) {
            CompanyLogo(url: program.pictureURL, size: 60)
            VStack(alignment: .leading, spacing: 6) {
                Text(program.name).font(.title3.bold()).lineLimit(2)
                Text("@\(program.handle)").font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Chip(text: program.isOpen ? L("Açık") : L("Kapalı"), systemImage: program.isOpen ? "checkmark.circle" : "pause.circle")
                    if program.offersBounties { Chip(text: L("Ödül"), systemImage: "dollarsign") }
                    if program.fastPayments { Chip(text: L("Hızlı"), systemImage: "bolt.fill") }
                    if program.goldStandard { Chip(text: "Gold", systemImage: "checkmark.shield.fill") }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func copy(_ lines: [String], message: String) {
        UIPasteboard.general.string = lines.joined(separator: "\n")
        withAnimation(.snappy) { copiedMessage = message }
        Task {
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.snappy) { copiedMessage = nil }
        }
    }

    private func runLoad() async {
        await Task { await load() }.value
    }

    private func load() async {
        guard let api = app.api, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            async let s = api.structuredScopes(handle: program.handle)
            async let e = try? api.scopeExclusions(handle: program.handle)
            async let u = try? api.programUpdates(handle: program.handle)
            scopes = try await s
            exclusions = await e ?? []
            updates = await u ?? []
            error = nil
            loaded = true
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct ScopeRow: View {
    let item: ScopeItem
    let onCopy: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Text(item.assetIdentifier)
                    .font(.system(.subheadline, design: .monospaced).weight(.medium))
                    .textSelection(.enabled)
                    .lineLimit(expanded ? nil : 2)
                Spacer(minLength: 4)
                Button(action: onCopy) {
                    Image(systemName: "doc.on.doc").font(.caption)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(L("Kopyala"))
            }
            HStack(spacing: 6) {
                Chip(text: item.typeLabel)
                if let sev = item.maxSeverity, sev != "none" { SeverityBadge(rating: sev) }
                if item.eligibleForBounty {
                    Chip(text: L("Ödül"), systemImage: "dollarsign")
                } else if item.eligibleForSubmission {
                    Chip(text: L("Ödülsüz"))
                }
            }
            if let ins = item.instruction, !ins.isEmpty {
                if expanded {
                    MarkdownView(ins).font(.caption)
                }
                Button(expanded ? L("Daha az") : L("Açıklamayı göster")) { withAnimation(.snappy) { expanded.toggle() } }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}

struct ProgramUpdatesView: View {
    let updates: [ProgramUpdate]
    let program: Program

    var body: some View {
        List {
            Group {
                ForEach(updates) { u in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(u.title ?? L("Duyuru")).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(Fmt.date(u.createdAt)).font(.caption).foregroundStyle(.secondary)
                        }
                        if let m = u.message { MarkdownView(m).font(.callout) }
                    }
                    .padding(.vertical, 4)
                }
            }
            .listRowBackground(Theme.surface)
        }
        .h1Background()
        .overlay {
            if updates.isEmpty {
                ContentUnavailableView(L("Duyuru yok"), systemImage: "megaphone")
            }
        }
        .navigationTitle(L("Duyurular"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
