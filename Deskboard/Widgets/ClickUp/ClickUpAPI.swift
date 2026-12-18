import Foundation
import os

/// Chat kinds the v3 API reports. Only `CHANNEL` carries a name; DMs and group
/// DMs are named after their members.
enum ClickUpChatKind: String {
    case dm = "DM"
    case groupDM = "GROUP_DM"
    case channel = "CHANNEL"
    case unknown = ""

    init(raw: String?) {
        self = ClickUpChatKind(rawValue: raw ?? "") ?? .unknown
    }
}

/// A chat channel reduced to what the widget shows: how it is named, and how
/// much of it the workspace considers unread for us.
struct ClickUpChannel {
    let id: String
    let name: String?
    let kind: ClickUpChatKind
    let unread: Int
    let mentions: Int
    let latestActivity: Date?
    /// False when the response carried no `counts` object for this channel —
    /// then `unread` is not a fact, just a zero.
    let hasCounts: Bool

    /// Second line under the author: the channel name, or the kind for chats
    /// that have none. A plain DM needs no label — the author names it.
    var label: String? {
        if let name, !name.isEmpty { return name }
        switch kind {
        case .groupDM: return "Group DM"
        case .dm, .channel, .unknown: return nil
        }
    }
}

/// One chat message in the widget's list.
struct ClickUpMessage: Identifiable {
    let id: String
    let channelID: String
    /// Decides which web route opens this chat — see `ClickUpAPI.webURL`.
    let channelKind: ClickUpChatKind
    let channelLabel: String?
    let author: String
    let text: String
    let date: Date?
    let unread: Bool
}

struct ClickUpError: Error { let message: String }

/// Read-only client for ClickUp's Chat API (v3), plus the v2 team/user
/// endpoints for the workspace and the member names (chat messages carry only a
/// `user_id`). Authenticates with a personal API token (`pk_…`) sent verbatim in
/// the `Authorization` header — personal tokens take no `Bearer` prefix.
///
/// The chat endpoints are young and their envelopes have moved before (payload
/// under `data` vs. the plural resource name, `counts` present or absent in list
/// responses), so parsing is deliberately lenient and the response keys are
/// logged once per launch under os_log category `clickup`. Nothing here writes:
/// no message is sent, nothing is marked as read.
struct ClickUpAPI {
    let token: String

    private static let host = "https://api.clickup.com"
    private let log = Logger(subsystem: "com.maxvogt.deskboard", category: "clickup")

    /// The workspace the widget reads, with a `user_id → display name` map for
    /// its members and our own id (to drop our own messages from the list).
    struct Workspace {
        let id: String
        let name: String
        let members: [String: String]
        let meID: String?
    }

    // MARK: - Workspace

    /// Resolves the workspace: `preferred` when given (and present), else the
    /// first one the token can see. Names of all visible workspaces are logged,
    /// so a wrong pick is diagnosable.
    func workspace(preferred: String?) async throws -> Workspace {
        let json = try await get("/api/v2/team")
        let teams = list(in: json, "teams")
        guard !teams.isEmpty else {
            throw ClickUpError(message: "Token sees no workspace")
        }
        log.notice("""
            workspaces: \(teams.map { "\(string($0["id"]) ?? "?")=\(string($0["name"]) ?? "?")" }
                .joined(separator: ", "), privacy: .public)
            """)
        let wanted = preferred?.trimmingCharacters(in: .whitespaces)
        let team = teams.first { string($0["id"]) == wanted && !(wanted ?? "").isEmpty } ?? teams[0]
        guard let id = string(team["id"]) else {
            throw ClickUpError(message: "Workspace without an id")
        }

        var members: [String: String] = [:]
        for entry in team["members"] as? [[String: Any]] ?? [] {
            let user = entry["user"] as? [String: Any] ?? entry
            guard let userID = string(user["id"]) else { continue }
            let name = string(user["username"])
                ?? string(user["email"])
                ?? string(user["initials"])
            members[userID] = name ?? "Unknown"
        }

        return Workspace(
            id: id,
            name: string(team["name"]) ?? "Workspace",
            members: members,
            meID: try? await currentUserID())
    }

