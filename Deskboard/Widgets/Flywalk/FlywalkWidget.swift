import SwiftUI

/// The fly, live, with the camera riding along. Off by default: the simulation
/// behind it costs a third of a core, so nothing starts without being asked,
/// and the card says what it is currently costing.
struct FlywalkWidget: View {
    @State private var service = FlywalkService()

    var body: some View {
        WidgetCard("Flywalk", tint: Theme.tintFlywalk) {
            content
        } accessory: {
            HStack(spacing: 6) {
                if !service.presets.isEmpty { presetMenu }
                powerButton
            }
        }
        .task {
            #if DEBUG
            // Verification aid: `--flywalk-start` presses Start for us, so a
            // snapshot run can show the real thing instead of an empty stage.
            if ProcessInfo.processInfo.arguments.contains("--flywalk-start") {
                service.start()
            }
            #endif
        }
    }

    // MARK: - Controls

    @ViewBuilder
    private var powerButton: some View {
        switch service.phase {
        case .off, .failed:
            button("play.fill", help: "Start the simulation", tint: Theme.tintFlywalk.accent) {
                service.start()
            }
        case .stopping:
            Text("stopping…")
                .font(Theme.caption)
                .foregroundStyle(Theme.faint)
        case .starting, .running, .idle:
            button("stop.fill", help: "Stop and kill the simulation", tint: Theme.accent) {
                service.stop()
            }
        }
    }

    private func button(_ symbol: String, help: String, tint: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var presetMenu: some View {
        Menu {
            ForEach(service.presets) { preset in
                Button(preset.name) { Task { await service.select(preset) } }
            }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.muted)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 18)
        .help(service.status?.preset ?? "What drives the fly")
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if !service.configured {
            WidgetPlaceholder(text: "Set the Flywalk project path in Settings")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                stage
                footer
            }
        }
    }

    @ViewBuilder
    private var stage: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Theme.fill)
            if let frame = service.frame {
                Image(nsImage: frame)
                    .resizable()
                    .interpolation(.medium)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            } else {
                Text(waitingText)
                    .font(Theme.caption)
                    .foregroundStyle(Theme.faint)
                    .multilineTextAlignment(.center)
                    .padding(8)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(4.0 / 3.0, contentMode: .fit)
    }

    private var waitingText: String {
        switch service.phase {
        case .off: "Stopped"
        case .starting: "Loading the connectome — 188,508 neurons, about a minute"
        case .running, .idle: "Waiting for the first frame"
        case .stopping: "Stopping"
        case .failed(let reason): reason
        }
    }

    /// Two lines: what the fly is doing, and what it costs. The second one is
    /// the point of having a stop button at all.
    @ViewBuilder
    private var footer: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let gait = service.status?.gait {
                Text(Self.gaitLine(gait))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
            } else if case .idle = service.phase {
                Text("Paused — nothing is watching")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.faint)
            }
            if let status = service.status, service.phase != .off {
                Text(Self.costLine(status))
                    .font(Theme.caption)
                    .foregroundStyle(Theme.faint)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func gaitLine(_ gait: FlywalkService.Gait) -> String {
        String(format: "%.2f mm/s · %d/6 legs · tripod %+.2f · %.0f Hz",
               gait.speed, gait.legs, gait.tripod, gait.frequency)
    }

    private static func costLine(_ status: FlywalkService.Status) -> String {
        String(format: "%.0f %% CPU · %.2f× real time · %.0f s simulated",
               status.cpu * 100, status.realtime, status.simSeconds)
    }
}
