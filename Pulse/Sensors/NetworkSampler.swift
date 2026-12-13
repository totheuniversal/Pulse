import Darwin
import Foundation
import SystemConfiguration

/// Measures traffic from the kernel's 64-bit byte counters. Only physical interfaces (`en*`) are
/// counted, because VPN tunnels and bridges carry the same bytes a second time.
struct NetworkSampler {
    private struct Counters {
        var received: UInt64
        var sent: UInt64
        var bitsPerSecond: UInt64
    }

    private let store = SCDynamicStoreCreate(nil, "Pulse" as CFString, nil, nil)
    private let displayNames = Self.readDisplayNames()
    private var previous: [String: Counters] = [:]
    private var downloadedBytes: Int64 = 0
    private var uploadedBytes: Int64 = 0

    mutating func read(elapsed: TimeInterval) -> NetworkReading {
        let counters = Self.readCounters()
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (name, now) in counters {
            guard let before = previous[name] else { continue }
            // Counters restart from zero when an interface is reset.
            if now.received >= before.received { received += now.received - before.received }
            if now.sent >= before.sent { sent += now.sent - before.sent }
        }
        previous = counters
        downloadedBytes += Int64(received)
        uploadedBytes += Int64(sent)

        let primary = primaryInterface(in: counters)
        let speed = primary.flatMap { counters[$0]?.bitsPerSecond } ?? 0
        return NetworkReading(
            downloadMBps: elapsed > 0 ? Double(received) / 1e6 / elapsed : 0,
            uploadMBps: elapsed > 0 ? Double(sent) / 1e6 / elapsed : 0,
            downloadedBytes: downloadedBytes,
            uploadedBytes: uploadedBytes,
            interfaceName: primary.map { displayNames[$0] ?? $0 },
            linkMbps: speed > 0 ? Double(speed) / 1e6 : nil
        )
    }

    /// The interface that carries the default route. Behind a VPN, the busiest physical one.
    private func primaryInterface(in counters: [String: Counters]) -> String? {
        let key = "State:/Network/Global/IPv4" as CFString
        guard let store, let global = SCDynamicStoreCopyValue(store, key) as? [String: Any],
              let name = global["PrimaryInterface"] as? String else { return nil }
        return counters[name] != nil ? name : counters.max { $0.value.received < $1.value.received }?.key
    }

    private static func readDisplayNames() -> [String: String] {
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        let pairs = interfaces.compactMap { interface -> (String, String)? in
            guard let name = SCNetworkInterfaceGetBSDName(interface) as String?,
                  let label = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String? else { return nil }
            return (name, label)
        }
        return Dictionary(pairs) { first, _ in first }
    }

    private static func readCounters() -> [String: Counters] {
        var query = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, UInt32(query.count), nil, &size, nil, 0) == 0, size > 0 else { return [:] }
        size += 4096 // Room for an interface that appears between the two calls.
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, UInt32(query.count), &buffer, &size, nil, 0) == 0 else { return [:] }

        var result: [String: Counters] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                defer { offset += Int(header.ifm_msglen) }
                guard Int32(header.ifm_type) == RTM_IFINFO2,
                      offset + MemoryLayout<if_msghdr2>.size <= size else { continue }
                let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
                guard if_indextoname(UInt32(message.ifm_index), &name) != nil else { continue }
                let interface = String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
                guard interface.hasPrefix("en") else { continue }
                result[interface] = Counters(received: message.ifm_data.ifi_ibytes,
                                             sent: message.ifm_data.ifi_obytes,
                                             bitsPerSecond: message.ifm_data.ifi_baudrate)
            }
        }
        return result
    }
}
