import AppKit
import Foundation

/// Demo mode for screenshots and UI work. `Deskboard --demo` makes every widget
/// show fixed sample data and never touches the network, the keychain, the
/// calendar store or external tools. `--appearance=light|dark|darkColor` pins
/// the appearance for that launch only (nothing is written to UserDefaults).
///
/// The flag is simply never set in normal use, so nothing here is compiled out.
enum Demo {
    static let active = ProcessInfo.processInfo.arguments.contains("--demo")

    static var appearanceOverride: Appearance? {
        ProcessInfo.processInfo.arguments
            .first { $0.hasPrefix("--appearance=") }
            .flatMap { Appearance(rawValue: String($0.dropFirst("--appearance=".count))) }
    }

    // MARK: - Time helpers (relative to now, so screenshots never look stale)

    private static var startOfDay: Date { Calendar.current.startOfDay(for: Date()) }

    /// `minutes` ago, but never before today started (the Claude widget only shows today).
    private static func ago(minutes: Double) -> Date {
        max(startOfDay.addingTimeInterval(60), Date().addingTimeInterval(-minutes * 60))
    }

    private static func inHours(_ hours: Double) -> Date { Date().addingTimeInterval(hours * 3600) }

    private static func day(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let calendar = Calendar.current
        let base = calendar.date(byAdding: .day, value: offset, to: startOfDay)!
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)!
    }

    private static func millis(_ date: Date) -> Double { date.timeIntervalSince1970 * 1000 }

    // MARK: - Today / weather

    static let weather = WeatherSnapshot(
        place: "Berlin", temperature: 21.4, todayMin: 14.2, todayMax: 24.8, weatherCode: 2)

    // MARK: - System

    static let system = SystemSnapshot(
        cpuPercent: 23,
        memUsed: 18 * 1024 * 1024 * 1024 + 650 * 1024 * 1024,
        memTotal: 36 * 1024 * 1024 * 1024,
        diskFree: 412_000_000_000,
        diskTotal: 1_000_000_000_000,
        netDownBps: 1_540_000,
        netUpBps: 220_000,
        volumes: [
            ExternalVolume(id: "/Volumes/Archive", name: "Archive 4TB",
                           free: 1_240_000_000_000, total: 4_000_000_000_000, readOnly: false),
            ExternalVolume(id: "/Volumes/Backup", name: "Time Machine",
                           free: 180_000_000_000, total: 2_000_000_000_000, readOnly: false),
        ])

    // MARK: - Batteries

    static let batteries = [
        DeviceBattery(id: "mac", name: "MacBook Pro", percent: 84, charging: false),
        DeviceBattery(id: "ipad", name: "iPad Pro", percent: 62, charging: true),
        DeviceBattery(id: "iphone", name: "iPhone", percent: 91, charging: false),
    ]

    // MARK: - Test devices

    static var testDevices: [TestDevice] {
        [
            TestDevice(id: "iphone", holder: "VETO", since: ago(minutes: 40),
                       purpose: "verify portrait lock on the latest build", requestedBy: nil),
            TestDevice(id: "moto", holder: "GAP-FILLER", since: ago(minutes: 6),
                       purpose: "area 02 tab bar pass, dark mode", requestedBy: "VETO"),
            TestDevice(id: "sim", holder: nil, since: nil, purpose: "", requestedBy: nil),
            TestDevice(id: "audit-sim", holder: "GAP-FILLER", since: ago(minutes: 95),
                       purpose: "signed in, feed; interactive session", requestedBy: nil),
            TestDevice(id: "audit-emu", holder: nil, since: nil, purpose: "", requestedBy: nil),
        ]
    }

    static let testDeviceRoles = [
        TestDeviceRole(id: "VETO", session: "session-12"),
        TestDeviceRole(id: "GAP-FILLER", session: "session-34"),
    ]

    // MARK: - Claude Code

    static var claudeTasks: [ClaudeTask] {
        func task(_ id: String, _ title: String, _ status: String, _ project: String, minutesAgo: Double) -> ClaudeTask {
            let updated = ago(minutes: minutesAgo)
            return ClaudeTask(
                id: id, title: title, status: status, source: "claude-code", project: project,
                created_at: millis(updated.addingTimeInterval(-1800)), updated_at: millis(updated),
                completed_at: ["done", "failed"].contains(status) ? millis(updated) : nil)
        }
        return [
            task("t1", "Refactor auth middleware for the API worker", "running", "status-api", minutesAgo: 1),
            task("t2", "Add pagination to the orders endpoint", "waiting", "shop-backend", minutesAgo: 6),
            task("t3", "Write the migration guide for v2 settings", "running", "docs", minutesAgo: 0.5),
            task("t4", "Fix flaky calendar test on CI", "done", "deskboard", minutesAgo: 48),
            task("t5", "Rename theme tokens to match the design system", "done", "deskboard", minutesAgo: 95),
            task("t6", "Investigate IMAP timeout after network change", "failed", "deskboard", minutesAgo: 140),
        ]
    }

    static var rateLimits: [ClaudeRateLimit] {
        [
            ClaudeRateLimit(id: "five_hour", title: "Session", percent: 34, resetsAt: inHours(2.3)),
            ClaudeRateLimit(id: "seven_day", title: "Week · all", percent: 12, resetsAt: inHours(70)),
            ClaudeRateLimit(id: "scoped", title: "Week · Fable", percent: 8, resetsAt: inHours(70)),
        ]
    }

    static let usage = ClaudeUsage(
        inputTokens: 120_000, outputTokens: 86_300,
        cacheReadTokens: 3_600_000, cacheCreationTokens: 480_000, sessions: 6)

    // MARK: - Spotify

    /// A track that has been playing since `started`, looping over its length.
    static func spotify(started: Date) -> SpotifyPlayback {
        let duration: TimeInterval = 227
        let elapsed = Date().timeIntervalSince(started) + 83
        return SpotifyPlayback(
            trackID: "demo", title: "Glass Harbour", artist: "Lowlight Ensemble", album: "Still Water",
            artworkURL: nil, duration: duration, position: elapsed.truncatingRemainder(dividingBy: duration),
            isPlaying: true, fetchedAt: Date())
    }

    /// Drawn locally so demo mode stays offline.
    static let spotifyArtwork: NSImage = {
        let size = NSSize(width: 300, height: 300)
        let image = NSImage(size: size)
        image.lockFocus()
        NSGradient(colors: [NSColor(hex: 0x1F3A5F), NSColor(hex: 0x6FA3C7), NSColor(hex: 0xE8C9A0)])!
            .draw(in: NSRect(origin: .zero, size: size), angle: 60)
        NSColor(hex: 0x0F1E33).withAlphaComponent(0.55).setFill()
        NSBezierPath(ovalIn: NSRect(x: 165, y: 45, width: 110, height: 110)).fill()
        NSColor.white.withAlphaComponent(0.35).setFill()
        NSBezierPath(rect: NSRect(x: 0, y: 200, width: 300, height: 3)).fill()
        image.unlockFocus()
        return image
    }()

    // MARK: - Reminders

    static let reminderAreas = [
        ReminderAreaDTO(id: "groceries", name: "Groceries", color_index: 2, item_count: 7, open_count: 5),
        ReminderAreaDTO(id: "home", name: "Home", color_index: 4, item_count: 3, open_count: 2),
        ReminderAreaDTO(id: "work", name: "Work", color_index: 0, item_count: 4, open_count: 3),
    ]

    static func reminderItems(for area: String) -> [ReminderItemDTO] {
        func item(_ id: Int, _ text: String, done: Bool = false, heading: Bool = false) -> ReminderItemDTO {
            ReminderItemDTO(id: id, area: area, type: heading ? "heading" : "text",
                            heading_level: heading ? 1 : nil, text: text, done: done, sort: id)
        }
        switch area {
        case "groceries":
            return [
                item(1, "Oat milk", done: true), item(2, "Coffee beans"), item(3, "Tomatoes"),
                item(4, "Bread", done: true), item(5, "Weekend", heading: true),
                item(6, "Charcoal for the grill"), item(7, "Lemons"),
            ]
        case "home":
            return [item(1, "Water the plants"), item(2, "Book chimney sweep", done: true), item(3, "Replace hallway bulb")]
        default:
            return [
                item(1, "Send invoice to Acme"), item(2, "Review PR #2"),
                item(3, "Prepare Thursday demo", done: true), item(4, "Renew domain"),
            ]
        }
    }

    // MARK: - Mail

    static let webmailBase = "https://mail.example.com"

    static var mails: [MailSummary] {
        [
            MailSummary(id: 6, uid: 600, subject: "Re: Dashboard layout feedback", from: "Sarah Lindqvist", date: ago(minutes: 25), unread: true),
            MailSummary(id: 5, uid: 500, subject: "[deskboard] PR #2: Appearance modes", from: "GitHub", date: ago(minutes: 70), unread: true),
            MailSummary(id: 4, uid: 400, subject: "Your certificate expires in 30 days", from: "Apple Developer", date: Date().addingTimeInterval(-3 * 3600), unread: false),
            MailSummary(id: 3, uid: 300, subject: "Lunch on Friday?", from: "Jonas Weber", date: day(-1, 17, 40), unread: false),
            MailSummary(id: 2, uid: 200, subject: "API changelog — September", from: "Open-Meteo", date: day(-2, 9, 5), unread: false),
            MailSummary(id: 1, uid: 100, subject: "Weekly usage summary", from: "Cloudflare", date: day(-3, 6, 0), unread: false),
        ]
    }

    // MARK: - ClickUp

    static let clickUpWorkspaceID = "9000000"

    static var clickUpMessages: [ClickUpMessage] {
        func message(_ id: Int, _ author: String, _ text: String, _ label: String?,
                     minutesAgo: Double, unread: Bool = true) -> ClickUpMessage {
            ClickUpMessage(
                id: "m\(id)", channelID: "c\(id)",
                channelKind: label == nil ? .dm : .channel,
                channelLabel: label, author: author,
                text: text, date: ago(minutes: minutesAgo), unread: unread)
        }
        return [
            message(1, "Sarah Lindqvist", "Can you take a look at order 4412 before noon?",
                    "Order Management", minutesAgo: 8),
            message(2, "Jonas Weber", "Approval is out, you are good to go 👍", nil, minutesAgo: 34),
            message(3, "Mira Kalb", "Banner assets are in the shared drive now",
                    "Discount Campaign", minutesAgo: 96),
            message(4, "Tobias Renk", "Standup moved to 10:15 tomorrow", "Group DM", minutesAgo: 140),
            message(5, "Elena Fischer", "Thanks for the quick fix!", nil, minutesAgo: 210, unread: false),
        ]
    }

    // MARK: - GitHub

    static let pullRequests = [
        GitHubPR(id: 1, title: "Appearance modes and native full screen", repo: "deskboard", number: 2, updated: Date().addingTimeInterval(-2 * 3600)),
        GitHubPR(id: 2, title: "Add reminders addon endpoint", repo: "notes-backend", number: 41, updated: Date().addingTimeInterval(-26 * 3600)),
        GitHubPR(id: 3, title: "Heal stale locks on begin", repo: "status-api", number: 17, updated: Date().addingTimeInterval(-50 * 3600)),
    ]

    static var localRepos: [LocalRepo] {
        func repo(_ name: String, _ branch: String, _ sync: LocalRepo.Sync, changed: Int = 0) -> LocalRepo {
            LocalRepo(path: "/Users/demo/Code/" + name, name: name, branch: branch,
                      sync: sync, changedFiles: changed)
        }
        return [
            repo("deskboard", "main", .ahead(3), changed: 2),
            repo("status-api", "main", .ahead(2)),
            repo("notes-backend", "feature/reminders", .noRemoteBranch),
            repo("dashboard-docs", "main", .inSync, changed: 4),
            repo("infra-scripts", "main", .diverged(ahead: 1, behind: 2)),
            repo("website", "main", .behind(count: 4)),
            repo("api-gateway", "main", .inSync),
            repo("design-tokens", "main", .inSync),
            repo("kpi-worker", "main", .inSync),
            repo("mail-mcp", "main", .inSync),
            repo("storage-worker", "main", .inSync),
            repo("checklists", "main", .inSync),
            repo("chat-prototype", "main", .inSync),
            repo("proxy", "main", .inSync),
        ]
    }
}
