import Foundation
import Observation

/// App-wide configuration. Non-secret values live in UserDefaults,
/// credentials in the keychain. Singleton, observed by settings UI and widgets.
///
/// Every remote endpoint and account is empty until the user fills it in
/// under Settings (⌘,) — the app ships with no baked-in hosts or names.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    // MARK: Claude Status
    var claudeAPIBase: String {
        didSet { UserDefaults.standard.set(claudeAPIBase, forKey: "claudeAPIBase") }
    }
    var claudeToken: String {
        didSet { KeychainHelper.set(claudeToken, for: "claudeToken") }
    }

    // MARK: IMAP
    var imapHost: String { didSet { UserDefaults.standard.set(imapHost, forKey: "imapHost") } }
    var imapUser: String { didSet { UserDefaults.standard.set(imapUser, forKey: "imapUser") } }
    var imapPassword: String { didSet { KeychainHelper.set(imapPassword, for: "imapPassword") } }
    /// Base URL of the webmail that opens when a mail row is clicked, e.g.
    /// `https://mail.example.com`. Empty means the rows stay inert.
    var webmailBase: String { didSet { UserDefaults.standard.set(webmailBase, forKey: "webmailBase") } }

    // MARK: Flywalk
    /// Checkout of the Flywalk project. The widget runs `viz/serve.py` from
    /// there with that project's own `.venv`; empty means the card stays dark.
    var flywalkPath: String { didSet { UserDefaults.standard.set(flywalkPath, forKey: "flywalkPath") } }

    // MARK: GitHub
    var githubUser: String { didSet { UserDefaults.standard.set(githubUser, forKey: "githubUser") } }
    var githubToken: String { didSet { KeychainHelper.set(githubToken, for: "githubToken") } }
    /// Folders scanned (three levels deep) for local clones shown in the GitHub
    /// widget. Tildes are allowed and expanded when scanning.
    var repoScanRoots: [String] {
        didSet { UserDefaults.standard.set(repoScanRoots, forKey: "repoScanRoots") }
    }

    // MARK: inTouch
    var inTouchAPIBase: String { didSet { UserDefaults.standard.set(inTouchAPIBase, forKey: "inTouchAPIBase") } }
    var inTouchKey: String { didSet { KeychainHelper.set(inTouchKey, for: "inTouchKey") } }
    /// Folder of a shared test-device board (one `key=value` file per device, written by
    /// an external tool). Only read; empty keeps the Test Devices card dark.
    var deviceBoardPath: String { didSet { UserDefaults.standard.set(deviceBoardPath, forKey: "deviceBoardPath") } }

    // MARK: ClickUp
    /// Personal API token (`pk_…`) from ClickUp → Settings → Apps.
    var clickupToken: String { didSet { KeychainHelper.set(clickupToken, for: "clickupToken") } }
    /// Workspace to read chats from. Empty = the first one the token can see.
    var clickupWorkspaceID: String {
        didSet { UserDefaults.standard.set(clickupWorkspaceID, forKey: "clickupWorkspaceID") }
    }

    // MARK: Spotify
    /// Client ID of the user's own Spotify developer app (PKCE, no secret).
    var spotifyClientID: String { didSet { UserDefaults.standard.set(spotifyClientID, forKey: "spotifyClientID") } }

    // MARK: Weather
    var weatherPlace: String { didSet { UserDefaults.standard.set(weatherPlace, forKey: "weatherPlace") } }

    // MARK: Appearance / window
    var appearance: Appearance { didSet { UserDefaults.standard.set(appearance.rawValue, forKey: "appearance") } }
    var startFullScreen: Bool { didSet { UserDefaults.standard.set(startFullScreen, forKey: "startFullScreen") } }
    /// Display the dashboard was last moved to (NSScreenNumber as string).
    var lastDisplayID: String? { didSet { UserDefaults.standard.set(lastDisplayID, forKey: "lastDisplayID") } }

    private init() {
        let d = UserDefaults.standard
        claudeAPIBase = d.string(forKey: "claudeAPIBase") ?? ""
        // Convenience: the claude-status hooks keep their token in
        // ~/.claude/settings.json (env.CLAUDE_STATUS_TOKEN) — use it as the
        // default so the widget works on first launch.
        claudeToken = Self.secret("claudeToken") ?? Self.claudeTokenFromClaudeSettings() ?? ""
        imapHost = d.string(forKey: "imapHost") ?? ""
        imapUser = d.string(forKey: "imapUser") ?? ""
        imapPassword = Self.secret("imapPassword") ?? ""
        webmailBase = d.string(forKey: "webmailBase") ?? ""
        flywalkPath = d.string(forKey: "flywalkPath") ?? ""
        githubUser = d.string(forKey: "githubUser") ?? ""
        githubToken = Self.secret("githubToken") ?? ""
        repoScanRoots = d.stringArray(forKey: "repoScanRoots") ?? ["~/Documents"]
        inTouchAPIBase = d.string(forKey: "inTouchAPIBase") ?? ""
        inTouchKey = Self.secret("inTouchKey") ?? ""
        deviceBoardPath = d.string(forKey: "deviceBoardPath") ?? ""
        clickupToken = Self.secret("clickupToken") ?? ""
        clickupWorkspaceID = d.string(forKey: "clickupWorkspaceID") ?? ""
        spotifyClientID = d.string(forKey: "spotifyClientID") ?? ""
        weatherPlace = d.string(forKey: "weatherPlace") ?? ""
        // Demo launches pin the appearance and stay windowed; assignments in
        // init don't run didSet, so nothing is persisted.
        appearance = Demo.appearanceOverride
            ?? d.string(forKey: "appearance").flatMap(Appearance.init(rawValue:))
            ?? .auto
        startFullScreen = Demo.active ? false : (d.object(forKey: "startFullScreen") as? Bool ?? true)
        lastDisplayID = d.string(forKey: "lastDisplayID")
    }

    /// Keychain read that demo launches skip. The app is only ad-hoc signed, so
    /// its signature changes with every build and macOS then asks for the login
    /// password once per keychain item — which blocks a `--snapshot` run. Demo
    /// mode shows fixtures anyway (and is documented as not touching the keychain).
    private static func secret(_ key: String) -> String? {
        Demo.active ? nil : KeychainHelper.get(key)
    }

    private static func claudeTokenFromClaudeSettings() -> String? {
        let url = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/settings.json")
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let env = root["env"] as? [String: Any],
              let token = env["CLAUDE_STATUS_TOKEN"] as? String, !token.isEmpty else {
            return nil
        }
        return token
    }
}
