import Foundation
import Observation
import os

struct GitHubPR: Identifiable {
    let id: Int
    var title: String
    var repo: String
    var number: Int
    var updated: Date?
}

@Observable
final class GitHubService {
    private(set) var openPRs: [GitHubPR] = []
    private(set) var error: String?
    private(set) var configured = false
    /// Set when the active token provably cannot see private repos (missing `repo` scope).
    private(set) var scopeHint: String?

    private let log = Logger(subsystem: "com.maxvogt.deskboard", category: "github")

    func refresh() async {
        if Demo.active {
            configured = true
            openPRs = Demo.pullRequests
            error = nil
            return
        }
        let settings = AppSettings.shared
        let settingsToken = settings.githubToken.isEmpty ? nil : settings.githubToken
        let cliToken = cliToken()
        guard let token = settingsToken ?? cliToken, !settings.githubUser.isEmpty else {
            configured = false
            return
        }
        configured = true
        do {
            var result = try await fetchOpenPRs(user: settings.githubUser, token: token)
            log.notice("""
                refresh via \(settingsToken != nil ? "settings" : "cli", privacy: .public) token \
                (\(Self.tokenKind(token), privacy: .public)): \(result.prs.count) PRs, \
                repo scope: \(result.seesPrivateRepos.map(String.init) ?? "unknown", privacy: .public)
                """)
            // A Settings token without access to private repos gets HTTP 200 and
            // an empty list; retry once with the gh CLI login before showing nothing.
            if result.prs.isEmpty,
               settingsToken != nil, let cliToken, cliToken != settingsToken,
               let retry = try? await fetchOpenPRs(user: settings.githubUser, token: cliToken),
               !retry.prs.isEmpty {
                result = retry
                log.notice("settings token returned nothing — using gh CLI token instead: \(retry.prs.count) PRs")
            }
            openPRs = result.prs
            error = nil
            if result.seesPrivateRepos == false {
                scopeHint = "Token lacks the 'repo' scope — PRs in private repos are hidden. "
                    + "Clear the token in Settings to use the gh CLI login instead."
            } else {
                scopeHint = nil
            }
        } catch let apiError as GitHubAPIError {
            self.error = apiError.message
            log.notice("refresh failed: \(apiError.message, privacy: .public)")
        } catch {
            self.error = "GitHub unreachable"
            log.notice("refresh failed: \(error, privacy: .public)")
        }
    }

    /// Token type by prefix ("gho_" = OAuth/CLI, "ghp_" = classic PAT,
    /// "gith" = fine-grained PAT). Never logs the token itself.
    private static func tokenKind(_ token: String) -> String {
        String(token.prefix(4))
    }

    /// Borrow the local `gh` CLI login.
    private func cliToken() -> String? { GitHubCLI.token() }

    struct GitHubAPIError: Error { let message: String }

    private func request(_ path: String, token: String) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://api.github.com" + path)!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        return request
    }

    private func check(_ response: URLResponse) throws {
        guard let status = (response as? HTTPURLResponse)?.statusCode else { return }
        switch status {
        case 200...299: return
        case 401: throw GitHubAPIError(message: "Token invalid — check Settings")
        case 403, 429: throw GitHubAPIError(message: "Rate limited or missing token scope")
        default: throw GitHubAPIError(message: "GitHub error \(status)")
        }
    }

    /// `seesPrivateRepos` is nil when the token type does not report scopes
    /// (fine-grained PATs send no `X-OAuth-Scopes` header).
    private func fetchOpenPRs(
        user: String, token: String
    ) async throws -> (prs: [GitHubPR], seesPrivateRepos: Bool?) {
        // Usernames are [A-Za-z0-9-], but never trust settings input in a URL.
        let safeUser = user.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let query = "is:pr+is:open+author:\(safeUser)"
        let (data, response) = try await URLSession.shared.data(
            for: request("/search/issues?q=\(query)&sort=updated&per_page=6", token: token))
        try check(response)
        var seesPrivateRepos: Bool?
        if let scopes = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "X-OAuth-Scopes") {
            seesPrivateRepos = scopes
                .components(separatedBy: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .contains("repo")
        }

        struct SearchResult: Decodable {
            struct Item: Decodable {
                let id: Int
                let title: String
                let number: Int
                let repository_url: String
                let updated_at: String
            }
            let items: [Item]
        }
        let result = try JSONDecoder().decode(SearchResult.self, from: data)
        let prs = result.items.map {
            GitHubPR(
                id: $0.id,
                title: $0.title,
                repo: $0.repository_url.components(separatedBy: "/repos/").last ?? "",
                number: $0.number,
                updated: ISO8601DateFormatter().date(from: $0.updated_at)
            )
        }
        return (prs, seesPrivateRepos)
    }
}

/// The `gh` CLI login, shared by the PR query and the repository scanner.
/// `gh` keeps its token in its own config, so reading it never prompts the
/// keychain — unlike git's `osxkeychain` credential helper.
enum GitHubCLI {
    private static let lock = NSLock()
    private static var cached: String??

    static func token() -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let token = read()
        cached = .some(token)
        return token
    }

    private static func read() -> String? {
        for path in ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
        where FileManager.default.isExecutableFile(atPath: path) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = ["auth", "token"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            guard (try? process.run()) != nil else { continue }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { continue }
            let token = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty { return token }
        }
        return nil
    }
}
