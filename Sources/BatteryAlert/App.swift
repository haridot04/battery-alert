import SwiftUI
import BatteryAlertCore

@main
struct BatteryAlertApp: App {
    @StateObject private var monitor: BatteryMonitor

    init() {
        Theme.registerFonts()
        if let i = CommandLine.arguments.firstIndex(of: "--render-ui"), i + 1 < CommandLine.arguments.count {
            UISnapshots.render(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            exit(0)
        }
        let monitor = BatteryMonitor()
        monitor.start()
        // Dev aid: `open "build/Battery Alert.app" --args --test-bat` plays the test cycle on launch.
        if CommandLine.arguments.contains("--test-bat") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { monitor.testBat() }
        }
        // Dev aid: `--args --settings` / `--about` opens that window on launch.
        if CommandLine.arguments.contains("--settings") {
            DispatchQueue.main.async { WindowManager.shared.showSettings(monitor: monitor) }
        }
        if CommandLine.arguments.contains("--about") {
            DispatchQueue.main.async { WindowManager.shared.showAbout() }
        }
        _monitor = StateObject(wrappedValue: monitor)
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(monitor: monitor)
        } label: {
            MenuBarLabel(reading: monitor.reading, showsPercent: monitor.menuBarShowsPercent)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    let reading: BatteryReading?
    var showsPercent = true

    var body: some View {
        if let reading {
            HStack(spacing: 3) {
                Image(systemName: Self.symbol(for: reading))
                if showsPercent { Text("\(reading.level)%") }
            }
        } else {
            Image(systemName: "battery.0")
        }
    }

    static func symbol(for reading: BatteryReading) -> String {
        if !reading.isOnBattery { return "battery.100.bolt" }
        switch reading.level {
        case 88...: return "battery.100"
        case 63..<88: return "battery.75"
        case 38..<63: return "battery.50"
        case 13..<38: return "battery.25"
        default: return "battery.0"
        }
    }
}
