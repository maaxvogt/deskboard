import AppKit
import Observation
import SwiftUI
import os

/// Unread ClickUp chat messages across every chat of one workspace, newest
/// first. Read-only: opening a row hands the chat to the browser, the widget
/// never marks anything as read.
@Observable
final class ClickUpService {
    private(set) var messages: [ClickUpMessage] = []
    /// Unread messages the workspace reports in total — may exceed the rows shown.
    private(set) var unread = 0
    private(set) var error: String?
    private(set) var configured = false
    private(set) var workspaceID: String?

    /// Chats looked into per refresh, and rows the card shows. Only chats with
    /// something unread are read at all, so this is a ceiling, not a quota.
    private static let maxChats = 8
    private static let maxRows = 10

    private var workspace: ClickUpAPI.Workspace?
    private let log = Logger(subsystem: "com.maxvogt.deskboard", category: "clickup")

    func refresh() async {
        if Demo.active {
            configured = true
            messages = Demo.clickUpMessages
            unread = messages.filter(\.unread).count
            workspaceID = Demo.clickUpWorkspaceID
            return
        }
        let settings = AppSettings.shared
        let token = settings.clickupToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else {
            configured = false
            return
        }
        configured = true
        let api = ClickUpAPI(token: token)
        do {
            let workspace = try await resolvedWorkspace(api: api, preferred: settings.clickupWorkspaceID)
            let channels = try await api.channels(workspaceID: workspace.id)
            let plan = Self.chatsToRead(channels)
            log.info("""
                \(channels.count, privacy: .public) chats, \
                \(plan.chats.count, privacy: .public) with unread\
                \(plan.countsKnown ? "" : " (no counts in response — showing latest instead)", privacy: .public)
                """)
            let loaded = await Self.load(plan.chats, api: api, workspace: workspace)
            messages = Array(
                loaded
                    .sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
                    .prefix(Self.maxRows))
            unread = plan.countsKnown ? channels.reduce(0) { $0 + $1.unread } : 0
            error = nil
        } catch let clickUp as ClickUpError {
            error = clickUp.message
        } catch {
            self.error = "ClickUp unreachable"
            log.error("refresh failed: \(error, privacy: .public)")
        }
    }

    /// The workspace is resolved once per launch — its member names change far
    /// more slowly than the chats do.
    private func resolvedWorkspace(api: ClickUpAPI, preferred: String) async throws -> ClickUpAPI.Workspace {
        if let workspace, preferred.isEmpty || workspace.id == preferred { return workspace }
        let resolved = try await api.workspace(preferred: preferred.isEmpty ? nil : preferred)
        workspace = resolved
        workspaceID = resolved.id
        return resolved
    }

    /// Which chats are worth a message request. Normally exactly those the
    /// workspace reports as unread or mentioning us; if the channel list came
    /// back without any `counts` at all, fall back to the most recently active
    /// chats so the card shows the latest traffic instead of nothing.
    private static func chatsToRead(
        _ channels: [ClickUpChannel]
    ) -> (chats: [(channel: ClickUpChannel, take: Int)], countsKnown: Bool) {
        if channels.contains(where: \.hasCounts) {
            let chats = channels
                .filter { $0.unread > 0 || $0.mentions > 0 }
                .prefix(maxChats)
                .map { (channel: $0, take: min(max($0.unread, $0.mentions), maxRows)) }
            return (Array(chats), true)
        }
        let chats = channels.prefix(maxChats).map { (channel: $0, take: 1) }
        return (Array(chats), false)
    }

