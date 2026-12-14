import Foundation

/// GET /hackers/reports/{id} — yalnızca KENDİ raporların için tam içerik.
/// HackerOne belgelerine göre `vulnerability_information` sadece rapor sahibine döner.
/// Gizli rapor içeriği olduğu için bu veri diske YAZILMAZ, yalnızca ekranda bellekte tutulur.
struct ReportDetail {
    struct Activity: Identifiable {
        let id: String
        let type: String
        let message: String?
        let actor: String?
        let createdAt: Date?
        let attachmentCount: Int

        var label: String {
            switch type {
            case "activity-comment": return "Yorum"
            case "activity-bug-triaged": return "Triaged"
            case "activity-bug-resolved": return "Çözüldü"
            case "activity-bug-duplicate": return "Duplicate"
            case "activity-bug-informative": return "Informative"
            case "activity-bug-not-applicable": return "N/A"
            case "activity-bug-needs-more-info": return "Bilgi istendi"
            case "activity-bug-new": return "Yeni"
            case "activity-bug-reopened": return "Yeniden açıldı"
            case "activity-bug-spam": return "Spam"
            case "activity-bounty-awarded": return "Ödül verildi"
            case "activity-bounty-suggested": return "Ödül önerildi"
            case "activity-swag-awarded": return "Swag verildi"
            case "activity-report-severity-updated": return "Önem derecesi güncellendi"
            case "activity-report-title-updated": return "Başlık güncellendi"
            case "activity-report-vulnerability-types-updated": return "Zafiyet türü güncellendi"
            case "activity-agreed-on-going-public": return "Açıklama onaylandı"
            case "activity-report-became-public": return "Herkese açıldı"
            case "activity-cancelled-disclosure-request": return "Açıklama isteği iptal"
            case "activity-hacker-requested-mediation": return "Arabuluculuk istendi"
            case "activity-changed-scope": return "Kapsam değişti"
            case "activity-cve-id-added": return "CVE eklendi"
            case "activity-user-assigned-to-bug", "activity-group-assigned-to-bug", "activity-nobody-assigned-to-bug": return "Atama"
            case "activity-report-retest-approved", "activity-report-retest-rejected", "activity-report-collaborator-invited": return type.replacingOccurrences(of: "activity-", with: "").replacingOccurrences(of: "-", with: " ").capitalized
            default:
                return type.replacingOccurrences(of: "activity-", with: "").replacingOccurrences(of: "-", with: " ").capitalized
            }
        }

        var icon: String {
            switch type {
            case "activity-comment": return "text.bubble"
            case "activity-bug-triaged": return "checkmark.circle"
            case "activity-bug-resolved": return "checkmark.seal.fill"
            case "activity-bounty-awarded", "activity-bounty-suggested": return "dollarsign.circle.fill"
            case "activity-bug-duplicate": return "square.on.square"
            case "activity-bug-informative": return "info.circle"
            case "activity-bug-not-applicable", "activity-bug-spam": return "xmark.circle"
            case "activity-bug-needs-more-info": return "questionmark.circle"
            case "activity-report-severity-updated": return "exclamationmark.triangle"
            case "activity-report-became-public", "activity-agreed-on-going-public": return "eye"
            default: return "circle.fill"
            }
        }
    }

    struct Attachment: Identifiable {
        let id: String
        let fileName: String
        let contentType: String?
        let fileSize: Int?
        let url: URL?
    }

    struct Bounty: Identifiable {
        let id: String
        let amount: Double
        let bonus: Double
        let date: Date?
    }

    let id: String
    let title: String
    let state: String?
    let vulnerabilityInformation: String?
    let impact: String?
    let severity: String?
    let severityScore: Double?
    let weakness: String?
    let asset: String?
    let programName: String?
    let cveIds: [String]
    let submittedAt: Date?
    let disclosedAt: Date?
    let bounties: [Bounty]
    let activities: [Activity]
    let attachments: [Attachment]

    init(json root: JSONValue) {
        let j = root["data"].isNull ? root : root["data"]
        let a = j["attributes"]
        let r = j["relationships"]

        id = j["id"].string ?? ""
        title = a["title"].string ?? "(Başlıksız)"
        state = a["state"].string ?? a["substate"].string
        vulnerabilityInformation = a["vulnerability_information"].string
        impact = a["impact"].string
        severity = r["severity"]["data"]["attributes"]["rating"].string
        severityScore = r["severity"]["data"]["attributes"]["score"].double
        weakness = r["weakness"]["data"]["attributes"]["name"].string
        asset = r["structured_scope"]["data"]["attributes"]["asset_identifier"].string
        let program = r["program"]["data"]["attributes"]
        programName = program["name"].string ?? program["handle"].string
        cveIds = a["cve_ids"].array.compactMap(\.string)
        submittedAt = H1Date.parse(a["submitted_at"].string ?? a["created_at"].string)
        disclosedAt = H1Date.parse(a["disclosed_at"].string)

        bounties = r["bounties"]["data"].array.map { b in
            let ba = b["attributes"]
            return Bounty(
                id: b["id"].string ?? UUID().uuidString,
                amount: ba["awarded_amount"].double ?? ba["amount"].double ?? 0,
                bonus: ba["awarded_bonus_amount"].double ?? ba["bonus_amount"].double ?? 0,
                date: H1Date.parse(ba["created_at"].string)
            )
        }

        activities = r["activities"]["data"].array.map { act in
            let aa = act["attributes"]
            let actor = act["relationships"]["actor"]["data"]["attributes"]
            return Activity(
                id: act["id"].string ?? UUID().uuidString,
                type: act["type"].string ?? "activity",
                message: aa["message"].string,
                actor: actor["username"].string ?? actor["handle"].string ?? actor["name"].string,
                createdAt: H1Date.parse(aa["created_at"].string),
                attachmentCount: act["relationships"]["attachments"]["data"].array.count
            )
        }
        .sorted { ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast) }

        attachments = r["attachments"]["data"].array.map { at in
            let aa = at["attributes"]
            return Attachment(
                id: at["id"].string ?? UUID().uuidString,
                fileName: aa["file_name"].string ?? "dosya",
                contentType: aa["content_type"].string,
                fileSize: aa["file_size"].int,
                url: aa["expiring_url"].string.flatMap(URL.init(string:))
            )
        }
    }
}
