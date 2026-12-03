import AppKit
import SwiftUI
import BatteryAlertCore

/// Dev aid: `open "build/Battery Alert.app" --args --render-ui <dir>` writes PNGs of each screen
/// in sample states, for checking against the Paper design without screen recording.
@MainActor
enum UISnapshots {
    static func render(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let monitor = BatteryMonitor()

        func save<V: View>(_ name: String, _ view: V) {
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, .dark))
            renderer.scale = 2
            guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
                  let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            else { NSLog("BatteryAlert: could not render \(name)"); return }
            try? png.write(to: dir.appendingPathComponent("\(name).png"))
        }

        let states: [(String, PowerStatus, Set<Int>)] = [
            ("popover-on-battery", .init(reading: .init(level: 51, isOnBattery: true), isCharging: false, isCharged: false, minutesLeft: 192), []),
            ("popover-charging", .init(reading: .init(level: 77, isOnBattery: false), isCharging: true, isCharged: false, minutesToFull: 38), []),
            ("popover-low", .init(reading: .init(level: 8, isOnBattery: true), isCharging: false, isCharged: false, minutesLeft: 24), Set(monitor.thresholds.filter { $0 >= 8 })),
        ]
        for (name, status, fired) in states {
            monitor.setPreview(status: status, fired: fired)
            save(name, PopoverView(monitor: monitor))
        }
        for tab in SettingsView.Tab.allCases {
            save("settings-\(tab.rawValue.lowercased())", SettingsView(monitor: monitor, initialTab: tab))
        }
        save("about", AboutView())

        // Overlay at 4x: bubble top left, bat bottom right, on a mid-grey "wallpaper".
        let samples: [(String, BubbleLine)] = [
            ("bubble-polite", .init(text: "Psst. Snack time?\nCable, please.", tone: .amber)),
            ("bubble-widest", .init(text: "Full bat.\nLet go of the cable.", tone: .amber)),
            ("bubble-dramatic", .init(text: "This is fine.\n(It is not.)", tone: .red)),
            ("bubble-short", .init(text: "Ow.", tone: .red)),
        ]
        for (name, line) in samples {
            save(name, ZStack(alignment: .topLeading) {
                Color(hex: 0x5A6B7A)
                BubbleView(line: line, scale: 4)
                BatSpriteFrame(scale: 4).offset(x: 280 - 160, y: 230 - 96)
            }.frame(width: 280, height: 230))
        }
    }
}

/// The full 40 x 24 perched frame, for overlay snapshots.
private struct BatSpriteFrame: View {
    let scale: CGFloat
    var body: some View {
        if let url = Bundle.main.resourceURL?.appendingPathComponent("frames/idle_0.png"),
           let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            Image(decorative: image, scale: 1).resizable().interpolation(.none)
                .frame(width: 40 * scale, height: 24 * scale)
        }
    }
}
