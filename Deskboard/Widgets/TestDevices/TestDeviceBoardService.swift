import Foundation
import Observation

/// One shared test device as the board records it.
struct TestDevice: Identifiable, Equatable {
    let id: String          // file name on the board, e.g. "iphone"
    var holder: String?     // role holding it ("VETO", "GAP-FILLER"), nil = free
    var since: Date?
    var purpose: String
    var requestedBy: String?

    var isFree: Bool { holder == nil }
}

/// A session registered for a role ("VETO=intouch-58 (registered …)").
struct TestDeviceRole: Identifiable, Equatable {
    let id: String          // role
    var session: String
}

/// Reads a "device board": a folder with one small `key=value` file per device
/// (`holder`, `since`, `purpose`, optional `requested_by`) and a `roles` file.
/// A missing device file means the device is free. The board is written by
/// another tool; this service only ever reads it.
@Observable
final class TestDeviceBoardService {
    private(set) var devices: [TestDevice] = []
    private(set) var roles: [TestDeviceRole] = []
    private(set) var folderMissing = false

    /// Devices shown even when their file is absent (absent = free), in this order.
    /// Further files on the board are appended after them.
    static let knownDevices = ["iphone", "moto", "sim", "audit-sim", "audit-emu"]
    private static let ignoredFiles: Set<String> = ["roles", ".lock", "lock"]

    private static let sinceFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    func refresh() async {
        if Demo.active {
            devices = Demo.testDevices
            roles = Demo.testDeviceRoles
            folderMissing = false
            return
        }
        let path = AppSettings.shared.deviceBoardPath
        guard !path.isEmpty else {
            devices = []
            roles = []
            return
        }
        let folder = URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        let result = await Task.detached(priority: .utility) {
            Self.read(folder)
        }.value
        folderMissing = result == nil
        devices = result?.devices ?? []
        roles = result?.roles ?? []
    }

    private static func read(_ folder: URL) -> (devices: [TestDevice], roles: [TestDeviceRole])? {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { return nil }

        let present = ((try? fm.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { !$0.hasPrefix(".") && !ignoredFiles.contains($0) && !$0.hasSuffix(".tmp") }
        let order = knownDevices + present.filter { !knownDevices.contains($0) }.sorted()

        let devices = order.map { name -> TestDevice in
            let fields = parse(folder.appendingPathComponent(name))
            return TestDevice(
                id: name,
                holder: fields["holder"].flatMap { $0.isEmpty ? nil : $0 },
                since: fields["since"].flatMap { sinceFormat.date(from: $0) },
                purpose: fields["purpose"] ?? "",
                requestedBy: fields["requested_by"].flatMap { $0.isEmpty ? nil : $0 })
        }

        let roles = (try? String(contentsOf: folder.appendingPathComponent("roles"), encoding: .utf8))?
            .split(separator: "\n")
            .compactMap { line -> TestDeviceRole? in
                let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return nil }
                // "intouch-58 (registered 2026-10-13 11:22:16)" → "intouch-58"
                let session = parts[1].split(separator: " ").first.map(String.init) ?? parts[1]
                return TestDeviceRole(id: parts[0], session: session)
            } ?? []
        return (devices, roles)
    }

    /// `key=value` lines; a missing or unreadable file gives no fields (= free).
    private static func parse(_ file: URL) -> [String: String] {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        var fields: [String: String] = [:]
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2, fields[parts[0]] == nil { fields[parts[0]] = parts[1] }
        }
        return fields
    }
}
