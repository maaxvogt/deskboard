import SwiftUI

/// Open pull requests plus a sync overview of every local clone: which repos
/// still have work to hand over to the remote, and how many are up to date.
struct GitHubWidget: View {
    @State private var service = GitHubService()
    @State private var repoService = LocalRepoService()
    @State private var isRefreshing = false

    var body: some View {
        WidgetCard("GitHub", tint: Theme.tintGitHub) {
            content
        } accessory: {
            WidgetRefreshButton(
                isRefreshing: isRefreshing || repoService.isScanning,
                help: "Check repositories now", action: refresh)
        }
        .task {
            await load()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                await load()
            }
        }
    }

    /// Sequential on purpose: the repo scan already fans out internally, and a
    /// task group would run both services off the main actor.
    private func load() async {
        await service.refresh()
        await repoService.refresh()
    }

    private func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        Task {
            let started = Date()
            await load()
            let elapsed = Date().timeIntervalSince(started)
            if elapsed < 0.45 { try? await Task.sleep(for: .seconds(0.45 - elapsed)) }
            isRefreshing = false
        }
    }

    @ViewBuilder
    private var content: some View {
        if !service.configured && !repoService.configured {
            WidgetPlaceholder(text: AppSettings.shared.githubUser.isEmpty
                ? "Add your GitHub username and a repository folder in Settings"
                : "No GitHub token — sign in with the gh CLI or add one in Settings")
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    if repoService.configured { repositorySection }
                    if service.configured {
                        pullRequestSection
                            .padding(.top, repoService.configured ? 10 : 0)
                    }
                }
            }
        }
    }

    // MARK: Pull requests

    @ViewBuilder
    private var pullRequestSection: some View {
        sectionLabel("OPEN PULL REQUESTS")
        if let error = service.error, service.openPRs.isEmpty {
            note(error, color: Theme.bad)
        } else if service.openPRs.isEmpty {
            note(service.scopeHint ?? "None open")
        } else {
            ForEach(service.openPRs.prefix(4)) { pr in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.triangle.pull")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.ok)
                        .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pr.title)
                            .font(Theme.bodyMedium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text("\(pr.repo) #\(pr.number)")
                            .font(Theme.caption)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(.vertical, 3)
            }
            if let hint = service.scopeHint {
                note(hint)
            }
        }
    }

    // MARK: Local repositories

    @ViewBuilder
    private var repositorySection: some View {
        sectionLabel("REPOSITORIES", trailing: repoSummary)
        if repoService.repos.isEmpty {
            note(repoService.lastScan == nil ? "Scanning…" : (repoService.error ?? "No repositories found"))
        } else {
            ForEach(repoService.attention) { repo in
                repoRow(repo)
            }
            if !repoService.isScanning {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.ok)
                    Text(inSyncText)
                        .font(Theme.caption)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.top, repoService.attention.isEmpty ? 2 : 6)
            }
        }
    }

    /// "26 · 5 need a push" — while the sweep runs it counts up instead.
    private var repoSummary: String? {
        guard !repoService.repos.isEmpty else { return nil }
        let total = repoService.repos.count
        if repoService.isScanning {
            return "\(total)/\(repoService.discovered)"
        }
        let pending = repoService.needsPushCount
        return pending == 0 ? "\(total)" : "\(total) · \(pending) need a push"
    }

    private var inSyncText: String {
        let count = repoService.inSyncCount
        if repoService.attention.isEmpty {
            return count == 1 ? "The one repository is in sync" : "All \(count) repositories in sync"
        }
        return count == 1 ? "1 repository in sync" : "\(count) repositories in sync"
    }

    /// One line per repo. The card is barely 230 pt wide, so the state is drawn
    /// as glyph + count (↑ to push, ↓ to pull, ✎ uncommitted) and spelled out in
    /// the tooltip; the branch is only worth showing when it isn't the default.
    private func repoRow(_ repo: LocalRepo) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor(repo))
                .frame(width: 6, height: 6)
            label(repo)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            statusBadges(repo)
                .fixedSize()
        }
        .padding(.vertical, 3)
        .help(helpText(repo))
    }

    /// Name, with the branch appended as a second run so both truncate together
    /// instead of leaving a one-glyph stub of the branch behind.
    private func label(_ repo: LocalRepo) -> Text {
        let name = Text(repo.name)
            .font(Theme.bodyMedium)
            .foregroundColor(Theme.text)
        guard let branch = sideBranch(repo) else { return name }
        return name + Text("  " + branch)
            .font(Theme.caption)
            .foregroundColor(Theme.faint)
    }

    /// The checked-out branch, unless it is the repo's ordinary trunk.
    private func sideBranch(_ repo: LocalRepo) -> String? {
        ["main", "master", "—"].contains(repo.branch) ? nil : repo.branch
    }

    @ViewBuilder
    private func statusBadges(_ repo: LocalRepo) -> some View {
        HStack(spacing: 7) {
            switch repo.sync {
            case .inSync:
                EmptyView()
            case .ahead(let count):
                badge("arrow.up", count, Theme.warn)
            case .behind(let count):
                badge("arrow.down", count, Theme.accent)
            case .diverged(let ahead, let behind):
                badge("arrow.up", ahead, Theme.bad)
                badge("arrow.down", behind, Theme.accent)
            case .noRemoteBranch:
                Text("unpushed")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.bad)
            case .noRemote:
                Text("no remote")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.faint)
            case .unreachable:
                Image(systemName: "wifi.slash")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.faint)
            }
            if repo.changedFiles > 0 {
                badge("pencil", repo.changedFiles, Theme.muted)
            }
            if case .inSync = repo.sync, repo.changedFiles == 0 {
                Text("in sync")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    private func badge(_ symbol: String, _ count: Int?, _ color: Color) -> some View {
        HStack(spacing: 2) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
            Text(count.map(String.init) ?? "?")
                .font(Theme.caption)
                .monospacedDigit()
        }
        .foregroundStyle(color)
    }

    /// The long form the row has no room for.
    private func helpText(_ repo: LocalRepo) -> String {
        var lines = ["\(repo.name) · \(repo.branch)"]
        switch repo.sync {
        case .inSync:
            lines.append("Up to date with the remote")
        case .ahead(let count):
            lines.append("\(count) commit\(count == 1 ? "" : "s") to push")
        case .behind(let count):
            lines.append(count.map { "\($0) commit\($0 == 1 ? "" : "s") to pull" }
                ?? "The remote has moved on — fetch to see how far")
        case .diverged(let ahead, let behind):
            lines.append("Diverged: \(ahead) to push, \(behind) to pull")
        case .noRemoteBranch:
            lines.append("This branch has never been pushed")
        case .noRemote:
            lines.append("No remote configured")
        case .unreachable:
            lines.append("Could not reach the remote")
        }
        if repo.changedFiles > 0 {
            lines.append("\(repo.changedFiles) uncommitted change\(repo.changedFiles == 1 ? "" : "s")")
        }
        lines.append(repo.path)
        return lines.joined(separator: "\n")
    }

    private func dotColor(_ repo: LocalRepo) -> Color {
        switch repo.sync {
        case .diverged, .noRemoteBranch: return Theme.bad
        case .ahead: return Theme.warn
        case .behind: return Theme.accent
        case .noRemote, .unreachable: return Theme.faint
        case .inSync: return repo.changedFiles > 0 ? Theme.warn : Theme.ok
        }
    }

    // MARK: Shared bits

    private func sectionLabel(_ text: String, trailing: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .kerning(0.6)
                .foregroundStyle(Theme.faint)
            if let trailing {
                Spacer(minLength: 8)
                Text(trailing)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Theme.faint)
            }
        }
        .padding(.bottom, 2)
    }

    private func note(_ text: String, color: Color = Theme.faint) -> some View {
        Text(text)
            .font(Theme.caption)
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
    }
}
