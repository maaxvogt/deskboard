import SwiftUI

/// Who is using which shared test device right now — read from a device board
/// folder (see `TestDeviceBoardService`). One row per device: name, holder and
/// since when; the purpose underneath for held devices (full text on hover).
struct TestDevicesWidget: View {
    @State private var service = TestDeviceBoardService()
    private let settings = AppSettings.shared

    var body: some View {
        WidgetCard("Test Devices", tint: Theme.tintTestDevices) {
            if !Demo.active && settings.deviceBoardPath.isEmpty {
                WidgetPlaceholder(text: "Set the device board folder in Settings → inTouch.")
            } else if service.folderMissing {
                WidgetPlaceholder(text: "Device board folder not found.")
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(service.devices) { device in
                        row(device)
                    }
                }
            }
        } accessory: {
            // The sessions behind the roles, in the title row — a footer line would cost
            // the height column 1 does not have (the board is re-read every 5 s anyway,
            // so there is no reload button).
            if !service.roles.isEmpty {
                rolesLine
            }
        }
        .task(id: settings.deviceBoardPath) {
            await service.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                await service.refresh()
            }
        }
    }

    // MARK: Rows

    private func row(_ device: TestDevice) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color(for: device))
                    .frame(width: 7, height: 7)
                Text(Self.displayName(device.id))
                    .font(Theme.caption)
                    .foregroundStyle(device.isFree ? Theme.muted : Theme.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if device.requestedBy != nil {
                    Image(systemName: "hourglass")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Theme.warn)
                        .help("Requested by \(device.requestedBy ?? "")")
                }
                Text(Self.holderLabel(device.holder))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(color(for: device))
                    .lineLimit(1)
                    .fixedSize()
                if let since = device.since, !device.isFree {
                    Text(since, format: .dateTime.hour().minute())
                        .font(Theme.caption.monospacedDigit())
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if !device.isFree && !device.purpose.isEmpty {
                Text(device.purpose)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.faint)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.leading, 13)
            }
        }
        .help(helpText(device))
    }

    private var rolesLine: some View {
        HStack(spacing: 6) {
            ForEach(service.roles) { role in
                Text("\(Self.holderLabel(role.id)) \(Self.shortSession(role.session))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(role.id == "VETO" ? Theme.warn : Theme.info)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .help(service.roles.map { "\(Self.holderLabel($0.id)): \($0.session)" }.joined(separator: "\n"))
    }

    // MARK: Labels and colours

    private func color(for device: TestDevice) -> Color {
        switch device.holder {
        case nil: Theme.ok
        case "VETO": Theme.warn
        default: Theme.info
        }
    }

    private func helpText(_ device: TestDevice) -> String {
        guard let holder = device.holder else { return "\(Self.displayName(device.id)): free" }
        var text = "\(Self.displayName(device.id)): \(Self.holderLabel(holder))"
        if let since = device.since {
            text += " since \(since.formatted(date: .omitted, time: .shortened))"
        }
        if !device.purpose.isEmpty { text += "\n\(device.purpose)" }
        if let requested = device.requestedBy { text += "\nRequested by \(Self.holderLabel(requested))" }
        return text
    }

    /// "audit-sim" → "Audit sim", "iphone" → "iPhone".
    static func displayName(_ id: String) -> String {
        switch id {
        case "iphone": return "iPhone"
        case "moto": return "Moto"
        case "sim": return "Simulator"
        case "audit-sim": return "Audit simulator"
        case "audit-emu": return "Audit emulator"
        default:
            let words = id.split(separator: "-").map(String.init)
            guard let first = words.first else { return id }
            return ([first.prefix(1).uppercased() + first.dropFirst()] + words.dropFirst()).joined(separator: " ")
        }
    }

    /// "intouch-58" → "58": the card is narrow, the prefix is the same for every session.
    static func shortSession(_ session: String) -> String {
        guard let dash = session.lastIndex(of: "-") else { return session }
        let tail = session[session.index(after: dash)...]
        return tail.isEmpty ? session : String(tail)
    }

    /// Role names as shown: the audit role is "Audit", every other role keeps its name.
    static func holderLabel(_ holder: String?) -> String {
        switch holder {
        case nil: "free"
        case "GAP-FILLER": "AUDIT"
        case let other?: other
        }
    }
}
