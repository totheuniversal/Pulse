import Foundation
import Observation

struct HistoryPoint: Sendable {
    var time: TimeInterval
    var value: Double
}

/// The live state behind the interface: the latest snapshot and the last minute of history.
@MainActor @Observable
final class Monitor {
    nonisolated static let historyLength: TimeInterval = 60
    static let intervals: [Double] = [0.25, 0.5, 1, 2]

    let hardware = SensorHub.hardware()
    /// Always live. The menu bar shows this one.
    private(set) var current: Snapshot?
    /// Stands still while paused. The main window shows this one.
    private(set) var latest: Snapshot?
    private(set) var cpuHistory: [HistoryPoint] = []
    private(set) var gpuHistory: [HistoryPoint] = []
    private(set) var memoryHistory: [HistoryPoint] = []
    private(set) var diskReadHistory: [HistoryPoint] = []
    private(set) var diskWriteHistory: [HistoryPoint] = []
    private(set) var downloadHistory: [HistoryPoint] = []
    private(set) var uploadHistory: [HistoryPoint] = []

    /// `nil` when this Mac has no driver for it.
    private(set) var powerMode: PowerMode?

    var isPaused = false

    /// Seconds between updates. The choice is remembered between launches.
    var interval: Double {
        didSet { UserDefaults.standard.set(interval, forKey: Self.intervalKey) }
    }

    private static let intervalKey = "updateInterval"
    private let hub = SensorHub()

    init() {
        let saved = UserDefaults.standard.double(forKey: Self.intervalKey)
        interval = Self.intervals.contains(saved) ? saved : 0.5
    }

    /// Samples until the surrounding task is cancelled.
    func run() async {
        // Without this, macOS naps the app while its window is covered and the history gets gaps.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                             reason: "Live system monitoring")
        defer { ProcessInfo.processInfo.endActivity(activity) }

        let clock = ContinuousClock()
        _ = await hub.read()
        while !Task.isCancelled {
            let next = clock.now + .seconds(interval)
            try? await clock.sleep(until: next, tolerance: .milliseconds(10))
            // Reading continues while paused, so the first update after resuming covers one interval.
            guard let snapshot = await hub.read() else { continue }
            current = snapshot
            updatePowerMode()
            if !isPaused { record(snapshot) }
        }
    }

    private func updatePowerMode() {
        let mode = Sysctl.int32(PowerMode.setting).map { PowerMode(value: Int($0)) }
        // Assigning an equal value would still redraw the toolbar, and that closes an open menu.
        if mode != powerMode { powerMode = mode }
    }

    private func record(_ snapshot: Snapshot) {
        latest = snapshot
        append(snapshot.cpu.usage, at: snapshot.time, to: &cpuHistory)
        if let usage = snapshot.gpu.usage { append(usage, at: snapshot.time, to: &gpuHistory) }
        if let memory = snapshot.memory { append(memory.usage, at: snapshot.time, to: &memoryHistory) }
        append(snapshot.disk.readMBps, at: snapshot.time, to: &diskReadHistory)
        append(snapshot.disk.writeMBps, at: snapshot.time, to: &diskWriteHistory)
        append(snapshot.network.downloadMBps, at: snapshot.time, to: &downloadHistory)
        append(snapshot.network.uploadMBps, at: snapshot.time, to: &uploadHistory)
    }

    private func append(_ value: Double, at time: TimeInterval, to history: inout [HistoryPoint]) {
        history.append(HistoryPoint(time: time, value: value))
        // One point beyond the left edge keeps the line running off the chart.
        let cutoff = time - Self.historyLength
        if let firstVisible = history.firstIndex(where: { $0.time >= cutoff }), firstVisible > 1 {
            history.removeFirst(firstVisible - 1)
        }
    }
}
