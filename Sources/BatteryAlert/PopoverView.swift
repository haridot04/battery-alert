import SwiftUI
import BatteryAlertCore

/// Menu bar popover (DESIGN_v2a §3): hero readout + gauge with the bat, then 4 menu rows.
struct PopoverView: View {
    @ObservedObject var monitor: BatteryMonitor

    private enum Mode { case onBattery, charging, low }

    private var mode: Mode {
        guard let reading = monitor.reading else { return .onBattery }
        if !reading.isOnBattery { return .charging }
        return monitor.isLow ? .low : .onBattery
    }

    private var accent: Color { mode == .low ? Theme.warning : Theme.primary }

    var body: some View {
        VStack(spacing: 0) {
            hero
            menu
        }
        .frame(width: 320)
        .background(Theme.bg)
        .environment(\.colorScheme, .dark)
        .onAppear { monitor.refresh() }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            statusLine
            readout.padding(.top, 22)
            BatteryGauge(
                level: monitor.reading?.level ?? 0,
                fill: accent,
                marker: monitor.nextThreshold,
                low: mode == .low,
                charging: monitor.status?.isCharging ?? false,
                asleep: mode == .charging
            )
        }
        .padding(.top, 18)
        .padding(.horizontal, 20)
        .padding(.bottom, 22)
    }

    private var statusLine: some View {
        HStack {
            HStack(spacing: 8) {
                Rectangle()
                    .fill(accent)
                    .frame(width: 6, height: 6)
                    .shadow(color: accent, radius: 4)
                Text(statusLeft).capsLabel(11)
            }
            Spacer()
            Text(statusRight).capsLabel(11)
        }
        .lineLimit(1)
    }

    private var statusLeft: String {
        switch mode {
        case .onBattery: return "ON BATTERY"
        case .charging: return "CHARGING"
        case .low: return "LOW BATTERY"
        }
    }

    private var statusRight: String {
        switch mode {
        case .charging: return "BAT ASLEEP"
        case .low: return "BAT IS OUT"
        case .onBattery:
            if let next = monitor.nextThreshold { return "BAT VISITS AT \(next)%" }
            return "BAT STAYS HOME"
        }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(monitor.reading.map { "\($0.level)" } ?? "--")
                    .font(Theme.display(76, bold: true))
                    .trackingEm(-0.04, size: 76)
                    .foregroundStyle(mode == .low ? Theme.warning : Theme.text)
                    .frame(height: 72)
                Text("%")
                    .font(Theme.body(30, weight: 600))
                    .foregroundStyle(accent)
            }
            timeLine
                .font(Theme.body(15))
                .lineLimit(1)
        }
    }

    private var timeLine: Text {
        guard let status = monitor.status else { return Text("No battery found").foregroundColor(Theme.muted) }
        func value(_ s: String) -> Text { Text(s).foregroundColor(Theme.text) }
        func qualifier(_ s: String) -> Text { Text(s).foregroundColor(Theme.muted) }

        if status.reading.isOnBattery {
            guard let minutes = status.minutesLeft else { return value("Calculating…") }
            return value("\(Self.duration(minutes)) left")
                + qualifier(mode == .low ? " · plug in soon" : " at this pace")
        }
        if status.isCharged { return value("Fully charged") }
        if !status.isCharging { return value("Plugged in, not charging") }
        guard let minutes = status.minutesToFull else { return value("Calculating…") }
        return value(Self.duration(minutes)) + qualifier(" to full")
    }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    // MARK: Menu

    private var menu: some View {
        VStack(spacing: 0) {
            MenuRow(title: "App Settings", shortcut: "⌘ ,") {
                closePopover()
                WindowManager.shared.showSettings(monitor: monitor)
            }
            .keyboardShortcut(",", modifiers: .command)

            MenuRow(title: "Mac Battery Settings", showsArrow: true) {
                closePopover()
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }

            Rectangle().fill(Theme.line).frame(height: 1)
                .padding(.horizontal, 14)
                .padding(.vertical, 5)

            MenuRow(title: "About") {
                closePopover()
                WindowManager.shared.showAbout()
            }

            MenuRow(title: "Quit", shortcut: "⌘ Q") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(6)
        .background(Theme.panel)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    /// MenuBarExtra has no dismiss API; closing its key window hides the popover.
    private func closePopover() {
        NSApp.keyWindow?.close()
    }
}

/// One 36 pt menu row with hover highlight.
private struct MenuRow: View {
    let title: String
    var shortcut: String?
    var showsArrow = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(Theme.body(14, weight: 500))
                    .foregroundStyle(Theme.text)
                Spacer()
                if let shortcut {
                    Text(shortcut).font(Theme.body(13)).foregroundStyle(Theme.muted)
                }
                if showsArrow {
                    ArrowUpRight().stroke(Theme.muted, style: StrokeStyle(lineWidth: 1.5, lineCap: .square))
                        .frame(width: 12, height: 12)
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(hovering ? Theme.selected : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// The up-right arrow from the design: M4 2 H10 V8 M10 2 L2.5 9.5 in a 12 x 12 box.
private struct ArrowUpRight: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 12
        var p = Path()
        p.move(to: CGPoint(x: 4 * s, y: 2 * s))
        p.addLine(to: CGPoint(x: 10 * s, y: 2 * s))
        p.addLine(to: CGPoint(x: 10 * s, y: 8 * s))
        p.move(to: CGPoint(x: 10 * s, y: 2 * s))
        p.addLine(to: CGPoint(x: 2.5 * s, y: 9.5 * s))
        return p
    }
}

/// 20-segment fuel gauge with the bat standing on it (DESIGN_v2a §3, Gauge).
struct BatteryGauge: View {
    let level: Int
    let fill: Color
    /// Next threshold below the current level, or nil.
    let marker: Int?
    let low: Bool
    /// Pulse the next empty segment.
    let charging: Bool
    /// Plugged in: bat sleeps.
    let asleep: Bool

    private static let width: CGFloat = 280
    private static let segments = 20
    private static let gap: CGFloat = 3
    private static let batHeadroom: CGFloat = 60
    private static var pitch: CGFloat {
        (width - gap * CGFloat(segments - 1)) / CGFloat(segments) + gap
    }

    @State private var pulse = false

    private var filled: Int { Int((Double(level) / 5).rounded()) }

    /// Centre x of the marker for a threshold: the right edge of its last segment.
    private func markerX(_ threshold: Int) -> CGFloat {
        CGFloat(threshold) / 5 * Self.pitch - Self.gap / 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            bar
            labels
        }
        .padding(.top, Self.batHeadroom)
        .overlay(alignment: .topLeading) { bat }
    }

    private var bar: some View {
        HStack(spacing: Self.gap) {
            ForEach(0..<Self.segments, id: \.self) { i in
                Rectangle().fill(color(for: i))
            }
        }
        .frame(width: Self.width, height: 14)
        .onAppear {
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { pulse = true }
        }
    }

    private func color(for index: Int) -> Color {
        if index < filled { return fill }
        if charging, index == filled { return Theme.primary.opacity(pulse ? 0.4 : 0.12) }
        return Theme.panel
    }

    private var labels: some View {
        ZStack(alignment: .topLeading) {
            HStack {
                if low, let marker {
                    Text("\(marker)").capsLabel(10, color: Theme.warning)
                } else {
                    Text("E").capsLabel(10)
                }
                Spacer()
                Text("F").capsLabel(10)
            }
            if !low, let marker {
                Text("\(marker)")
                    .capsLabel(10, color: Theme.primary)
                    .fixedSize()
                    .alignmentGuide(.leading) { d in d.width / 2 - markerX(marker) }
            }
        }
        .frame(width: Self.width, height: 12)
    }

    private var bat: some View {
        let batWidth = BatPortrait.cropSize.width * 4
        let batHeight = BatPortrait.cropSize.height * 4
        let x: CGFloat
        if low {
            x = 0 // at the E end
        } else if let marker {
            x = markerX(marker) - batWidth / 2
        } else {
            x = markerX(filled * 5) - batWidth / 2 // no visit left: rest at the fill edge
        }

        return BatPortrait(pose: asleep ? .sleep : .idle, scale: 4)
            .overlay(alignment: .topTrailing) {
                if asleep {
                    Text("z Z")
                        .font(Theme.display(10))
                        .foregroundStyle(Theme.muted)
                        .fixedSize()
                        .offset(x: 24, y: -4)
                }
            }
            .offset(x: min(max(x, 0), Self.width - batWidth), y: Self.batHeadroom - batHeight)
    }
}
