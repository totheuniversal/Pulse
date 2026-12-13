import Foundation
import IOKit

/// Measures traffic to the physical drives from the block storage drivers' byte counters.
struct DiskSampler {
    private struct Counters {
        var read: Int64
        var written: Int64
    }

    private var previous: [UInt64: Counters] = [:]
    private var readBytes: Int64 = 0
    private var writtenBytes: Int64 = 0

    mutating func read(elapsed: TimeInterval) -> DiskReading {
        let counters = Self.readCounters()
        var read: Int64 = 0
        var written: Int64 = 0
        // A drive that was just connected has no earlier value, so it joins from the next reading.
        for (drive, now) in counters {
            guard let before = previous[drive] else { continue }
            read += max(0, now.read - before.read)
            written += max(0, now.written - before.written)
        }
        previous = counters
        readBytes += read
        writtenBytes += written

        return DiskReading(
            readMBps: elapsed > 0 ? Double(read) / 1e6 / elapsed : 0,
            writeMBps: elapsed > 0 ? Double(written) / 1e6 / elapsed : 0,
            readBytes: readBytes,
            writtenBytes: writtenBytes,
            driveCount: counters.count,
            freeBytes: Self.freeBytes()
        )
    }

    private static func readCounters() -> [UInt64: Counters] {
        var iterator = io_iterator_t()
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator)
                == KERN_SUCCESS else { return [:] }
        defer { IOObjectRelease(iterator) }

        var result: [UInt64: Counters] = [:]
        while case let driver = IOIteratorNext(iterator), driver != IO_OBJECT_NULL {
            defer { IOObjectRelease(driver) }
            var identifier: UInt64 = 0
            guard !isDiskImage(driver), IORegistryEntryGetRegistryEntryID(driver, &identifier) == KERN_SUCCESS,
                  let statistics = IORegistryEntryCreateCFProperty(driver, "Statistics" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? [String: Any] else { continue }
            result[identifier] = Counters(read: (statistics["Bytes (Read)"] as? NSNumber)?.int64Value ?? 0,
                                          written: (statistics["Bytes (Write)"] as? NSNumber)?.int64Value ?? 0)
        }
        return result
    }

    /// Disk images live in files on a real drive, which already counts the same bytes.
    private static func isDiskImage(_ driver: io_service_t) -> Bool {
        let options = IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)
        let protocols = IORegistryEntrySearchCFProperty(driver, kIOServicePlane, "Protocol Characteristics" as CFString,
                                                        kCFAllocatorDefault, options) as? [String: Any]
        return protocols?["Physical Interconnect"] as? String == "Virtual Interface"
    }

    private static func freeBytes() -> Int64? {
        var statistics = statfs()
        guard statfs("/System/Volumes/Data", &statistics) == 0 else { return nil }
        return Int64(statistics.f_bavail) * Int64(statistics.f_bsize)
    }
}
