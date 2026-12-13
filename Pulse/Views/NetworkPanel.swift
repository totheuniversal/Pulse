import SwiftUI

struct NetworkPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let network = monitor.latest?.network
        Panel(title: "Network", subtitle: network?.interfaceName ?? "Not connected", symbol: "network",
              tint: Theme.network) {
            if let speed = network?.linkMbps {
                Text(speed >= 1000 ? "\((speed / 1000).formatted()) Gb/s link" : "\(speed.formatted()) Mb/s link")
            }
        } content: {
            HStack(alignment: .top, spacing: 12) {
                Readout(label: "Download", value: network.map { Format.megabytes($0.downloadMBps) }, unit: "MB/s",
                        detail: network.map { Format.sinceLaunch($0.downloadedBytes) } ?? "", size: 32)
                Readout(label: "Upload", value: network.map { Format.megabytes($0.uploadMBps) }, unit: "MB/s",
                        detail: network.map { Format.sinceLaunch($0.uploadedBytes) } ?? "", size: 32)
            }
            TrafficChart(title: "Network traffic",
                         upper: .init(name: "Download", symbol: "↓", points: monitor.downloadHistory),
                         lower: .init(name: "Upload", symbol: "↑", points: monitor.uploadHistory),
                         tint: Theme.network)
                .frame(minHeight: 60, maxHeight: .infinity)
        }
    }
}
