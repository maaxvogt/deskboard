import SwiftUI

/// The dashboard: a fixed four-column layout sized for an iPad used as a
/// second display. Left to right: ambient info, Claude sessions, planning,
/// communication.
struct DashboardView: View {
    #if DEBUG
    @Environment(\.openSettings) private var openSettings
    #endif

    var body: some View {
        HStack(spacing: Theme.gridSpacing) {
            VStack(spacing: Theme.gridSpacing) {
                ClockWeatherWidget()
                    .frame(maxHeight: .infinity)
                SystemMonitorWidget()
                    .frame(maxHeight: .infinity)
                TestDevicesWidget()
                    .frame(height: 168)
                DeviceBatteryWidget()
                    .frame(height: 128)
            }

            ClaudeSessionsWidget()

            VStack(spacing: Theme.gridSpacing) {
                FlywalkWidget()
                    .frame(maxHeight: .infinity)
                SpotifyWidget()
                    .frame(height: 136)
                RemindersWidget()
                    .frame(maxHeight: .infinity)
            }

            VStack(spacing: Theme.gridSpacing) {
                EmailWidget()
                    .frame(maxHeight: .infinity)
                ClickUpWidget()
                    .frame(minHeight: 180, maxHeight: .infinity)
                GitHubWidget()
                    .frame(minHeight: 260, maxHeight: .infinity)
            }
        }
        .padding(Theme.gridSpacing)
        .background(Theme.background)
        .background(WindowAccessor())
        .preferredColorScheme(Theme.colorScheme)
        #if DEBUG
        // Verification aid: `--settings` opens the settings window so
        // `--snapshot` can shoot it (see `DebugSnapshot`).
        .task {
            guard ProcessInfo.processInfo.arguments.contains("--settings") else { return }
            try? await Task.sleep(for: .seconds(1))
            openSettings()
        }
        #endif
    }
}

#Preview {
    DashboardView()
        .frame(width: 1180, height: 800)
}
