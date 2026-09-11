import Foundation
import Observation
import os

/// One local clone and how it compares to its remote.
struct LocalRepo: Identifiable, Equatable {
    /// Where the local branch stands relative to the same branch on the remote.
    enum Sync: Equatable {
        case inSync
        case ahead(Int)
        /// `count` is nil when the remote moved to a commit we do not have
        /// locally — telling how far behind we are would need a fetch.
        case behind(count: Int?)
        case diverged(ahead: Int, behind: Int)
        /// The branch exists only locally; it has never been pushed.
        case noRemoteBranch
        case noRemote
        case unreachable
    }

    var id: String { path }
    let path: String
    /// Display name — the folder name, prefixed with its parent when that alone
    /// would be ambiguous (e.g. "inTouch/backend").
    var name: String
    var branch: String
    var sync: Sync
    var changedFiles: Int

    /// True when the user still has something to hand over to the remote:
    /// unpushed commits, an unpushed branch, or uncommitted work.
    var needsPush: Bool {
        if changedFiles > 0 { return true }
        switch sync {
        case .ahead, .diverged, .noRemoteBranch: return true
        case .inSync, .behind, .noRemote, .unreachable: return false
        }
    }

    /// Everything that is not plainly in sync — a push, a pull, or a lookup
    /// that did not come back.
    var needsAttention: Bool {
        if needsPush { return true }
        switch sync {
        case .behind, .unreachable: return true
        case .inSync, .ahead, .diverged, .noRemoteBranch, .noRemote: return false
        }
    }
}

@Observable
final class LocalRepoService {
    private(set) var repos: [LocalRepo] = []
    private(set) var lastScan: Date?
    private(set) var error: String?
    /// False while no scan root is configured.
    private(set) var configured = false
    /// A scan is running; `repos` fills up while it does.
    private(set) var isScanning = false
    /// Clones found on disk — the denominator while results are still coming in.
    private(set) var discovered = 0

    private let log = Logger(subsystem: "com.maxvogt.deskboard", category: "repos")
    /// The work is network-bound (one `ls-remote` per clone), so a dozen at a
    /// time roughly halves the scan: measured 6.4 s at 6, 3.6 s at 12 for 25 repos.
    private static let maxParallelRepos = 12

    /// Repos with unpushed commits / uncommitted work, worst first.
    var attention: [LocalRepo] {
        repos.filter(\.needsAttention).sorted { lhs, rhs in
            let (l, r) = (Self.severity(lhs), Self.severity(rhs))
            return l == r ? lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending : l < r
        }
    }

    var inSyncCount: Int { repos.filter { !$0.needsAttention }.count }
    var needsPushCount: Int { repos.filter(\.needsPush).count }

    private static func severity(_ repo: LocalRepo) -> Int {
        switch repo.sync {
        case .diverged: return 0
        case .noRemoteBranch: return 1
        case .ahead: return repo.changedFiles > 0 ? 2 : 3
        case .inSync: return 4      // dirty only
        case .behind: return 5
        case .unreachable: return 6
        case .noRemote: return 7
        }
    }

    func refresh() async {
        if Demo.active {
            configured = true
            repos = Demo.localRepos
            lastScan = Date()
            error = nil
            return
        }
        let roots = AppSettings.shared.repoScanRoots
        guard !roots.isEmpty else {
            configured = false
            repos = []
            return
        }
        configured = true
        isScanning = true
        defer { isScanning = false }
        let locations = await offMainQueue { RepoScanner.discover(roots: roots) }
        discovered = locations.count
        guard !locations.isEmpty else {
            repos = []
            lastScan = Date()
            error = "No git repositories under the configured folders"
            return
        }

        // Results are published as they land — a full sweep of 25 clones takes a
        // few seconds, and an empty card for that long reads as broken.
        var found: [LocalRepo] = []
        await withTaskGroup(of: LocalRepo.self) { group in
            var next = 0
            func addTask() {
                guard next < locations.count else { return }
                let location = locations[next]
                next += 1
                group.addTask {
                    await offMainQueue { RepoScanner.status(of: location) }
                }
            }
            for _ in 0..<min(Self.maxParallelRepos, locations.count) { addTask() }
            while let repo = await group.next() {
                found.append(repo)
                repos = found
                addTask()
            }
        }
        repos = found
        lastScan = Date()
        error = nil
        log.notice("""
            scanned \(locations.count, privacy: .public) repos: \
            \(found.filter(\.needsPush).count, privacy: .public) need a push, \
            \(found.filter { !$0.needsAttention }.count, privacy: .public) in sync
            """)
    }

}

