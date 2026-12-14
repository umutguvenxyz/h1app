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
