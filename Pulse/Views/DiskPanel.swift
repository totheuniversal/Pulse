import SwiftUI

struct DiskPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let disk = monitor.latest?.disk
        Panel(title: "Disk", subtitle: disk.map { $0.driveCount == 1 ? "1 drive" : "\($0.driveCount) drives" } ?? "",
              symbol: "internaldrive", tint: Theme.disk) {
            if let free = disk?.freeBytes {
                Text("\(free.formatted(.byteCount(style: .file))) free")
                    .help("Free space on the startup disk")
            }
        } content: {
            HStack(alignment: .top, spacing: 12) {
                Readout(label: "Read", value: disk.map { Format.megabytes($0.readMBps) }, unit: "MB/s",
                        detail: disk.map { Format.sinceLaunch($0.readBytes) } ?? "", size: 32)
                Readout(label: "Write", value: disk.map { Format.megabytes($0.writeMBps) }, unit: "MB/s",
                        detail: disk.map { Format.sinceLaunch($0.writtenBytes) } ?? "", size: 32)
            }
            TrafficChart(title: "Disk traffic",
                         upper: .init(name: "Read", symbol: "R", points: monitor.diskReadHistory),
                         lower: .init(name: "Write", symbol: "W", points: monitor.diskWriteHistory),
                         tint: Theme.disk)
                .frame(minHeight: 60, maxHeight: .infinity)
        }
    }
}
