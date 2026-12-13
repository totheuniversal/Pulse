import SwiftUI

/// The live readout in the menu bar.
struct MenuBarLabel: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        Image(nsImage: MenuBarImage.draw(Self.columns(for: monitor.current)))
    }

    private static func columns(for snapshot: Snapshot?) -> [MenuBarImage.Column] {
        // Without a CPU sensor the slot shows the GPU temperature, and its title says so.
        let cpuTemperature = snapshot?.cpu.temperature
        let temperature = cpuTemperature ?? snapshot?.gpu.temperature
        return [
            .init(title: "CPU", value: snapshot?.cpu.clockGHz.map { "\(Format.gigahertz($0)) GHz" }, widest: "0.00 GHz"),
            .init(title: cpuTemperature == nil ? "GPU TEMP" : "CPU TEMP",
                  value: temperature.map { "\(Format.degrees($0))°C" }, widest: "100°C"),
            .init(title: "GPU", value: snapshot?.gpu.usage.map { "\(Format.percent($0))%" }, widest: "100%"),
            .init(title: "RAM", value: snapshot?.memory.map { "\(Format.percent($0.usage))%" }, widest: "100%"),
        ]
    }
}

/// Draws small titles above their values, because a menu bar label can only hold plain text or one image.
@MainActor
enum MenuBarImage {
    struct Column {
        let title: String
        let value: String
        /// The longest value expected. It fixes the width, so neighbouring menu bar icons never shift.
        let widest: String

        init(title: String, value: String?, widest: String) {
            self.title = title
            self.value = value ?? "–"
            self.widest = widest
        }
    }

    private static let height: CGFloat = 22
    private static let spacing: CGFloat = 9
    private static let titleAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.systemFont(ofSize: 7.5, weight: .semibold), .foregroundColor: NSColor.black.withAlphaComponent(0.7),
    ]
    private static let valueAttributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium), .foregroundColor: NSColor.black,
    ]

    static func draw(_ columns: [Column]) -> NSImage {
        let widths = columns.map { column in
            ceil(max(column.title.size(withAttributes: titleAttributes).width,
                     column.widest.size(withAttributes: valueAttributes).width))
        }
        let total = widths.reduce(0, +) + spacing * CGFloat(max(0, columns.count - 1))
        let image = NSImage(size: NSSize(width: total, height: height), flipped: false) { _ in
            var x: CGFloat = 0
            for (column, width) in zip(columns, widths) {
                column.title.draw(at: NSPoint(x: x, y: 12), withAttributes: titleAttributes)
                column.value.draw(at: NSPoint(x: x, y: -0.5), withAttributes: valueAttributes)
                x += width + spacing
            }
            return true
        }
        // A template image takes the menu bar's own text color, on light and dark wallpapers alike.
        image.isTemplate = true
        // The menu bar ignores SwiftUI accessibility labels, so VoiceOver reads the image's own description.
        image.accessibilityDescription = columns.map { "\($0.title) \($0.value)" }.joined(separator: ", ")
        return image
    }
}

/// Opens from the menu bar readout.
struct QuickPanel: View {
    @Environment(Monitor.self) private var monitor
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let now = monitor.current
        VStack(alignment: .leading, spacing: 14) {
            row("CPU", symbol: "cpu", tint: Theme.cpu, level: now?.cpu.usage, values: [
                now?.cpu.clockGHz.map { "\(Format.gigahertz($0)) GHz" },
                now?.cpu.temperature.map { "\(Format.degrees($0))°C" },
                now.map { "\(Format.percent($0.cpu.usage))%" },
            ])
            row("GPU", symbol: "display", tint: Theme.gpu, level: now?.gpu.usage, values: [
                now?.gpu.clockGHz.map { "\(Format.gigahertz($0)) GHz" },
                now?.gpu.temperature.map { "\(Format.degrees($0))°C" },
                now?.gpu.usage.map { "\(Format.percent($0))%" },
            ])
            row("Memory", symbol: "memorychip", tint: Theme.memory, level: now?.memory?.usage, values: [
                now?.memory.map { "\(Format.gibibytes($0.used)) of \(Format.memory($0.total))" },
                now?.memory.map { "\(Format.percent($0.usage))%" },
            ])
            row("Disk", symbol: "internaldrive", tint: Theme.disk, values: [
                now.map { "R \(Format.megabytes($0.disk.readMBps))" },
                now.map { "W \(Format.megabytes($0.disk.writeMBps)) MB/s" },
            ])
            row("Network", symbol: "network", tint: Theme.network, values: [
                now.map { "↓ \(Format.megabytes($0.network.downloadMBps))" },
                now.map { "↑ \(Format.megabytes($0.network.uploadMBps)) MB/s" },
            ])
            Divider()
            HStack {
                Button("Open Pulse") {
                    openWindow(id: PulseApp.mainWindow)
                    NSApp.activate()
                    dismiss()
                }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(16)
        .frame(width: 310)
    }

    /// A title with its readings, and a bar when the subsystem has a load between 0 and 1.
    private func row(_ title: String, symbol: String, tint: Color, level: Double? = nil,
                     values: [String?]) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(tint).frame(width: 18)
                Text(title).fontWeight(.medium)
                Spacer()
                Text(values.compactMap(\.self).joined(separator: "   "))
                    .monospacedDigit()
                    .lineLimit(1)
            }
            if let level {
                Capsule()
                    .fill(.quaternary)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(tint).frame(width: max(5, proxy.size.width * level))
                        }
                    }
                    .frame(height: 5)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
