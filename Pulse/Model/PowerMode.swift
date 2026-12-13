import Foundation
import Observation

/// The processor's energy preference, from 0 (fastest) to 255 (most power saving).
///
/// The optional HybridPM driver exposes it on hybrid Intel processors. Anyone can read the value, but
/// changing it takes an administrator.
enum PowerMode: Hashable, Sendable {
    case fast, balanced, saving
    /// A value set outside Pulse. Negative values leave the choice to macOS.
    case custom(Int)

    static let setting = "debug.hybridpm.epp"
    static let presets: [PowerMode] = [.fast, .balanced, .saving]

    init(value: Int) {
        self = Self.presets.first { $0.value == value } ?? .custom(value)
    }

    var value: Int {
        switch self {
        case .fast: 0
        case .balanced: 128
        case .saving: 192
        case .custom(let value): value
        }
    }

    var title: String {
        switch self {
        case .fast: "Fast"
        case .balanced: "Balanced"
        case .saving: "Power saving"
        case .custom(let value): value < 0 ? "Automatic" : "Custom (\(value))"
        }
    }

    var symbol: String {
        switch self {
        case .fast: "hare"
        case .balanced: "circle.lefthalf.filled"
        case .saving: "leaf"
        case .custom: "slider.horizontal.3"
        }
    }
}

/// Changes the power mode. macOS asks for the administrator password in its own window.
@MainActor @Observable
final class PowerModeControl {
    private(set) var isApplying = false
    var failure: String?

    func apply(_ mode: PowerMode) async {
        guard !isApplying else { return }
        isApplying = true
        defer { isApplying = false }

        // The command is built from a fixed name and an integer, so nothing else can reach the shell.
        let result = await AdministratorCommand.run("/usr/sbin/sysctl \(PowerMode.setting)=\(mode.value)",
                                                    prompt: "Pulse wants to change the CPU power mode.")
        switch result {
        case .cancelled:
            break
        case .failed(let message):
            failure = message
        case .succeeded:
            if Sysctl.int32(PowerMode.setting) != Int32(mode.value) {
                failure = "The driver did not accept the new value."
            }
        }
    }
}

enum AdministratorCommand {
    enum Result: Equatable, Sendable {
        case succeeded, cancelled
        case failed(String)
    }

    /// `command` and `prompt` must be constants without quotes or backslashes.
    static func run(_ command: String, prompt: String) async -> Result {
        await runScript("do shell script \"\(command)\" with prompt \"\(prompt)\" with administrator privileges")
    }

    /// Uses a separate process, so the readings keep updating while the password window is open.
    static func runScript(_ source: String) async -> Result {
        await withCheckedContinuation { continuation in
            let process = Process()
            let errors = Pipe()
            process.executableURL = URL(filePath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = errors
            process.terminationHandler = { process in
                let data = errors.fileHandleForReading.readDataToEndOfFile()
                let message = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: result(status: process.terminationStatus, message: message))
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(returning: .failed(error.localizedDescription))
            }
        }
    }

    private static func result(status: Int32, message: String) -> Result {
        if status == 0 { return .succeeded }
        // AppleScript reports error -128 when someone clicks Cancel.
        return message.contains("(-128)") ? .cancelled : .failed(message)
    }
}
