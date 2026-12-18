import AppKit
import Foundation
import Observation
import os

/// A fly whose whole nervous system drives its body in a physics simulation,
/// watched live through the camera that follows it.
///
/// The simulation is a separate Python process (`viz/serve.py` in the Flywalk
/// project) that renders offscreen and serves the latest frame over HTTP on
/// localhost. It is expensive — a connectome of 188,508 neurons stepped every
/// millisecond — so it exists only between Start and Stop, and this widget owns
/// its whole life: it starts it, watches it, and is the one that ends it.
///
/// Stopping escalates rather than hoping: `/quit` for a clean exit, then
/// SIGTERM, then SIGKILL. A simulation that has stopped answering is exactly
/// the case where a polite request is worth nothing.
@Observable
final class FlywalkService {
    enum Phase: Equatable {
        case off
        /// Process up, connectome still loading — that takes about a minute.
        case starting
        case running
        /// The server is up but not computing: nobody asked for a frame.
        case idle
        case stopping
        case failed(String)
    }

    struct Gait: Decodable, Equatable {
        let distance: Double
        let speed: Double
        let legs: Int
        let tripod: Double
        let frequency: Double
        let straight: Double
        let support: Double
    }

    struct Status: Decodable, Equatable {
        let phase: String
        let note: String
        let preset: String
        let presetKey: String
        let simSeconds: Double
        /// Simulated seconds per wall-clock second — below 1 means the fly
        /// lives slower than we watch it.
        let realtime: Double
        /// Fraction of one core the simulation burns, as it reports it.
        let cpu: Double
        let gait: Gait?

        private enum CodingKeys: String, CodingKey {
            case phase, note, preset, gait, cpu, realtime
            case presetKey = "preset_key"
            case simSeconds = "sim_seconds"
        }
    }

    struct Preset: Decodable, Equatable, Identifiable {
        let key: String
        let name: String
        var id: String { key }
    }

    private(set) var phase: Phase = .off
    private(set) var frame: NSImage?
    private(set) var status: Status?
    private(set) var presets: [Preset] = []
    /// Last line the process printed — the only thing to go on when it dies
    /// before the HTTP server ever answers.
    private(set) var lastOutput = ""

    /// Demo runs show the card in its stopped state — the simulation itself
    /// is never started there, `start()` finds no path and returns.
    var configured: Bool { Demo.active || !AppSettings.shared.flywalkPath.isEmpty }

    /// Fixed: one dashboard, one fly. A busy port means something else is
    /// already there, and the process says so on stderr.
    private static let port = 8787
    private static let statusInterval = Duration.seconds(1)
    /// Only used when the server has nothing new — normally the request for
    /// the next frame is what waits, not us.
    private static let idleFrameGap = Duration.milliseconds(150)
    /// How long the process gets at each step of the escalation.
    private static let grace = 2.0

