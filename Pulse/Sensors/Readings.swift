import Foundation

/// Everything measured at one instant. A `nil` value means this Mac does not publish that reading.
struct Snapshot: Sendable {
    /// Seconds since boot, used to place the snapshot on the time axis.
    var time: TimeInterval
    var cpu: CPUReading
    var gpu: GPUReading
    var memory: MemoryReading?
    var disk: DiskReading
    var network: NetworkReading
}

struct CPUReading: Sendable {
    /// Share of all logical cores that was busy, 0...1.
    var usage: Double
    /// Average clock while executing, weighted by how busy each core was.
    var clockGHz: Double?
    /// The fastest core in this interval.
    var peakGHz: Double?
    var temperature: Double?
    var packageWatts: Double?
    var cores: [CoreReading]
}

struct CoreReading: Sendable, Identifiable {
    enum Kind: Sendable { case performance, efficiency }

    var id: Int
    var kind: Kind
    var usage: Double
    /// `nil` when the core slept for the whole interval.
    var clockGHz: Double?
}

struct GPUReading: Sendable {
    var usage: Double?
    var clockGHz: Double?
    var temperature: Double?
    var memoryUsed: Int64?
    var memoryTotal: Int64?
}

struct MemoryReading: Sendable {
    enum Pressure: Sendable { case normal, warning, critical }

    var used: Int64
    var total: Int64
    var swapUsed: Int64
    var pressure: Pressure

    var usage: Double { Double(used) / Double(total) }
}

struct DiskReading: Sendable {
    /// Megabytes (10⁶ bytes) per second, summed over the physical drives.
    var readMBps: Double
    var writeMBps: Double
    var readBytes: Int64
    var writtenBytes: Int64
    var driveCount: Int
    var freeBytes: Int64?
}

struct NetworkReading: Sendable {
    /// Megabytes (10⁶ bytes) per second, summed over the physical interfaces.
    var downloadMBps: Double
    var uploadMBps: Double
    var downloadedBytes: Int64
    var uploadedBytes: Int64
    var interfaceName: String?
    var linkMbps: Double?
}

/// Names that stay the same while the app runs.
struct Hardware: Sendable {
    var cpuName: String
    var gpuName: String
}
