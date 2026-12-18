import SwiftUI

@main
struct DeskboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        #if DEBUG
        DebugSnapshot.scheduleIfRequested()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .frame(minWidth: 880, minHeight: 540)
        }
        // Compact default: fits below the menu bar without touching the Dock;
        // in Sidecar fullscreen it simply scales up.
        .defaultSize(width: 1080, height: 660)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(after: .toolbar) {
                Button("Move to Next Display") { WindowManager.shared.moveToNextScreen() }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
        }
    }
}

/// Receives `deskboard://…` URLs (the Spotify login redirect) without SwiftUI
/// opening a second dashboard window for them.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { SpotifyAuth.shared.handleCallback(url) }
    }
}

#if DEBUG
/// Verification aid: `Deskboard --snapshot=/path/out.png` renders the dashboard
/// window to a PNG after the widgets had time to load, then quits. Works without
/// screen-recording permission because it draws the view hierarchy itself.
/// Add `--move-next` to move the window to the next display first (the PNG then
/// has that display's size when in full screen). Combine with `--demo` and
/// `--appearance=…` (see `Demo`) for screenshots with sample data.
/// `--snapshot-after=<seconds>` moves the shot later — the Flywalk widget needs
/// about a minute before it has a picture to show. `--settings` opens the
/// settings window first and shoots that one instead; without it the settings
/// UI cannot be checked at all from here.
enum DebugSnapshot {
    static func scheduleIfRequested() {
        let args = ProcessInfo.processInfo.arguments
        guard let arg = args.first(where: { $0.hasPrefix("--snapshot=") }) else { return }
        let path = String(arg.dropFirst("--snapshot=".count))
        let settings = args.contains("--settings")
        if args.contains("--move-next") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { WindowManager.shared.moveToNextScreen() }
        }
        let after = args.first(where: { $0.hasPrefix("--snapshot-after=") })
            .flatMap { Double($0.dropFirst("--snapshot-after=".count)) } ?? 8
        DispatchQueue.main.asyncAfter(deadline: .now() + after) {
            defer { NSApp.terminate(nil) }
            let candidates = NSApp.windows.filter { $0.isVisible && $0.contentView != nil }
            guard let window = settings
                    // The settings window is titled after its selected tab,
                    // so it is identified by not being the dashboard.
                    ? candidates.first(where: { $0.title != "Deskboard" })
                    : candidates.first,
                  // For the settings window the tab bar lives in the title
                  // bar, so shoot the frame view, not the content view.
                  let view = settings ? window.contentView?.superview : window.contentView,
                  let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
            view.cacheDisplay(in: view.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
#endif