    private var process: Process?
    private var watcher: Task<Void, Never>?
    /// Number of the last frame drawn. The server holds the next request open
    /// until it has something newer, so every frame is drawn exactly once and
    /// at the pace it is produced.
    private var lastFrame = -1
    private let log = Logger(subsystem: "com.maxvogt.deskboard", category: "flywalk")
    private let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 6
        return URLSession(configuration: config)
    }()

    init() {
        // Quitting the dashboard must not leave a simulation behind eating a
        // core, so the last word on this process is taken here too.
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.killNow() }
    }

    // MARK: - Lifecycle

    func start() {
        guard process == nil else { return }
        let root = (AppSettings.shared.flywalkPath as NSString).expandingTildeInPath
        guard !root.isEmpty else { return }
        let python = root + "/.venv/bin/python"
        guard FileManager.default.isExecutableFile(atPath: python) else {
            phase = .failed("No .venv/bin/python under \(root)")
            return
        }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: python)
        task.arguments = ["viz/serve.py", "--port", "\(Self.port)"]
        task.currentDirectoryURL = URL(fileURLWithPath: root)
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let text = String(decoding: handle.availableData, as: UTF8.self)
            guard let line = text.split(separator: "\n").last.map(String.init) else { return }
            self?.lastOutput = line
        }
        do {
            try task.run()
        } catch {
            phase = .failed("Could not start: \(error.localizedDescription)")
            return
        }
        process = task
        phase = .starting
        lastFrame = -1
        frame = nil
        status = nil
        lastOutput = ""
        log.notice("started pid \(task.processIdentifier, privacy: .public) in \(root, privacy: .public)")
        watcher = Task { await self.watch() }
    }

    /// Ends the simulation — politely first, then not. Safe to call when
    /// nothing is running.
    func stop() {
        guard let task = process else { return }
        watcher?.cancel()
        watcher = nil
        phase = .stopping
        Task { await self.shutDown(task) }
    }

    private func shutDown(_ task: Process) async {
        await request("quit")
        if await waitForExit(task) { return finish(task) }
        log.notice("pid \(task.processIdentifier, privacy: .public) ignored /quit — SIGTERM")
        task.terminate()
        if await waitForExit(task) { return finish(task) }
        log.error("pid \(task.processIdentifier, privacy: .public) survived SIGTERM — SIGKILL")
        kill(task.processIdentifier, SIGKILL)
        _ = await waitForExit(task)
        finish(task)
    }

    /// Synchronous last resort for app termination, where no task will get to
    /// run any more.
    private func killNow() {
        guard let task = process, task.isRunning else { return }
        task.terminate()
        let deadline = Date().addingTimeInterval(1.0)
        while task.isRunning, Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
        if task.isRunning { kill(task.processIdentifier, SIGKILL) }
    }

    private func waitForExit(_ task: Process) async -> Bool {
        let deadline = Date().addingTimeInterval(Self.grace)
        while task.isRunning, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }
        return !task.isRunning
    }

    private func finish(_ task: Process) {
        guard process === task else { return }
        process = nil
        phase = .off
        frame = nil
        status = nil
        presets = []
        log.notice("stopped, exit \(task.terminationStatus, privacy: .public)")
    }

    // MARK: - Watching

    private func watch() async {
        var nextStatus = ContinuousClock.now
        while !Task.isCancelled, let task = process, task.isRunning {
            if ContinuousClock.now >= nextStatus {
                await refreshStatus()
                nextStatus = ContinuousClock.now.advanced(by: Self.statusInterval)
            }
            if await refreshFrame() == false {
                try? await Task.sleep(for: Self.idleFrameGap)
            }
        }
        guard !Task.isCancelled, let task = process, !task.isRunning else { return }
        // It died on its own: the deadline in serve.py, a crash, or a port
        // that was already taken.
        log.error("exited by itself, status \(task.terminationStatus, privacy: .public)")
        phase = task.terminationStatus == 0
            ? .off
            : .failed(lastOutput.isEmpty ? "Simulation exited" : lastOutput)
        process = nil
        frame = nil
    }

    private func refreshStatus() async {
        guard let data = await request("status"),
              let decoded = try? JSONDecoder().decode(Status.self, from: data)
        else { return }
        status = decoded
        switch decoded.phase {
        case "loading": phase = .starting
        case "idle": phase = .idle
        case "running": phase = .running
        case "failed": phase = .failed(decoded.note)
        default: break
        }
        if presets.isEmpty, let list = await request("presets"),
           let decodedPresets = try? JSONDecoder().decode([Preset].self, from: list) {
            presets = decodedPresets
        }
    }

    /// Asks for the frame after the one on screen. Returns false when the
    /// server had nothing new (204) or the request failed.
    private func refreshFrame() async -> Bool {
        guard let url = URL(string: "http://127.0.0.1:\(Self.port)/frame.jpg?after=\(lastFrame)"),
              let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let image = NSImage(data: data)
        else { return false }
        lastFrame = Int(http.value(forHTTPHeaderField: "X-Frame") ?? "") ?? lastFrame + 1
        frame = image
        return true
    }

    func select(_ preset: Preset) async {
        await request("preset?p=\(preset.key)")
        await refreshStatus()
    }

    @discardableResult
    private func request(_ path: String) async -> Data? {
        guard let url = URL(string: "http://127.0.0.1:\(Self.port)/\(path)") else { return nil }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200
        else { return nil }
        return data
    }
}
