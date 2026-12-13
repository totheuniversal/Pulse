import Foundation
import Metal

/// Owns every sampler. The actor keeps sensor access off the main thread and one reading at a time.
actor SensorHub {
    private var cpu = CPUSampler()
    private let gpu = GPUSampler()
    private let memory = MemorySampler()
    private var disk = DiskSampler()
    private var network = NetworkSampler()
    private var lastRead: TimeInterval?

    /// Rates cover the time since the previous call, so the first call only sets a starting point.
    func read() -> Snapshot? {
        let time = TimeInterval(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1e9
        let elapsed = lastRead.map { time - $0 } ?? 0
        let snapshot = Snapshot(
            time: time,
            cpu: cpu.read(elapsed: elapsed),
            gpu: gpu.read(),
            memory: memory.read(),
            disk: disk.read(elapsed: elapsed),
            network: network.read(elapsed: elapsed)
        )
        defer { lastRead = time }
        return lastRead == nil ? nil : snapshot
    }

    nonisolated static func hardware() -> Hardware {
        let processor = Sysctl.string("machdep.cpu.brand_string") ?? "CPU"
        let cpuName = processor
            .replacing(#/^\d+th Gen /#, with: "")
            .replacing("(R)", with: "")
            .replacing("(TM)", with: "")
            .replacing(#/ (CPU )?@.*$/#, with: "")
        let gpuName = (MTLCreateSystemDefaultDevice()?.name ?? "GPU")
            .replacing("NVIDIA ", with: "")
            .replacing(#/ \(.*$/#, with: "")
        return Hardware(cpuName: cpuName, gpuName: gpuName)
    }
}
