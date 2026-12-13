import SwiftUI

struct MemoryPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let memory = monitor.latest?.memory
        Panel(title: "Memory", subtitle: memory.map { Format.memory($0.total) } ?? "", symbol: "memorychip",
              tint: Theme.memory) {
            if let pressure = memory?.pressure { PressureLabel(pressure: pressure) }
        } content: {
            HStack(alignment: .top, spacing: 12) {
                Readout(label: "Used", value: memory.map { Format.gibibytes($0.used) }, unit: "GB",
                        detail: memory.map { "\(Format.gibibytes($0.total - $0.used)) GB available" } ?? "", size: 32)
                Readout(label: "Usage", value: memory.map { Format.percent($0.usage) }, unit: "%",
                        detail: memory.map { $0.swapUsed > 0 ? "\(Format.memory($0.swapUsed)) swap" : "No swap used" } ?? "",
                        size: 32)
            }
            HistoryChart(points: monitor.memoryHistory, tint: Theme.memory, label: "Memory usage")
                .frame(minHeight: 60, maxHeight: .infinity)
        }
    }
}

/// How hard macOS is working to find free memory. This is a better warning sign than the amount used.
private struct PressureLabel: View {
    let pressure: MemoryReading.Pressure

    var body: some View {
        switch pressure {
        case .normal:
            Text("Normal pressure")
        case .warning:
            Label("High pressure", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.primary, .yellow)
        case .critical:
            Label("Critical pressure", systemImage: "exclamationmark.octagon.fill").foregroundStyle(.primary, .red)
        }
    }
}