    private func currentUserID() async throws -> String? {
        let json = try await get("/api/v2/user")
        let user = json["user"] as? [String: Any] ?? json
        return string(user["id"])
    }

    // MARK: - Channels

    /// Every chat the user follows, newest activity first. `include_closed=false`
    /// keeps DMs the user explicitly closed out of the list.
    func channels(workspaceID: String) async throws -> [ClickUpChannel] {
        let json = try await get(
            "/api/v3/workspaces/\(path: workspaceID)/chat/channels"
                + "?limit=100&include_closed=false&description_format=text/plain")
        logShapeOnce("channels", json)
        let channels = list(in: json, "channels").compactMap(channel(from:))
        return channels.sorted {
            ($0.latestActivity ?? .distantPast) > ($1.latestActivity ?? .distantPast)
        }
    }

    private func channel(from json: [String: Any]) -> ClickUpChannel? {
        guard let id = string(json["id"]) else { return nil }
        let counts = json["counts"] as? [String: Any]
        let unread = int(counts?["num_unread"]) ?? 0
        let mentions = int(counts?["mention_count"]) ?? 0
        let latest = Self.date(counts?["latest_comment_at"])
            ?? Self.date(json["latest_comment_at"])
            ?? Self.date(json["updated_at"])
            ?? Self.date(json["created_at"])
        return ClickUpChannel(
            id: id,
            name: string(json["name"]),
            kind: ClickUpChatKind(raw: string(json["type"]) ?? string(json["channel_type"])),
            // `has_unread` without a number still means "at least one".
            unread: unread > 0 ? unread : (bool(counts?["has_unread"]) == true ? 1 : 0),
            mentions: mentions,
            latestActivity: latest,
            hasCounts: counts != nil)
    }

    // MARK: - Messages

