import SwiftUI

/// Switches the CPU power mode. The checkmark follows the driver's actual value.
struct PowerModeMenu: View {
    let current: PowerMode
    @State private var control = PowerModeControl()
    /// The last value set outside Pulse, kept so it can be chosen again.
    @AppStorage("customEnergyPreference") private var customValue: Int?

    var body: some View {
        Menu {
            Picker("CPU power mode", selection: selection) {
                ForEach(choices, id: \.self) { mode in
                    Label(mode.title, systemImage: mode.symbol).tag(mode)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label(current.title, systemImage: current.symbol).labelStyle(.titleAndIcon)
        }
        .disabled(control.isApplying)
        .help("CPU power mode. Changing it needs an administrator password.")
        .onChange(of: current, initial: true) {
            if case .custom(let value) = current { customValue = value }
        }
        .alert("The power mode was not changed", isPresented: hasFailure) {
            Button("OK") { control.failure = nil }
        } message: {
            Text(control.failure ?? "")
        }
    }

    private var choices: [PowerMode] {
        if case .custom = current { return PowerMode.presets + [current] }
        return PowerMode.presets + [customValue.map(PowerMode.custom)].compactMap(\.self)
    }

    private var selection: Binding<PowerMode> {
        Binding { current } set: { mode in
            Task { await control.apply(mode) }
        }
    }

    private var hasFailure: Binding<Bool> {
        Binding { control.failure != nil } set: { if !$0 { control.failure = nil } }
    }
}
