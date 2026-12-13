import Darwin
import Foundation

/// Usage comes from the kernel's per-core tick counters. Clocks come from the APERF/MPERF registers:
/// MPERF counts at the base clock and APERF at the actual clock, both only while a core is awake, so
/// their ratio is the true average frequency over the interval.
struct CPUSampler {
    private struct Ticks {
        var busy: UInt64
        var total: UInt64
    }

    private struct Registers {
        var aperf: [UInt64]
        var mperf: [UInt64]
        var packageEnergy: UInt32
        var joulesPerUnit: Double
    }

    private static let maximumCores = 256

    private let baseGHz = Sysctl.integer("machdep.tsc.frequency").map { Double($0) / 1e9 }
    private var previousTicks: [Ticks] = []
    private var previousRegisters: Registers?
    /// Sum of each core's reported base clock. Single readings sometimes return another core's value,
    /// so cores are sorted into performance and efficiency by their running total instead.
    private var baseClockTotals: [Int64] = []

    mutating func read(elapsed: TimeInterval) -> CPUReading {
        let ticks = Self.readTicks()
        let usages = zip(ticks, previousTicks).map { now, before in
            Self.share(busy: now.busy &- before.busy, total: now.total &- before.total)
        }
        let busy = zip(ticks, previousTicks).reduce(UInt64(0)) { $0 + ($1.0.busy &- $1.1.busy) }
        let total = zip(ticks, previousTicks).reduce(UInt64(0)) { $0 + ($1.0.total &- $1.1.total) }
        previousTicks = ticks

        let registers = readRegisters()
        defer { previousRegisters = registers }

        var clocks: [Double?] = []
        var average: Double?
        var watts: Double?
        if let registers, let previous = previousRegisters, let baseGHz,
           registers.aperf.count == previous.aperf.count {
            let actual = zip(registers.aperf, previous.aperf).map { Double($0 &- $1) }
            let reference = zip(registers.mperf, previous.mperf).map { Double($0 &- $1) }
            clocks = zip(actual, reference).map { $1 > 0 ? $0 / $1 * baseGHz : nil }
            let awake = reference.reduce(0, +)
            if awake > 0 { average = actual.reduce(0, +) / awake * baseGHz }
            if elapsed > 0, registers.joulesPerUnit > 0 {
                let units = Double(registers.packageEnergy &- previous.packageEnergy)
                watts = units * registers.joulesPerUnit / elapsed
            }
        }

        var temperature = 0.0
        let hasTemperature = PulseReadCPUTemperature(&temperature)
        let kinds = coreKinds(count: usages.count)
        return CPUReading(
            usage: Self.share(busy: busy, total: total),
            clockGHz: average,
            peakGHz: clocks.compactMap(\.self).max(),
            temperature: hasTemperature ? temperature : nil,
            packageWatts: watts,
            cores: usages.indices.map { index in
                CoreReading(id: index, kind: kinds[index], usage: usages[index],
                            clockGHz: clocks.indices.contains(index) ? clocks[index] : nil)
            }
        )
    }

    private static func share(busy: UInt64, total: UInt64) -> Double {
        total > 0 ? min(1, Double(busy) / Double(total)) : 0
    }

    private static func readTicks() -> [Ticks] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(count)).map { core in
            func ticks(_ state: Int32) -> UInt64 {
                UInt64(UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)]))
            }
            let busy = ticks(CPU_STATE_USER) + ticks(CPU_STATE_SYSTEM) + ticks(CPU_STATE_NICE)
            return Ticks(busy: busy, total: busy + ticks(CPU_STATE_IDLE))
        }
    }

    private mutating func readRegisters() -> Registers? {
        var aperf = [UInt64](repeating: 0, count: Self.maximumCores)
        var mperf = aperf
        var baseClocks = [Int64](repeating: 0, count: Self.maximumCores)
        var reading = PulseMSRReading()
        guard PulseReadMSRs(&aperf, &mperf, &baseClocks, Int32(Self.maximumCores), &reading) else { return nil }

        let count = Int(reading.coreCount)
        if baseClockTotals.count != count { baseClockTotals = Array(repeating: 0, count: count) }
        for core in 0..<count { baseClockTotals[core] += baseClocks[core] }

        let energyExponent = Int((reading.powerUnit >> 8) & 0x1f)
        return Registers(
            aperf: Array(aperf.prefix(count)),
            mperf: Array(mperf.prefix(count)),
            packageEnergy: reading.packageEnergy,
            joulesPerUnit: reading.powerUnit == 0 ? 0 : pow(0.5, Double(energyExponent))
        )
    }

    private func coreKinds(count: Int) -> [CoreReading.Kind] {
        guard baseClockTotals.count == count,
              let slowest = baseClockTotals.min(), let fastest = baseClockTotals.max(),
              Double(slowest) < Double(fastest) * 0.8 else {
            return Array(repeating: .performance, count: count)
        }
        let middle = (slowest + fastest) / 2
        return baseClockTotals.map { $0 > middle ? .performance : .efficiency }
    }
}
