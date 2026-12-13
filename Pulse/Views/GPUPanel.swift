import SwiftUI

struct GPUPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let gpu = monitor.latest?.gpu
        Panel(title: "GPU", subtitle: monitor.hardware.gpuName, symbol: "display", tint: Theme.gpu) {
            if let used = gpu?.memoryUsed, let total = gpu?.memoryTotal {
                Text("\(Format.memory(used)) of \(Format.memory(total))")
                    .help("Video memory in use")
            }
        } content: {
            HStack(alignment: .top, spacing: 12) {
                Readout(label: "Clock", value: gpu?.clockGHz.map(Format.gigahertz), unit: "GHz",
                        detail: gpu?.clockGHz == nil ? "Not in driver" : "Core clock",
                        explanation: gpu != nil && gpu?.clockGHz == nil ? Self.missingClock : nil)
                Readout(label: "Temperature", value: gpu?.temperature.map(Format.degrees), unit: "°C",
                        detail: gpu?.temperature == nil ? "No sensor found" : "GPU sensor")
                Readout(label: "Usage", value: gpu?.usage.map(Format.percent), unit: "%",
                        detail: "Device load")
            }
            HistoryChart(points: monitor.gpuHistory, tint: Theme.gpu, label: "GPU usage")
                .frame(minHeight: 60, maxHeight: .infinity)
        }
    }

    private static let missingClock = """
        Graphics drivers publish their own list of readings. The driver for this GPU publishes load, \
        temperature and memory, but not the clock speed. The reading appears here by itself if a driver \
        update adds it.
        """
}
