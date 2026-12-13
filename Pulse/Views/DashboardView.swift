import SwiftUI

struct DashboardView: View {
    @Environment(Monitor.self) private var monitor

    var body: some View {
        GeometryReader { proxy in
            let space = Theme.panelSpacing
            VStack(spacing: space) {
                // The processors lead. The three panels below share the rest of the height.
                HStack(spacing: space) {
                    CPUPanel().frame(width: (proxy.size.width - space) * 0.54)
                    GPUPanel()
                }
                .frame(height: (proxy.size.height - space) * 0.58)
                HStack(spacing: space) {
                    MemoryPanel()
                    DiskPanel()
                    NetworkPanel()
                }
            }
        }
        .padding([.horizontal, .bottom], Theme.panelSpacing)
        .padding(.top, 4)
        .frame(minWidth: 1020, minHeight: 720)
        .background { Backdrop() }
        .containerBackground(.regularMaterial, for: .window)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle("Pulse")
        .navigationSubtitle(monitor.isPaused ? "Paused" : "Live · last 60 seconds")
        .toolbar { controls }
    }

    @ToolbarContentBuilder private var controls: some ToolbarContent {
        @Bindable var monitor = monitor
        if let powerMode = monitor.powerMode {
            ToolbarItem { PowerModeMenu(current: powerMode) }
            ToolbarSpacer(.fixed)
        }
        ToolbarItem {
            Picker("Update every", selection: $monitor.interval) {
                ForEach(Monitor.intervals, id: \.self) { seconds in
                    Text("\(seconds.formatted()) s").tag(seconds)
                }
            }
            .pickerStyle(.segmented)
            .help("Time between updates")
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Button(monitor.isPaused ? "Resume" : "Pause",
                   systemImage: monitor.isPaused ? "play.fill" : "pause.fill") {
                monitor.isPaused.toggle()
            }
            .keyboardShortcut(.space, modifiers: [])
            .help(monitor.isPaused ? "Resume live updates (Space)" : "Freeze the readings (Space)")
        }
    }
}

/// Soft color behind each panel, so the glass has something to bend and each subsystem keeps its hue.
private struct Backdrop: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                glow(Theme.cpu, x: 0.16, y: 0.12, in: proxy.size)
                glow(Theme.gpu, x: 0.92, y: 0.08, in: proxy.size)
                glow(Theme.memory, x: 0.08, y: 1.0, in: proxy.size)
                glow(Theme.disk, x: 0.50, y: 1.0, in: proxy.size)
                glow(Theme.network, x: 0.94, y: 1.0, in: proxy.size)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func glow(_ color: Color, x: CGFloat, y: CGFloat, in size: CGSize) -> some View {
        let radius = max(size.width, size.height) * 0.36
        return RadialGradient(colors: [color.opacity(0.34), color.opacity(0)], center: .center,
                              startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 2)
            .position(x: size.width * x, y: size.height * y)
    }
}
