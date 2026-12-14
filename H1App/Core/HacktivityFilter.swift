import Foundation

/// Hacktivity gelişmiş filtreleri → HackerOne'ın Lucene `queryString` sözdizimi.
/// Tüm alan adları ve değerler canlı API'de doğrulandı (cwe, severity_rating, substate,
/// asset_type, total_awarded_amount, disclosed_at, cve_ids, has_collaboration, team, reporter).
struct HacktivityFilter: Equatable {
    var weaknesses: Set<String> = []      // WeaknessType.id
    var customWeakness = ""
    var severities: Set<String> = []
    var substates: Set<String> = []
    var assetTypes: Set<String> = []      // AssetType.value
    var minBounty = 0
    var disclosedWithinDays = 0
    var hasCVE = false
    var collaboration = false
    var program = ""                      // program ADI (büyük/küçük harfe duyarlı), ör. "GitLab"
    var reporter = ""

    var isEmpty: Bool { self == HacktivityFilter() }

    /// Kaç filtre grubu etkin (rozet sayısı).
    var activeCount: Int {
        [!weaknesses.isEmpty || !trimmed(customWeakness).isEmpty,
         !severities.isEmpty, !substates.isEmpty, !assetTypes.isEmpty,
         minBounty > 0, disclosedWithinDays > 0, hasCVE, collaboration,
         !trimmed(program).isEmpty, !trimmed(reporter).isEmpty]
            .filter { $0 }.count
    }

    /// Lucene ifadeleri; çağıran taraf " AND " ile birleştirir.
    var clauses: [String] {
        var c: [String] = []

        var w = WeaknessType.all.filter { weaknesses.contains($0.id) }.map(\.query)
        let custom = trimmed(customWeakness)
        if !custom.isEmpty { w.append("cwe:" + Self.quote(custom)) }
        if !w.isEmpty { c.append(group(w)) }

        if !severities.isEmpty {
            c.append(group(Severity.all.filter { severities.contains($0) }.map { "severity_rating:\($0)" }))
        }
        if !substates.isEmpty {
            c.append(group(Substate.all.filter { substates.contains($0) }.map { "substate:\($0)" }))
        }
        if !assetTypes.isEmpty {
            c.append(group(AssetType.all.filter { assetTypes.contains($0.value) }.map { "asset_type:" + Self.quote($0.value) }))
        }
        if minBounty > 0 { c.append("total_awarded_amount:>=\(minBounty)") }
        if disclosedWithinDays > 0,
           let since = Calendar.current.date(byAdding: .day, value: -disclosedWithinDays, to: Date()) {
            c.append("disclosed_at:>=" + Self.day.string(from: since))
        }
        if hasCVE { c.append("cve_ids:*") }
        if collaboration { c.append("has_collaboration:true") }
        let p = trimmed(program)
        if !p.isEmpty { c.append("team:" + Self.quote(p)) }
        let r = trimmed(reporter).replacingOccurrences(of: "@", with: "")
        if !r.isEmpty { c.append("reporter:" + Self.quote(r)) }
        return c
    }

    private func group(_ parts: [String]) -> String {
        parts.count == 1 ? parts[0] : "(" + parts.joined(separator: " OR ") + ")"
    }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Lucene için tırnaklı ifade.
    static func quote(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static let day: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    // MARK: Seçenekler

    enum Severity {
        static let all = ["critical", "high", "medium", "low", "none"]
    }

    enum Substate {
        static let all = ["resolved", "informative", "duplicate", "not-applicable", "spam"]
    }

    static let bountyOptions = [0, 100, 500, 1_000, 5_000, 10_000]
    static let dayOptions = [0, 7, 30, 90, 365]

    static func dayLabel(_ d: Int) -> String {
        switch d {
        case 7: return L("Son 7 gün")
        case 30: return L("Son 30 gün")
        case 90: return L("Son 90 gün")
        case 365: return L("Son 1 yıl")
        default: return L("Herhangi bir zaman")
        }
    }
}

/// Sık görülen zafiyet türleri. Sorgular HackerOne'ın CWE adlarındaki kelimelerle eşleşir
/// (ör. `cwe:XSS`, "Cross-site Scripting (XSS) - Stored" raporlarını da bulur).
struct WeaknessType: Identifiable, Hashable {
    let id: String
    let label: String
    let query: String

