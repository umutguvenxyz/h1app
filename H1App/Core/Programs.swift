import Foundation

/// profile_picture bazen düz metin, bazen {"62x62": "...", "260x260": "..."} gelir; en büyüğünü seç.
func pictureURL(_ pic: JSONValue) -> URL? {
    if let s = pic.string { return URL(string: s) }
    if case .object(let o) = pic {
        let best = o.sorted { $0.key.count > $1.key.count || ($0.key.count == $1.key.count && $0.key > $1.key) }
        return best.first?.value.string.flatMap(URL.init(string:))
    }
    return nil
}

// MARK: - Program

struct Program: Identifiable, Hashable, Codable {
    let id: String
    let handle: String
    let name: String
    let currency: String?
    let policy: String?
    let pictureURL: URL?
    let submissionState: String?
    let state: String?
    let startedAcceptingAt: Date?
    let reportsForUser: Int
    let validReportsForUser: Int
    let bountyEarnedForUser: Double
    let bookmarked: Bool
    let offersBounties: Bool
    let openScope: Bool
    let fastPayments: Bool
    let goldStandard: Bool
    let gateway: Bool
    let triageActive: Bool?
    let allowsBountySplitting: Bool

    var isOpen: Bool { submissionState == "open" }
    var url: URL? { URL(string: "https://hackerone.com/\(handle)") }

    init(json j: JSONValue) {
        let a = j["attributes"]
        id = j["id"].string ?? UUID().uuidString
        handle = a["handle"].string ?? ""
        name = a["name"].string ?? a["handle"].string ?? "?"
        currency = a["currency"].string?.uppercased()
        policy = a["policy"].string
        pictureURL = H1App.pictureURL(a["profile_picture"])
        submissionState = a["submission_state"].string
        state = a["state"].string
        startedAcceptingAt = H1Date.parse(a["started_accepting_at"].string)
        reportsForUser = a["number_of_reports_for_user"].int ?? 0
        validReportsForUser = a["number_of_valid_reports_for_user"].int ?? 0
        bountyEarnedForUser = a["bounty_earned_for_user"].double ?? 0
        bookmarked = a["bookmarked"].bool ?? false
        offersBounties = a["offers_bounties"].bool ?? false
        openScope = a["open_scope"].bool ?? false
        fastPayments = a["fast_payments"].bool ?? false
        goldStandard = a["gold_standard_safe_harbor"].bool ?? false
        gateway = a["gateway"].bool ?? false
        triageActive = a["triage_active"].bool
        allowsBountySplitting = a["allows_bounty_splitting"].bool ?? false
    }
}

struct ProgramsCache: Codable {
    var programs: [Program]
    var updatedAt: Date
}

// MARK: - Kapsam

struct ScopeItem: Identifiable, Hashable {
    let id: String
    let assetIdentifier: String
    let assetType: String
    let eligibleForBounty: Bool
    let eligibleForSubmission: Bool
    let instruction: String?
    let maxSeverity: String?
    let createdAt: Date?
    let updatedAt: Date?

    init(json j: JSONValue) {
        let a = j["attributes"]
        id = j["id"].string ?? UUID().uuidString
        createdAt = H1Date.parse(a["created_at"].string)
        updatedAt = H1Date.parse(a["updated_at"].string)
        assetIdentifier = a["asset_identifier"].string ?? "?"
        assetType = a["asset_type"].string ?? "OTHER"
        eligibleForBounty = a["eligible_for_bounty"].bool ?? false
        eligibleForSubmission = a["eligible_for_submission"].bool ?? false
        instruction = a["instruction"].string
        maxSeverity = a["max_severity"].string
    }

    /// Alan adı türünde mi (URL / WILDCARD)? Büyük-küçük harf API'de tutarsız, ikisini de kabul et.
    var isDomain: Bool { ["URL", "WILDCARD"].contains(assetType.uppercased()) }

    var typeLabel: String {
        switch assetType.uppercased() {
        case "URL": return "URL"
        case "WILDCARD": return "Wildcard"
        case "CIDR": return "CIDR"
        case "IP_ADDRESS": return L("IP adresi")
        case "API": return "API"
        case "APPLE_STORE_APP_ID", "TESTFLIGHT", "OTHER_IPA": return "iOS"
        case "GOOGLE_PLAY_APP_ID", "OTHER_APK": return "Android"
        case "WINDOWS_APP_STORE_APP_ID": return "Windows"
        case "SOURCE_CODE": return L("Kaynak kod")
        case "DOWNLOADABLE_EXECUTABLES": return L("Çalıştırılabilir dosya")
        case "HARDWARE": return L("Donanım")
        case "SMART_CONTRACT": return "Smart contract"
        case "AI_MODEL": return L("Yapay zekâ modeli")
        case "AWS_CLOUD_CONFIG": return "AWS"
        case "AZURE_CLOUD_CONFIG": return "Azure"
        case "OTHER": return L("Diğer")
        default: return assetType.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

struct ScopeExclusion: Identifiable, Hashable {
    let id: String
    let category: String?
    let details: String?

    init(json j: JSONValue) {
        let a = j["attributes"]
        id = j["id"].string ?? UUID().uuidString
        category = a["category"].string
        details = a["details"].string
    }
}

struct ProgramUpdate: Identifiable, Hashable {
    let id: String
    let title: String?
    let message: String?
    let createdAt: Date?

    init(json j: JSONValue) {
        let a = j["attributes"]
        id = j["id"].string ?? UUID().uuidString
        title = a["title"].string
        message = a["message"].string
        createdAt = H1Date.parse(a["created_at"].string)
    }
}

// MARK: - Ödemeler

struct Payout: Identifiable, Hashable {
    let id: String
    let amount: Double
    let paidOutAt: Date?
    let reference: String?
    let provider: String?
    let status: String?

    init(json j: JSONValue, index: Int) {
        // Ödeme nesnesi JSON:API zarfında da düz de gelebilir.
        let a = j["attributes"].isNull ? j : j["attributes"]
        amount = a["amount"].double ?? 0
        paidOutAt = H1Date.parse(a["paid_out_at"].string)
        reference = a["reference"].string
        provider = a["payout_provider"].string
        status = a["status"].string
        id = j["id"].string ?? "\(reference ?? "p")-\(a["paid_out_at"].string ?? "")-\(index)"
    }
}