    /// Fetches the chats in parallel — they are network-bound and independent.
    /// Nothing is published from inside the group: child tasks do not inherit
    /// the caller's actor, so the caller assigns the result once it is complete.
    private static func load(
        _ chats: [(channel: ClickUpChannel, take: Int)],
        api: ClickUpAPI,
        workspace: ClickUpAPI.Workspace
    ) async -> [ClickUpMessage] {
        await withTaskGroup(of: [ClickUpMessage].self) { group in
            for chat in chats {
                group.addTask {
                    // A couple of spare messages, because our own replies are
                    // dropped below and would otherwise shorten the list.
                    let limit = min(chat.take + 3, 30)
                    guard let raw = try? await api.messages(
                        workspaceID: workspace.id, channelID: chat.channel.id, limit: limit)
                    else { return [] }
                    return raw
                        .filter { $0.author != workspace.meID }
                        .prefix(chat.take)
                        .map { message in
                            ClickUpMessage(
                                id: message.id,
                                channelID: message.channelID,
                                channelKind: chat.channel.kind,
                                channelLabel: chat.channel.label,
                                author: workspace.members[message.author] ?? "Unknown",
                                text: message.text,
                                date: message.date,
                                unread: chat.channel.unread > 0)
                        }
                }
            }
            var all: [ClickUpMessage] = []
            for await messages in group { all.append(contentsOf: messages) }
            return all
        }
    }

    /// Web link for one row, nil while the workspace is still unknown.
    func url(for message: ClickUpMessage) -> URL? {
        guard let workspaceID else { return nil }
        return ClickUpAPI.webURL(
            workspaceID: workspaceID, channelID: message.channelID, kind: message.channelKind)
    }
}

struct ClickUpWidget: View {
    @State private var service = ClickUpService()
    @State private var isRefreshing = false

    var body: some View {
        WidgetCard("ClickUp", tint: Theme.tintClickUp) {
            content
        } accessory: {
            HStack(spacing: 4) {
                if service.unread > 0 {
                    Text("\(service.unread) unread")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.accent)
                        .fixedSize()
                }
                WidgetRefreshButton(
                    isRefreshing: isRefreshing, help: "Check ClickUp now", action: refresh)
            }
        }
        .task {
            await service.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                await service.refresh()
            }
        }
    }

    private func refresh() {
        guard !isRefreshing else { return }
        isRefreshing = true
        Task {
            let started = Date()
            await service.refresh()
            let elapsed = Date().timeIntervalSince(started)
            if elapsed < 0.45 { try? await Task.sleep(for: .seconds(0.45 - elapsed)) }
            isRefreshing = false
        }
    }

    @ViewBuilder
    private var content: some View {
        if !service.configured {
            WidgetPlaceholder(text: "Add a ClickUp API token in Settings")
        } else if let error = service.error, service.messages.isEmpty {
            WidgetPlaceholder(text: error)
        } else if service.messages.isEmpty {
            WidgetPlaceholder(text: "No new messages")
        } else {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(service.messages) { message in
                        ClickUpMessageRow(message: message, url: service.url(for: message))
                        if message.id != service.messages.last?.id {
                            Divider().overlay(Theme.border)
                        }
                    }
                }
            }
        }
    }
}

/// One message. The whole row is the affordance: clicking it opens that chat in
/// the browser.
private struct ClickUpMessageRow: View {
    let message: ClickUpMessage
    let url: URL?

    @State private var hovering = false

    var body: some View {
        Button {
            if let url { NSWorkspace.shared.open(url) }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(message.unread ? Theme.accent : .clear)
                    .frame(width: 6, height: 6)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(message.author)
                            .font(message.unread ? Theme.bodyMedium : Theme.body)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let date = message.date {
                            Text(Self.shortDate(date))
                                .font(Theme.caption)
                                .foregroundStyle(Theme.faint)
                                .fixedSize()
                        }
                    }
                    if !message.text.isEmpty {
                        Text(message.text)
                            .font(Theme.caption)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(2)
                    }
                    if let label = message.channelLabel {
                        Text(label)
                            .font(Theme.caption)
                            .foregroundStyle(Theme.faint)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hovering ? Theme.fill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(url == nil)
        .onHover { hovering = $0 && url != nil }
        .help("Open this chat in ClickUp")
    }

    private static func shortDate(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }
}