/// Blocking `git` calls must not sit on the cooperative thread pool.
private let gitQueue = DispatchQueue(
    label: "com.maxvogt.deskboard.git", qos: .utility, attributes: .concurrent)

private func offMainQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
    await withCheckedContinuation { continuation in
        gitQueue.async { continuation.resume(returning: work()) }
    }
}

// MARK: - Scanning and git plumbing

enum RepoScanner {
    struct Location: Sendable {
        let path: String
        let name: String
    }

    /// Folders that never contain a repo worth listing but do contain thousands
    /// of files.
    private static let skipped: Set<String> = [
        "node_modules", "Pods", "DerivedData", "build", ".build", "dist", "vendor",
        "target", "Carthage", "Library", "venv", "__pycache__",
    ]
    private static let maxDepth = 3

    /// Breadth-first walk of the scan roots, looking for `.git` at every level.
    /// Nested repos are kept (a monorepo folder and its sub-clones both count).
    static func discover(roots: [String]) -> [Location] {
        let fileManager = FileManager.default
        var paths: [String] = []
        var seen = Set<String>()

        for root in roots {
            let expanded = (root as NSString).expandingTildeInPath
            var frontier = [(path: expanded, depth: 0)]
            while let (path, depth) = frontier.popLast() {
                if fileManager.fileExists(atPath: path + "/.git"), seen.insert(path).inserted {
                    paths.append(path)
                }
                guard depth < maxDepth,
                      let children = try? fileManager.contentsOfDirectory(atPath: path) else { continue }
                for child in children where !child.hasPrefix(".") && !skipped.contains(child) {
                    let childPath = path + "/" + child
                    var isDirectory: ObjCBool = false
                    guard fileManager.fileExists(atPath: childPath, isDirectory: &isDirectory),
                          isDirectory.boolValue else { continue }
                    // Don't follow symlinks — they invite cycles and duplicates.
                    let attributes = try? fileManager.attributesOfItem(atPath: childPath)
                    guard (attributes?[.type] as? FileAttributeType) != .typeSymbolicLink else { continue }
                    frontier.append((childPath, depth + 1))
                }
            }
        }
        let expandedRoots = Set(roots.map { (($0 as NSString).expandingTildeInPath as NSString).standardizingPath })
        return names(for: paths.sorted(), roots: expandedRoots)
    }

    /// Folder name, disambiguated with the parent folder when it repeats
    /// (two `poddie-backend` clones, `inTouch` and `inTouch/backend`, …).
    /// A clone sitting directly in a scan root keeps its plain name — prefixing
    /// it with the root folder ("Documents/inTouch") says nothing.
    private static func names(for paths: [String], roots: Set<String>) -> [Location] {
        var counts: [String: Int] = [:]
        for path in paths { counts[(path as NSString).lastPathComponent, default: 0] += 1 }
        return paths.map { path in
            let leaf = (path as NSString).lastPathComponent
            let parentPath = ((path as NSString).deletingLastPathComponent as NSString).standardizingPath
            guard counts[leaf, default: 0] > 1, !roots.contains(parentPath) else {
                return Location(path: path, name: leaf)
            }
            let parent = (parentPath as NSString).lastPathComponent
            return Location(path: path, name: parent.isEmpty ? leaf : "\(parent)/\(leaf)")
        }
    }

    // MARK: Status of a single repo

