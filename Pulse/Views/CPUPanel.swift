import SwiftUI

struct CPUPanel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        let cpu = monitor.latest?.cpu
        Panel(title: "CPU", subtitle: monitor.hardware.cpuName, symbol: "cpu", tint: Theme.cpu) {
            if let watts = cpu?.packageWatts {
                Text("\(watts.formatted(.number.precision(.fractionLength(1)))) W")
                    .help("Power drawn by the whole processor package")
            }
        } content: {
            HStack(alignment: .top, spacing: 12) {
                Readout(label: "Clock", value: cpu?.clockGHz.map(Format.gigahertz), unit: "GHz",
                        detail: cpu?.peakGHz.map { "Fastest core \(Format.gigahertz($0))" } ?? "Not available")
                Readout(label: "Temperature", value: cpu?.temperature.map(Format.degrees), unit: "°C",
                        detail: cpu?.temperature == nil ? "No sensor found" : "Hottest sensor",
                        explanation: cpu != nil && cpu?.temperature == nil ? Self.missingTemperature : nil)
                Readout(label: "Usage", value: cpu.map { Format.percent($0.usage) }, unit: "%",
                        detail: cpu.map { "Across \($0.cores.count) threads" } ?? "")
            }
            HistoryChart(points: monitor.cpuHistory, tint: Theme.cpu, label: "CPU usage")
                .frame(minHeight: 60, maxHeight: .infinity)
            if let cores = cpu?.cores {
                CoreGrid(cores: cores)
            }
        }
    }

    private static let missingTemperature = """
        Apps read the CPU temperature from the Mac's SMC. On this Mac the SMC lists no CPU temperature \
        sensor, so there is nothing to show. The reading appears here by itself if a sensor driver starts \
        publishing it.
        """
}

/// One bar per logical core, split into performance and efficiency cores.
private struct CoreGrid: View {
    let cores: [CoreReading]
    @State private var selected: Int?

    var body: some View {
        let performance = cores.filter { $0.kind == .performance }
        let efficiency = cores.filter { $0.kind == .efficiency }
        GeometryReader { proxy in
            // Both groups share one bar width, so bars compare directly across the gap.
            let gap: CGFloat = efficiency.isEmpty ? 0 : 18
            let share = (proxy.size.width - gap) / CGFloat(max(1, cores.count))
            HStack(alignment: .top, spacing: gap) {
                group("Performance", performance).frame(width: share * CGFloat(performance.count))
                if !efficiency.isEmpty {
                    group("Efficiency", efficiency).frame(width: share * CGFloat(efficiency.count))
                }
            }
        }
        .frame(height: 112)
    }

    private func group(_ title: String, _ members: [CoreReading]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(heading(title, members))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: 4) {
                ForEach(members) { core in
                    CoreBar(core: core, isSelected: core.id == selected)
                        .onHover { inside in
                            if inside { selected = core.id } else if selected == core.id { selected = nil }
                        }
                }
            }
        }
    }

    /// Names the group, or the core under the pointer.
    private func heading(_ title: String, _ members: [CoreReading]) -> String {
        guard let core = members.first(where: { $0.id == selected }) else {
            return "\(title) · GHz per thread"
        }
        let clock = core.clockGHz.map { "\(Format.gigahertz($0)) GHz" } ?? "asleep"
        return "Thread \(core.id) · \(clock) · \(Format.percent(core.usage))%"
    }
}

private struct CoreBar: View {
    let core: CoreReading
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 5) {
            GeometryReader { proxy in
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 5).fill(.quaternary)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Theme.cpu)
                        .frame(height: max(2, proxy.size.height * core.usage))
                }
            }
            .frame(height: 72)
            .overlay {
                if isSelected { RoundedRectangle(cornerRadius: 5).strokeBorder(.secondary) }
            }
            Text(core.clockGHz.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "–")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
        .accessibilityElement()
        .accessibilityLabel("Thread \(core.id)")
        .accessibilityValue("\(Format.percent(core.usage)) percent, "
                            + (core.clockGHz.map { "\(Format.gigahertz($0)) gigahertz" } ?? "asleep"))
    }
}
