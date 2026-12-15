import SwiftUI

/// Kendi raporunun tam içeriğini HackerOne sitesine benzer bir düzende gösterir
/// (GET /hackers/reports/{id}). İçerik gizli olabileceği için diske yazılmaz.
struct ReportReaderView: View {
    let reportID: String
    var seed: MyReport? = nil

    @Environment(AppState.self) private var app
    @State private var detail: ReportDetail?
    @State private var loading = false
    @State private var error: String?
    @State private var safariURL: URL?
    @State private var pendingAttachment: ReportDetail.Attachment?
    @State private var onlyComments = false

    private var reportURL: URL? { URL(string: "https://hackerone.com/reports/\(reportID)") }

    private static let timelineAnchor = "timeline"

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerCard
                if let d = detail, !d.activities.isEmpty {
                    timelineJump(d) {
                        withAnimation(.easeInOut) { proxy.scrollTo(Self.timelineAnchor, anchor: .top) }
                    }
                }

                if let d = detail {
                    contentCards(d)
                } else if let error {
                    ReaderCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.red)
                            Button(L("Tekrar dene")) { Task { await load(force: true) } }.buttonStyle(.bordered)
                        }
                    }
                } else {
                    ReaderCard {
                        HStack { Spacer(); ProgressView(L("Rapor yükleniyor…")); Spacer() }.padding(.vertical, 20)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        }
        .background(Theme.background)
        .navigationTitle("#\(reportID)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let url = reportURL {
                    ShareLink(item: url)
                    Button { safariURL = url } label: { Image(systemName: "safari") }
                }
            }
        }
        .refreshable { await Task { await load(force: true) }.value }
        .task { if detail == nil { await Task { await load(force: false) }.value } }
        .sheet(item: $safariURL) { SafariView(url: $0).ignoresSafeArea() }
        .confirmationDialog(
            L("Bu ek bir PoC (zararlı olabilecek dosya) içerebilir. Safari'de açılsın mı?"),
            isPresented: Binding(get: { pendingAttachment != nil }, set: { if !$0 { pendingAttachment = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("Aç")) {
                if let u = pendingAttachment?.url { safariURL = u }
                pendingAttachment = nil
            }
            Button(L("Vazgeç"), role: .cancel) { pendingAttachment = nil }
        } message: {
            Text(pendingAttachment?.fileName ?? "")
        }
    }

    // MARK: Header

    private var headerCard: some View {
        let title = detail?.title ?? seed?.title ?? L("Rapor")
        let severity = detail?.severity ?? seed?.severity
        let state = detail?.state ?? seed?.state
        let cves = detail?.cveIds ?? seed?.cveIds ?? []

        return ReaderCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    if let state { StateBadge(state: state) }
                    SeverityBadge(rating: severity)
                    if let s = detail?.severityScore { Chip(text: String(format: "CVSS %.1f", s)) }
                    Spacer()
                }
                Text(title)
                    .font(.title3.bold())
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    metaRow(L("Program"), detail?.programName ?? seed?.programName)
                    metaRow(L("Zafiyet"), detail?.weakness ?? seed?.weakness)
                    metaRow(L("Varlık"), detail?.asset)
                    metaRow(L("Gönderildi"), Fmt.date(detail?.submittedAt ?? seed?.submittedAt ?? seed?.createdAt))
                    if let d = detail?.disclosedAt ?? seed?.disclosedAt { metaRow(L("Açıklandı"), Fmt.date(d)) }
                    if !cves.isEmpty { metaRow(L("CVE"), cves.joined(separator: ", ")) }
                    if let d = detail, !d.bounties.isEmpty {
                        metaRow(L("Ödül"), Fmt.money(d.bounties.reduce(0) { $0 + $1.amount + $1.bonus }))
                    }
                }
            }
        }
    }

    /// Başlığın altında: geçmişin özeti, dokununca zaman çizelgesine kaydırır.
    private func timelineJump(_ d: ReportDetail, action: @escaping () -> Void) -> some View {
        let comments = d.activities.filter(\.isComment).count
        let last = d.activities.last
        return Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Rapor geçmişi")).font(.subheadline.weight(.semibold))
                    Text(LF("%@ hareket · %@ yorum", "\(d.activities.count)", "\(comments)"))
                        .font(.caption).foregroundStyle(.secondary)
                    if let last {
                        Text(LF("Son: %@ · %@", last.label, Fmt.relative(last.createdAt)))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func metaRow(_ label: String, _ value: String?) -> some View {
        if let value, !value.isEmpty {
            GridRow {
                Text(label).font(.caption).foregroundStyle(.secondary).gridColumnAlignment(.leading)
                Text(value).font(.caption.weight(.medium)).textSelection(.enabled).lineLimit(3)
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private func contentCards(_ d: ReportDetail) -> some View {
        if let info = d.vulnerabilityInformation {
            ReaderCard(title: L("Zafiyet Bilgisi"), icon: "doc.text", trailing: {
                Button {
                    UIPasteboard.general.string = info
                } label: {
                    Image(systemName: "doc.on.doc").font(.footnote)
                }
                .buttonStyle(.borderless)
            }) {
                MarkdownView(info, onAttachment: { openAttachment($0, in: d) }, onLink: { safariURL = $0 })
            }
        } else {
            ReaderCard {
                Label(L("Bu raporun içeriği API'den gelmedi. HackerOne tam içeriği yalnızca rapor sahibine verir."),
                      systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }

        if let impact = d.impact {
            ReaderCard(title: L("Etki"), icon: "bolt") {
                MarkdownView(impact, onAttachment: { openAttachment($0, in: d) }, onLink: { safariURL = $0 })
            }
        }

        if !d.attachments.isEmpty {
            ReaderCard(title: LF("Ekler (%@)", "\(d.attachments.count)"), icon: "paperclip") {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(d.attachments) { at in
                        Button { pendingAttachment = at } label: {
                            HStack(spacing: 10) {
                                Image(systemName: icon(for: at.contentType))
                                    .frame(width: 32, height: 32)
                                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(at.fileName).font(.subheadline).lineLimit(1)
                                    Text(["F\(at.id)", at.contentType, at.fileSize.map { Fmt.bytes($0) }].compactMap { $0 }.joined(separator: " · "))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(at.url == nil)
                    }
                    Text(L("Ekler PoC içerebilir; otomatik açılmaz. Bağlantılar 60 dk geçerli — dolduysa aşağı çekip yenile."))
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }

        if !d.activities.isEmpty {
            ReaderCard(title: L("Rapor geçmişi"), icon: "clock.arrow.circlepath", trailing: {
                Picker("", selection: $onlyComments) {
                    Text(L("Tümü")).tag(false)
                    Text(L("Yorumlar")).tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 150)
            }) {
                let acts = d.activities.filter { !onlyComments || $0.isComment }
                VStack(alignment: .leading, spacing: 0) {
                    if acts.isEmpty {
                        Text(L("Henüz yorum yok")).font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(Array(acts.enumerated()), id: \.element.id) { idx, act in
                        TimelineRow(activity: act, isLast: idx == acts.count - 1,
                                    me: app.credentials?.username,
                                    onAttachment: { openAttachment($0, in: d) },
                                    onLink: { safariURL = $0 })
                    }
                }
            }
            .id(Self.timelineAnchor)
        }
    }

    private func openAttachment(_ id: String, in d: ReportDetail) {
        if let at = d.attachments.first(where: { $0.id == id }) {
            pendingAttachment = at
        } else {
            safariURL = reportURL
        }
    }

    private func icon(for type: String?) -> String {
        guard let type else { return "doc" }
        if type.hasPrefix("image/") { return "photo" }
        if type.hasPrefix("video/") { return "film" }
        if type.contains("zip") { return "doc.zipper" }
        if type.contains("text") || type.contains("json") || type.contains("html") { return "doc.text" }
        return "doc"
    }

    private func load(force: Bool) async {
        // Aynı rapora kısa süre içinde dönünce yeniden istek atma (yalnızca bellekte; diske yazılmaz).
        if !force, let cached = ReportMemoryCache.shared.get(reportID) {
            detail = cached
            return
        }
        guard let api = app.api, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let fresh = try await api.report(id: reportID)
            detail = fresh
            ReportMemoryCache.shared.set(fresh, for: reportID)
            error = nil
        } catch is CancellationError {
            // İptal: hata gösterme.
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Parçalar

struct ReaderCard<Content: View, Trailing: View>: View {
    var title: String? = nil
    var icon: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(title: String? = nil, icon: String? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.icon = icon
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title {
                HStack {
                    if let icon { Image(systemName: icon).foregroundStyle(.tint) }
                    Text(title).font(.headline)
                    Spacer()
                    trailing()
                }
            }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.border.opacity(0.5), lineWidth: 0.5))
    }
}

extension ReaderCard where Trailing == EmptyView {
    init(title: String? = nil, icon: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, icon: icon, trailing: { EmptyView() }, content: content)
    }
}

struct StateBadge: View {
    let state: String

    private var color: Color {
        switch state {
        case "resolved": return .green
        case "triaged": return .blue
        case "new", "pending-program-review": return .teal
        case "needs-more-info": return .orange
        case "duplicate", "informative": return .gray
        case "not-applicable", "spam": return .red
        default: return .secondary
        }
    }

    var body: some View {
        Text(Fmt.stateLabel(state))
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct TimelineRow: View {
    let activity: ReportDetail.Activity
    let isLast: Bool
    var me: String? = nil
    var onAttachment: ((String) -> Void)?
    var onLink: ((URL) -> Void)?

    private var isMine: Bool {
        guard let me, let actor = activity.actor else { return false }
        return actor.caseInsensitiveCompare(me) == .orderedSame
    }

    /// HackerOne'daki gibi: olumlu durumlar yeşil, olumsuzlar kırmızı/gri, bilgi isteği turuncu.
    private var tint: Color {
        switch activity.type {
        case "activity-bug-resolved", "activity-bounty-awarded", "activity-swag-awarded": return .green
        case "activity-bug-triaged", "activity-bug-reopened": return .blue
        case "activity-bug-needs-more-info", "activity-bounty-suggested": return .orange
        case "activity-bug-not-applicable", "activity-bug-spam": return .red
        case "activity-bug-duplicate", "activity-bug-informative": return .gray
        case "activity-report-severity-updated": return .yellow
        case "activity-report-became-public", "activity-agreed-on-going-public": return .purple
        default: return .accentColor
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Image(systemName: activity.icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(activity.isComment ? Color.white : tint)
                    .frame(width: 28, height: 28)
                    .background(activity.isComment ? (isMine ? Color.accentColor : Color.secondary.opacity(0.5)) : tint.opacity(0.15),
                                in: Circle())
                if !isLast {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.25))
                        .frame(width: 2)
                        .frame(maxHeight: .infinity)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if activity.actorIsProgram {
                        Image(systemName: "building.2").font(.caption2).foregroundStyle(.secondary)
                    }
                    if let actor = activity.actor {
                        Text(isMine ? L("Sen") : actor)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                    }
                    Text(activity.isComment ? L("yorum yaptı") : activity.label.lowercased(with: AppLanguage.current.locale))
                        .font(.subheadline)
                        .foregroundStyle(activity.isComment ? Color.secondary : tint)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                }
                Text(Fmt.relative(activity.createdAt) + " · " + Fmt.date(activity.createdAt))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)

                if activity.bountyAmount > 0 || activity.bonusAmount > 0 {
                    HStack(spacing: 6) {
                        if activity.bountyAmount > 0 {
                            Text(Fmt.money(activity.bountyAmount))
                        }
                        if activity.bonusAmount > 0 {
                            Text(LF("+ %@ bonus", Fmt.money(activity.bonusAmount)))
                        }
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(tint.opacity(0.12), in: Capsule())
                }

                if let msg = activity.message, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    MarkdownView(msg, onAttachment: onAttachment, onLink: onLink)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isMine ? Color.accentColor.opacity(0.10) : Theme.surface2,
                                    in: RoundedRectangle(cornerRadius: 12))
                }
                if activity.attachmentCount > 0 {
                    Label(LF("%@ ek", "\(activity.attachmentCount)"), systemImage: "paperclip")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, isLast ? 0 : 18)
        }
    }
}

/// Rapor içerikleri için kısa ömürlü bellek önbelleği (5 dk). Gizli içerik olduğundan diske yazılmaz,
/// uygulama kapanınca ya da çıkış yapınca silinir.
@MainActor
final class ReportMemoryCache {
    static let shared = ReportMemoryCache()
    private var store: [String: (ReportDetail, Date)] = [:]
    private let ttl: TimeInterval = 300

    func get(_ id: String) -> ReportDetail? {
        guard let (detail, at) = store[id], Date().timeIntervalSince(at) < ttl else { return nil }
        return detail
    }

    func set(_ detail: ReportDetail, for id: String) {
        store[id] = (detail, Date())
        if store.count > 30 {
            // En eskileri at
            for key in store.sorted(by: { $0.value.1 < $1.value.1 }).prefix(store.count - 30).map(\.key) {
                store.removeValue(forKey: key)
            }
        }
    }

    func clear() { store.removeAll() }
}
