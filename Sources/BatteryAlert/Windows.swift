import AppKit
import SwiftUI

/// Opens the App Settings and About windows (dark, custom title bar, size fits content).
@MainActor
final class WindowManager {
    static let shared = WindowManager()

    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?

    func showSettings(monitor: BatteryMonitor) {
        if settingsWindow == nil {
            settingsWindow = makeWindow(title: "Bat Settings", content: SettingsView(monitor: monitor))
        }
        present(settingsWindow!)
    }

    func showAbout() {
        if aboutWindow == nil {
            aboutWindow = makeWindow(title: "About", content: AboutView())
        }
        present(aboutWindow!)
    }

    private func makeWindow<Content: View>(title: String, content: Content) -> NSWindow {
        let hosting = NSHostingController(rootView: content.environment(\.colorScheme, .dark))
        hosting.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: hosting)
        window.title = title
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = Theme.nsBG
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

// MARK: - About (DESIGN_v2a §5)

struct AboutView: View {
    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "V\(v.uppercased()) · PERSONAL BUILD"
    }

    var body: some View {
        VStack(spacing: 0) {
            BatPortrait(pose: .idle, scale: 6)

            VStack(spacing: 8) {
                Text("BATTERY BAT")
                    .font(Theme.display(22, bold: true))
                    .trackingEm(0.02, size: 22)
                    .foregroundStyle(Theme.text)
                Text(version)
                    .font(Theme.display(10))
                    .trackingEm(0.14, size: 10)
                    .foregroundStyle(Theme.primary)
                Text("A small bat that turns\n\"plug me in\" into a visit.")
                    .font(Theme.body(14))
                    .lineSpacing(3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 8)
            }
            .padding(.vertical, 24)

            Text("Made by Hari")
                .font(Theme.body(13))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
                .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .padding(.top, 36)
        .padding(.horizontal, 28)
        .padding(.bottom, 28)
        .frame(width: 300)
        .background(Theme.bg)
    }
}
