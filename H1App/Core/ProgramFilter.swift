import Foundation

/// Program dizini filtreleri. Hepsi program listesinde zaten gelen alanlarla, cihazda uygulanır (ek istek yok).
struct ProgramFilter: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case any, bounty, vdp
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: return L("Hepsi")
            case .bounty: return L("Bug bounty")
            case .vdp: return L("VDP (ödülsüz)")
            }
        }
    }

    enum Visibility: String, CaseIterable, Identifiable {
        case any, publicOnly, privateOnly
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: return L("Hepsi")
            case .publicOnly: return L("Herkese açık")
            case .privateOnly: return L("Özel (davetli)")
            }
        }
    }

    enum Submission: String, CaseIterable, Identifiable {
        case any, open, paused
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: return L("Hepsi")
            case .open: return L("Rapor kabul ediyor")
            case .paused: return L("Duraklatılmış")
            }
        }
    }

    enum History: String, CaseIterable, Identifiable {
        case any, reported, earned, never
        var id: String { rawValue }
        var label: String {
            switch self {
            case .any: return L("Hepsi")
            case .reported: return L("Raporladıklarım")
            case .earned: return L("Ödül aldıklarım")
            case .never: return L("Hiç raporlamadıklarım")
            }
        }
    }

    var kind: Kind = .any
    var visibility: Visibility = .any
    var submission: Submission = .open
    var history: History = .any
    var launchedWithinDays = 0
    var fastPayments = false
    var goldStandard = false
    var openScope = false
    var triageActive = false
    var bountySplitting = false
    var bookmarked = false
    var followed = false

    static let launchOptions = [0, 30, 90, 365]

    var isDefault: Bool { self == ProgramFilter() }

    var activeCount: Int {
        [kind != .any, visibility != .any, submission != .open, history != .any, launchedWithinDays > 0,
         fastPayments, goldStandard, openScope, triageActive, bountySplitting, bookmarked, followed]
            .filter { $0 }.count
    }

    func matches(_ p: Program, isFollowed: (String) -> Bool) -> Bool {
        switch kind {
        case .any: break
        case .bounty: guard p.offersBounties else { return false }
        case .vdp: guard !p.offersBounties else { return false }
        }
        switch visibility {
        case .any: break
        case .publicOnly: guard p.state == "public_mode" else { return false }
        case .privateOnly: guard p.state != nil && p.state != "public_mode" else { return false }
        }
        switch submission {
        case .any: break
        case .open: guard p.isOpen else { return false }
        case .paused: guard !p.isOpen else { return false }
        }
        switch history {
        case .any: break
        case .reported: guard p.reportsForUser > 0 else { return false }
        case .earned: guard p.bountyEarnedForUser > 0 else { return false }
        case .never: guard p.reportsForUser == 0 else { return false }
        }
        if launchedWithinDays > 0 {
            guard let d = p.startedAcceptingAt,
                  d > Date().addingTimeInterval(-Double(launchedWithinDays) * 86_400) else { return false }
        }
        if fastPayments && !p.fastPayments { return false }
        if goldStandard && !p.goldStandard { return false }
        if openScope && !p.openScope { return false }
        if triageActive && p.triageActive != true { return false }
        if bountySplitting && !p.allowsBountySplitting { return false }
        if bookmarked && !p.bookmarked { return false }
        if followed && !isFollowed(p.handle) { return false }
        return true
    }

    static func launchLabel(_ d: Int) -> String {
        switch d {
        case 30: return L("Son 30 günde başlayan")
        case 90: return L("Son 90 günde başlayan")
        case 365: return L("Son 1 yılda başlayan")
        default: return L("Herhangi bir zaman")
        }
    }
}

/// Program arama: büyük/küçük harf, Türkçe karakter, boşluk ve tire farkı gözetmez
/// ("tik tok", "TİKTOK", "t-mobile" → "tmobile"). Düşük puan = daha alakalı.
enum ProgramSearch {
    static func normalize(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Kelimelerin baş harfleriyle aramaya da izin verir: "tm" → "T-Mobile".
    private static func words(_ s: String) -> [String] {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .split { !($0.isLetter || $0.isNumber) }
            .map(String.init)
    }

    static func score(_ p: Program, query q: String) -> Int? {
        guard !q.isEmpty else { return 0 }
        let name = normalize(p.name)
        let handle = normalize(p.handle)
        if name == q || handle == q { return 0 }
        if name.hasPrefix(q) || handle.hasPrefix(q) { return 1 }
        if words(p.name).contains(where: { $0.hasPrefix(q) }) || words(p.handle).contains(where: { $0.hasPrefix(q) }) { return 2 }
        if name.contains(q) || handle.contains(q) { return 3 }
        let initials = String(words(p.name).compactMap(\.first))
        if q.count >= 2 && initials.hasPrefix(q) { return 4 }
        // Harf atlamalı eşleşme (ör. "tktk" → tiktok); kısa sorgularda çok sonuç vermesin diye 3+ harf.
        if q.count >= 3 && isSubsequence(q, of: name) { return 5 }
        return nil
    }

    private static func isSubsequence(_ q: String, of s: String) -> Bool {
        var it = q.makeIterator()
        var c = it.next()
        for ch in s where ch == c { c = it.next(); if c == nil { return true } }
        return c == nil
    }
}