    static let all: [WeaknessType] = [
        .init(id: "xss", label: "XSS", query: "cwe:XSS"),
        .init(id: "idor", label: "IDOR", query: "cwe:IDOR"),
        .init(id: "ssrf", label: "SSRF", query: "cwe:SSRF"),
        .init(id: "sqli", label: "SQL Injection", query: "cwe:\"SQL Injection\""),
        .init(id: "rce", label: "RCE", query: "(cwe:\"Code Injection\" OR cwe:\"Command Injection\" OR cwe:RCE)"),
        .init(id: "csrf", label: "CSRF", query: "cwe:CSRF"),
        .init(id: "xxe", label: "XXE", query: "cwe:XXE"),
        .init(id: "access", label: "Access Control", query: "cwe:\"Improper Access Control\""),
        .init(id: "auth", label: "Authentication", query: "cwe:\"Improper Authentication\""),
        .init(id: "privesc", label: "Privilege Escalation", query: "cwe:\"Privilege Escalation\""),
        .init(id: "info", label: "Information Disclosure", query: "cwe:\"Information Disclosure\""),
        .init(id: "logic", label: "Business Logic", query: "cwe:\"Business Logic Errors\""),
        .init(id: "redirect", label: "Open Redirect", query: "cwe:\"Open Redirect\""),
        .init(id: "path", label: "Path Traversal", query: "cwe:\"Path Traversal\""),
        .init(id: "race", label: "Race Condition", query: "cwe:\"Race Condition\""),
        .init(id: "memory", label: "Memory Corruption", query: "(cwe:Overflow OR cwe:\"Use After Free\")"),
        .init(id: "dos", label: "DoS", query: "(cwe:\"Uncontrolled Resource Consumption\" OR cwe:\"Denial of Service\")"),
        .init(id: "deser", label: "Deserialization", query: "cwe:Deserialization"),
        .init(id: "smuggling", label: "Request Smuggling", query: "cwe:\"Request Smuggling\""),
        .init(id: "click", label: "Clickjacking", query: "cwe:Clickjacking"),
        .init(id: "session", label: "Session", query: "cwe:Session"),
        .init(id: "crypto", label: "Crypto / Cleartext", query: "(cwe:Cryptographic OR cwe:Cleartext)"),
    ]
}

/// Varlık türleri: `value`, API'nin kullandığı ad (canlı doğrulandı).
struct AssetType: Identifiable, Hashable {
    let value: String
    let labelKey: String
    var id: String { value }
    var label: String { L(labelKey) }

    static let all: [AssetType] = [
        .init(value: "Domain", labelKey: "Alan adı"),
        .init(value: "WILDCARD", labelKey: "Wildcard"),
        .init(value: "API", labelKey: "API"),
        .init(value: "iOS: App Store", labelKey: "iOS uygulaması"),
        .init(value: "Android: Play Store", labelKey: "Android uygulaması"),
        .init(value: "Windows: Microsoft Store", labelKey: "Windows uygulaması"),
        .init(value: "Source Code", labelKey: "Kaynak kod"),
        .init(value: "Executable", labelKey: "Çalıştırılabilir dosya"),
        .init(value: "Hardware", labelKey: "Donanım"),
        .init(value: "CIDR", labelKey: "IP aralığı (CIDR)"),
        .init(value: "AI Model", labelKey: "Yapay zekâ modeli"),
        .init(value: "Other", labelKey: "Diğer"),
    ]
}
