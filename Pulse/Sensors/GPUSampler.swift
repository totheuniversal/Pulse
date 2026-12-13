import Foundation
import IOKit

/// Reads the statistics the graphics driver publishes in the I/O Registry. Drivers choose which keys
/// they offer and how often they refresh them, so every value is optional.
final class GPUSampler {
    private let service: io_service_t
    private let memoryTotal: Int64?

    init() {
        service = Self.findAccelerator()
        memoryTotal = Self.findMemoryTotal(service)
    }

    deinit {
        if service != IO_OBJECT_NULL { IOObjectRelease(service) }
    }

    func read() -> GPUReading {
        let statistics = Self.dictionary("PerformanceStatistics", of: service)
        let accumulated = Self.dictionary("PerformanceStatisticsAccum", of: service)

        func number(_ key: String) -> Double? {
            (statistics[key] as? NSNumber)?.doubleValue
        }
        let memoryUsed = (statistics["inUseVidMemoryBytes"] ?? accumulated["inUseVidMemoryBytes"]) as? NSNumber
        return GPUReading(
            usage: number("Device Utilization %").map { min(1, max(0, $0 / 100)) },
            clockGHz: number("Core Clock(MHz)").flatMap { $0 > 0 ? $0 / 1000 : nil },
            temperature: number("Temperature(C)").flatMap { $0 > 0 ? $0 : nil },
            memoryUsed: memoryUsed?.int64Value,
            memoryTotal: memoryTotal
        )
    }

    private static func dictionary(_ key: String, of service: io_service_t) -> [String: Any] {
        guard service != IO_OBJECT_NULL else { return [:] }
        let value = IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)
        return value?.takeRetainedValue() as? [String: Any] ?? [:]
    }

    /// The first graphics accelerator that reports how busy it is.
    private static func findAccelerator() -> io_service_t {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator)
                == KERN_SUCCESS else { return IO_OBJECT_NULL }
        defer { IOObjectRelease(iterator) }
        while case let candidate = IOIteratorNext(iterator), candidate != IO_OBJECT_NULL {
            if dictionary("PerformanceStatistics", of: candidate)["Device Utilization %"] != nil { return candidate }
            IOObjectRelease(candidate)
        }
        return IO_OBJECT_NULL
    }

    private static func findMemoryTotal(_ service: io_service_t) -> Int64? {
        guard service != IO_OBJECT_NULL else { return nil }
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "VRAM,totalsize" as CFString,
                                                    kCFAllocatorDefault, options)
        if let number = value as? NSNumber { return number.int64Value }
        if let data = value as? Data, data.count <= 8 {
            return data.reversed().reduce(Int64(0)) { $0 << 8 | Int64($1) }
        }
        return nil
    }
}
