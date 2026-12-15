import Foundation

/// Kendi raporlarından program bazında istatistik. Tamamen cihazda hesaplanır (ek API isteği yok).
struct ProgramStats: Identifiable {
    let name: String
    let handle: String?
    let reports: [MyReport]

    var id: String { name }

    static let acceptedStates: Set<String> = ["resolved", "triaged"]
    /// Henüz karara bağlanmamış durumlar kabul oranına katılmaz.
    static let pendingStates: Set<String> = ["new", "pending-program-review", "needs-more-info"]

    var total: Int { reports.count }
    var accepted: Int { reports.filter { Self.acceptedStates.contains($0.state) }.count }
    var duplicates: Int { reports.filter { $0.state == "duplicate" }.count }
    var decided: Int { reports.filter { !Self.pendingStates.contains($0.state) }.count }
    var pending: Int { total - decided }

    /// Karara bağlanmış raporlar içinde kabul edilenlerin oranı (0…1); hiç karar yoksa nil.
    var acceptanceRate: Double? { decided == 0 ? nil : Double(accepted) / Double(decided) }

    var bountyTotal: Double { reports.reduce(0) { $0 + $1.bountyTotal } }
    var bountyCount: Int { reports.filter { $0.bountyTotal > 0 }.count }

    /// Gönderimden itibaren geçen süreler (saniye), medyan.
    var firstResponse: TimeInterval? { Self.median(reports.compactMap { Self.span($0, \.firstProgramActivityAt) }) }
    var timeToTriage: TimeInterval? { Self.median(reports.compactMap { Self.span($0, \.triagedAt) }) }
    var timeToBounty: TimeInterval? { Self.median(reports.compactMap { Self.span($0, \.bountyAwardedAt) }) }
    var timeToResolve: TimeInterval? {
        Self.median(reports.filter { $0.state == "resolved" }.compactMap { Self.span($0, \.closedAt) })
    }

    var lastSubmitted: Date? { reports.compactMap { $0.submittedAt ?? $0.createdAt }.max() }

    private static func span(_ r: MyReport, _ end: KeyPath<MyReport, Date?>) -> TimeInterval? {
        guard let start = r.submittedAt ?? r.createdAt, let e = r[keyPath: end] else { return nil }
        let d = e.timeIntervalSince(start)
        return d >= 0 ? d : nil
    }

    private static func median(_ xs: [TimeInterval]) -> TimeInterval? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }

    /// Bütün raporları programa göre gruplar.
    static func group(_ reports: [MyReport]) -> [ProgramStats] {
        Dictionary(grouping: reports, by: { $0.programName ?? $0.programHandle ?? "—" })
            .map { ProgramStats(name: $0.key, handle: $0.value.first?.programHandle, reports: $0.value) }
    }

    /// "3 sa", "4 gün", "2,5 ay" gibi kısa süre.
    static func duration(_ t: TimeInterval?) -> String {
        guard let t else { return "—" }
        let hours = t / 3600
        if hours < 1 { return LF("%@ dk", "\(max(1, Int(t / 60)))") }
        if hours < 48 { return LF("%@ sa", "\(Int(hours.rounded()))") }
        let days = hours / 24
        if days < 60 { return LF("%@ gün", "\(Int(days.rounded()))") }
        return LF("%@ ay", String(format: "%.1f", days / 30))
    }
}