    /// Newest messages of one channel, newest first. Plain text on purpose —
    /// the rows are single-line previews, markdown would only add noise.
    func messages(workspaceID: String, channelID: String, limit: Int) async throws -> [ClickUpMessage] {
        let json = try await get(
            "/api/v3/workspaces/\(path: workspaceID)/chat/channels/\(path: channelID)/messages"
                + "?limit=\(max(1, min(limit, 100)))&content_format=text/plain")
        logShapeOnce("messages", json)
        return list(in: json, "messages").compactMap { raw in
            guard let id = string(raw["id"]) else { return nil }
            return ClickUpMessage(
                id: id,
                channelID: channelID,
                channelKind: .unknown,
                channelLabel: nil,
                author: string(raw["user_id"])
                    ?? string((raw["user"] as? [String: Any])?["id"])
                    ?? "",
                text: Self.text(raw["content"]),
                date: Self.date(raw["date"]) ?? Self.date(raw["date_created"]),
                unread: false)
        }
        .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    /// Message content is a plain string with `content_format=text/plain`, but
    /// rich posts arrive as blocks — flatten those to their text.
    private static func text(_ value: Any?) -> String {
        let raw: String
        switch value {
        case let string as String:
            raw = string
        case let blocks as [[String: Any]]:
            raw = blocks.compactMap { $0["text"] as? String }.joined(separator: " ")
        default:
            raw = ""
        }
        return raw
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Web links

    /// Deep link into the ClickUp web app for one chat. Not part of the
    /// documented API, so the shapes live here alone — both were copied out of
    /// the running web app on 17.9.2026 and differ by chat kind:
    ///
    ///     DM / group DM   https://app.clickup.com/<workspace>/chat/r/<channel>
    ///     Channel         https://app.clickup.com/<workspace>/v/cn/<channel>
    ///
    /// A route ClickUp does not know redirects to the workspace chat home
    /// instead of reporting an error, so a wrong shape looks like "the wrong
    /// chat opened". When the kind is unknown, the id decides: channel ids are
    /// `4-<list>-8`, DM ids start with the workspace prefix.
    static func webURL(workspaceID: String, channelID: String, kind: ClickUpChatKind) -> URL? {
        let route: String
        switch kind {
        case .channel:
            route = "v/cn"
        case .dm, .groupDM:
            route = "chat/r"
        case .unknown:
            route = channelID.hasPrefix("4-") ? "v/cn" : "chat/r"
        }
        return URL(string: "https://app.clickup.com/\(path: workspaceID)/\(route)/\(path: channelID)")
    }

    // MARK: - Transport

    private func get(_ path: String) async throws -> [String: Any] {
        guard let url = URL(string: Self.host + path) else {
            throw ClickUpError(message: "Bad ClickUp request")
        }
        var request = URLRequest(url: url)
        request.setValue(token, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(status) else {
            let body = String(decoding: data.prefix(300), as: UTF8.self)
            log.error("GET \(path, privacy: .public) → HTTP \(status): \(body, privacy: .public)")
            throw ClickUpError(message: Self.message(for: status))
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ClickUpError(message: "Unexpected ClickUp response")
        }
        return json
    }

    private static func message(for status: Int) -> String {
        switch status {
        case 401: "Token invalid — check Settings"
        case 403: "Token has no access to Chat"
        case 429: "Rate limited by ClickUp"
        default: "ClickUp error \(status)"
        }
    }

    // MARK: - Lenient JSON

    /// List responses wrap their payload in `data`; some builds use the plural
    /// resource name instead. Accept both.
    private func list(in json: [String: Any], _ keys: String...) -> [[String: Any]] {
        for key in ["data"] + keys {
            if let array = json[key] as? [[String: Any]] { return array }
        }
        return []
    }

    private func string(_ value: Any?) -> String? {
        switch value {
        case let string as String: string.isEmpty ? nil : string
        case let number as NSNumber: number.stringValue
        default: nil
        }
    }

    private func int(_ value: Any?) -> Int? {
        switch value {
        case let number as NSNumber: number.intValue
        case let string as String: Int(string)
        default: nil
        }
    }

    private func bool(_ value: Any?) -> Bool? {
        switch value {
        case let number as NSNumber: number.boolValue
        case let string as String: string == "true"
        default: nil
        }
    }

    /// Timestamps arrive as epoch milliseconds, sometimes as a string,
    /// occasionally (docs endpoints) as ISO 8601.
    static func date(_ value: Any?) -> Date? {
        switch value {
        case let number as NSNumber: epoch(number.doubleValue)
        case let string as String: Double(string).flatMap(epoch) ?? ISO8601DateFormatter().date(from: string)
        default: nil
        }
    }

    private static func epoch(_ value: Double) -> Date? {
        guard value > 0 else { return nil }
        // Milliseconds since 1970; a plain second count would land in the 1970s.
        return Date(timeIntervalSince1970: value > 1e11 ? value / 1000 : value)
    }

    private func logShapeOnce(_ what: String, _ json: [String: Any]) {
        Self.shapeLock.lock()
        let isNew = Self.loggedShapes.insert(what).inserted
        Self.shapeLock.unlock()
        guard isNew else { return }
        var keys = json.keys.sorted().joined(separator: ",")
        if let first = (json["data"] as? [[String: Any]])?.first {
            keys += " | item: " + first.keys.sorted().joined(separator: ",")
        }
        log.info("\(what, privacy: .public) response keys: \(keys, privacy: .public)")
    }

    private static let shapeLock = NSLock()
    private static var loggedShapes: Set<String> = []
}

private extension String.StringInterpolation {
    /// Path segments come from settings and API responses — never interpolate
    /// them raw into a URL. Channel ids look like `2kypu1yx-31215` or
    /// `4-90155381852-8`, so dashes and underscores have to survive.
    mutating func appendInterpolation(path value: String) {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        appendLiteral(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
    }
}