    static func status(of location: Location) -> LocalRepo {
        func repo(_ branch: String, _ sync: LocalRepo.Sync, _ changed: Int) -> LocalRepo {
            LocalRepo(path: location.path, name: location.name, branch: branch,
                      sync: sync, changedFiles: changed)
        }

        let branch = Git.run(["rev-parse", "--abbrev-ref", "HEAD"], in: location.path) ?? ""
        // `--porcelain` counts staged, unstaged and untracked entries alike.
        let changed = Git.run(["status", "--porcelain"], in: location.path)
            .map { $0.isEmpty ? 0 : $0.split(separator: "\n").count } ?? 0
        guard !branch.isEmpty, branch != "HEAD" else {
            // Detached HEAD (or an empty repo): nothing meaningful to compare.
            return repo(branch.isEmpty ? "—" : "detached", .noRemoteBranch, changed)
        }
        guard let localSHA = Git.run(["rev-parse", "HEAD"], in: location.path) else {
            return repo(branch, .noRemoteBranch, changed)
        }
        // The branch's own remote if it has one, otherwise the default.
        let remote = Git.run(["config", "--get", "branch.\(branch).remote"], in: location.path)
            ?? Git.run(["remote"], in: location.path)?.split(separator: "\n").first.map(String.init)
        guard let remote, !remote.isEmpty else { return repo(branch, .noRemote, changed) }

        // Read-only remote query: no fetch, nothing written into .git.
        let remoteURL = Git.run(["remote", "get-url", remote], in: location.path) ?? ""
        guard let listing = Git.run(
            ["ls-remote", "--heads", remote, "refs/heads/" + branch],
            in: location.path, timeout: 25, remoteURL: remoteURL) else {
            return repo(branch, .unreachable, changed)
        }
        guard let remoteSHA = listing.split(separator: "\n").first?
            .split(whereSeparator: \.isWhitespace).first.map(String.init), !remoteSHA.isEmpty else {
            return repo(branch, .noRemoteBranch, changed)
        }
        if remoteSHA == localSHA { return repo(branch, .inSync, changed) }
        // Counting needs the remote commit in the local object store.
        guard Git.succeeds(["cat-file", "-e", remoteSHA + "^{commit}"], in: location.path) else {
            return repo(branch, .behind(count: nil), changed)
        }
        // "<behind>\t<ahead>" relative to the remote tip.
        let counts = Git.run(["rev-list", "--left-right", "--count", "\(remoteSHA)...HEAD"],
                             in: location.path)?
            .split(whereSeparator: \.isWhitespace).compactMap { Int($0) } ?? []
        guard counts.count == 2 else { return repo(branch, .unreachable, changed) }
        let (behind, ahead) = (counts[0], counts[1])
        switch (ahead, behind) {
        case (0, 0): return repo(branch, .inSync, changed)
        case (_, 0): return repo(branch, .ahead(ahead), changed)
        case (0, _): return repo(branch, .behind(count: behind), changed)
        default: return repo(branch, .diverged(ahead: ahead, behind: behind), changed)
        }
    }
}

/// Minimal wrapper around the `git` CLI. Never interactive: a missing
/// credential or an unreachable host fails fast instead of hanging the widget.
private enum Git {
    static let executable: String = {
        ["/usr/bin/git", "/opt/homebrew/bin/git", "/usr/local/bin/git"]
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/usr/bin/git"
    }()

    /// `remoteURL` is only passed for commands that talk to a remote; it decides
    /// whether the GitHub CLI token can stand in for the credential helper.
    static func run(_ arguments: [String], in directory: String,
                    timeout: TimeInterval = 15, remoteURL: String? = nil) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        // `credential.helper=` disables osxkeychain for this call. Deskboard is
        // only ad-hoc signed, so its signature changes with every build and the
        // keychain would ask for the login password once per repository.
        process.arguments = ["-C", directory, "-c", "credential.helper="] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_TERMINAL_PROMPT"] = "0"     // never prompt for credentials
        environment["GIT_ASKPASS"] = "/usr/bin/true"
        environment["SSH_ASKPASS"] = "/usr/bin/true"
        environment["SSH_ASKPASS_REQUIRE"] = "never"
        environment["GIT_OPTIONAL_LOCKS"] = "0"      // don't fight the user's index lock
        // Batch mode keeps ssh from asking for a key passphrase on the console.
        environment["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes -o ConnectTimeout=10"
        // Private HTTPS remotes need a credential; take the one the gh CLI already
        // holds and pass it through the environment, never argv (`ps` is readable).
        if let remoteURL, remoteURL.hasPrefix("https://github.com/"),
           let token = GitHubCLI.token() {
            let basic = Data("x-access-token:\(token)".utf8).base64EncodedString()
            environment["GIT_CONFIG_COUNT"] = "1"
            environment["GIT_CONFIG_KEY_0"] = "http.extraHeader"
            environment["GIT_CONFIG_VALUE_0"] = "Authorization: Basic \(basic)"
        }
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        guard (try? process.run()) != nil else { return nil }

        let watchdog = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: watchdog)
        // Drain before waiting so a chatty command can't fill the pipe buffer.
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        watchdog.cancel()

        guard process.terminationStatus == 0 else { return nil }
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func succeeds(_ arguments: [String], in directory: String) -> Bool {
        run(arguments, in: directory) != nil
    }
}
