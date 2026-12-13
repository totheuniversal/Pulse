import Darwin
import Foundation

/// Counts memory the way Activity Monitor does: app memory, wired memory and compressed memory.
/// Cached files are left out, because macOS hands that space back the moment an app needs it.
struct MemorySampler {
    private let total = Sysctl.integer("hw.memsize") ?? 0

    func read() -> MemoryReading? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, total > 0 else { return nil }

        let pageSize = Int64(getpagesize())
        let app = Int64(statistics.internal_page_count) - Int64(statistics.purgeable_count)
        let wired = Int64(statistics.wire_count)
        let compressed = Int64(statistics.compressor_page_count)

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0)

        return MemoryReading(
            used: max(0, app + wired + compressed) * pageSize,
            total: total,
            swapUsed: Int64(swap.xsu_used),
            pressure: Self.pressure()
        )
    }

    private static func pressure() -> MemoryReading.Pressure {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0)
        return switch level {
        case 4: .critical
        case 2: .warning
        default: .normal
        }
    }
}
