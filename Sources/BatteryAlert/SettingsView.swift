import SwiftUI
import ServiceManagement
import BatteryAlertCore

/// App Settings window (DESIGN_v2a §4): title bar with tabs, then Alerts / Bat / General.
struct SettingsView: View {
    @ObservedObject var monitor: BatteryMonitor
    @State private var tab: Tab

    init(monitor: BatteryMonitor, initialTab: Tab = .alerts) {
        self.monitor = monitor
        _tab = State(initialValue: initialTab)
    }

    enum Tab: String, CaseIterable {
        case alerts = "ALERTS", bat = "BAT", general = "GENERAL"
    }

    var body: some View {
        VStack(spacing: 0) {
            titleBar
            Group {
                switch tab {
                case .alerts: AlertsTab(monitor: monitor)
                case .bat: BatTab(monitor: monitor)
                case .general: GeneralTab(monitor: monitor)
                }
            }
            .padding(.top, 28)
            .padding(.horizontal, 28)
            .padding(.bottom, 32)
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        .background(Theme.bg)
    }

    private var titleBar: some View {
        VStack(alignment: .leading, spacing: 18) {
            // The system traffic lights sit at the left of this row.
            Text("Bat Settings")
                .font(Theme.body(13, weight: 500))
                .foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 14)

            HStack(spacing: 28) {
                ForEach(Tab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        Text(item.rawValue)
                            .capsLabel(12, color: tab == item ? Theme.text : Theme.muted)
                            .padding(.bottom, 12)
                            .overlay(alignment: .bottom) {
                                Rectangle().fill(tab == item ? Theme.primary : .clear).frame(height: 2)
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 7)
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.panel)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

// MARK: - Rows

/// Title + muted description on the left, control on the right.
private struct SettingRow<Control: View>: View {
    let title: String
    let description: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.body(15, weight: 500)).foregroundStyle(Theme.text)
                Text(description).font(Theme.body(13)).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            control
        }
    }
}

/// Rows separated by 1 px lines, 16 pt padding; none outside the first and last unless `topRule`.
private struct RowStack: View {
    var topRule = false
    let rows: [AnyView]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                rows[i]
                    .padding(.top, i == 0 && !topRule ? 0 : 16)
                    .padding(.bottom, i == rows.count - 1 ? 0 : 16)
                    .overlay(alignment: .bottom) {
                        if i < rows.count - 1 { Rectangle().fill(Theme.line).frame(height: 1) }
                    }
            }
        }
        .overlay(alignment: .top) {
            if topRule { Rectangle().fill(Theme.line).frame(height: 1) }
        }
    }
}

// MARK: - Alerts

private struct AlertsTab: View {
    @ObservedObject var monitor: BatteryMonitor
    @State private var adding = false
    @State private var newValue = ""
    @FocusState private var fieldFocused: Bool

    private var parsedNewValue: Int? {
        guard let v = Int(newValue.trimmingCharacters(in: .whitespaces)),
              Thresholds.validRange.contains(v), !monitor.thresholds.contains(v) else { return nil }
        return v
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Bat arrives at").font(Theme.body(15, weight: 600)).foregroundStyle(Theme.text)
                    Text("Once per level, each time you unplug. Plugging in sends it home.")
                        .font(Theme.body(13)).foregroundStyle(Theme.muted)
                }
                FlowLayout(spacing: 8) {
                    ForEach(monitor.thresholds, id: \.self) { value in
                        chip(value)
                    }
                    addChip
                }
            }

            RowStack(topRule: true, rows: [
                AnyView(SettingRow(title: "Unplug nudge", description: "Bat shows up once you're charged this far") {
                    HStack(spacing: 14) {
                        PixelToggle(isOn: $monitor.nudgeEnabled)
                        PixelStepper(
                            label: "\(monitor.unplugAt)%",
                            canDecrement: monitor.unplugAt > 50, canIncrement: monitor.unplugAt < 100,
                            decrement: { monitor.unplugAt = max(50, monitor.unplugAt - 5) },
                            increment: { monitor.unplugAt = min(100, monitor.unplugAt + 5) }
                        )
                        .disabled(!monitor.nudgeEnabled)
                        .opacity(monitor.nudgeEnabled ? 1 : 0.5)
                    }
                }),
                AnyView(SettingRow(
                    title: "Shoo for",
                    description: "Below \(BatDirector.shooReturnBelow)%, a shooed bat returns after this long"
                ) {
                    let options = BatteryMonitor.shooOptions
                    let index = options.firstIndex(of: monitor.shooMinutes) ?? 1
                    PixelStepper(
                        label: "\(monitor.shooMinutes) MIN",
                        canDecrement: index > 0, canIncrement: index < options.count - 1,
                        decrement: { monitor.shooMinutes = options[max(0, index - 1)] },
                        increment: { monitor.shooMinutes = options[min(options.count - 1, index + 1)] }
                    )
                }),
            ])
        }
    }

    private func chip(_ value: Int) -> some View {
        HStack(spacing: 10) {
            Text("\(value)%")
                .font(Theme.display(14))
                .foregroundStyle(value == monitor.thresholds.min() ? Theme.warning : Theme.text)
            Button { monitor.removeThreshold(value) } label: {
                Text("×").font(Theme.body(14)).foregroundStyle(Theme.muted)
            }
            .buttonStyle(.plain)
            .help("Remove \(value)%")
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusSmall).strokeBorder(Theme.line))
    }

    @ViewBuilder
    private var addChip: some View {
        let dashed = RoundedRectangle(cornerRadius: Theme.radiusSmall)
            .strokeBorder(Theme.subtle, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        if adding {
            HStack(spacing: 2) {
                TextField("", text: $newValue, prompt: Text("1–99").foregroundColor(Theme.subtle))
                    .textFieldStyle(.plain)
                    .font(Theme.display(14))
                    .foregroundStyle(newValue.isEmpty || parsedNewValue != nil ? Theme.text : Theme.warning)
                    .frame(width: 44)
                    .focused($fieldFocused)
                    .onSubmit(commit)
                    .onExitCommand(perform: cancel)
                    .onChange(of: fieldFocused) { focused in if !focused { cancel() } }
                Text("%").font(Theme.display(14)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 14)
            .frame(height: 34)
            .overlay(dashed)
            .onAppear { fieldFocused = true }
        } else {
            Button {
                adding = true
            } label: {
                Text("+ Add level")
                    .font(Theme.body(13, weight: 500))
                    .foregroundStyle(Theme.primary)
                    .padding(.horizontal, 14)
                    .frame(height: 34)
                    .overlay(dashed)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func commit() {
        guard let value = parsedNewValue else { return } // keep the field open on invalid input
        monitor.addThreshold(value)
        cancel()
    }

    private func cancel() {
        adding = false
        newValue = ""
    }
}

// MARK: - Bat

private struct BatTab: View {
    @ObservedObject var monitor: BatteryMonitor

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            stage
            RowStack(topRule: true, rows: [
                AnyView(SettingRow(title: "Chirp on arrival", description: "A short 8-bit squeak when the bat lands") {
                    PixelToggle(isOn: $monitor.soundEnabled)
                }),
                AnyView(SettingRow(title: "Bat size", description: "How big it looks in the corner of your screen") {
                    PixelSegmented(options: [(3, "3X"), (4, "4X"), (5, "5X")], selection: $monitor.batScale)
                }),
                AnyView(SettingRow(title: "Fade in instead of flying", description: "Follows Reduce Motion in macOS by default") {
                    PixelToggle(isOn: Binding(
                        get: { monitor.fadeInsteadOfFlying },
                        set: { monitor.fadeInsteadOfFlying = $0 }
                    ))
                }),
            ])
        }
    }

    private var stage: some View {
        ZStack(alignment: .topLeading) {
            FlightPath()
                .stroke(Theme.subtle, style: StrokeStyle(lineWidth: 2, lineCap: .square, dash: [2, 6]))
                .frame(width: 270, height: 50)
                .offset(x: 130, y: 18)
            BatPortrait(pose: .idle, scale: 5)
                .offset(x: 410, y: 8)

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("PREVIEW").capsLabel(11)
                    Text("Fly in, perch, shake, fly off")
                        .font(Theme.body(15, weight: 600))
                        .foregroundStyle(Theme.text)
                }
                Spacer()
                Button("TEST FLIGHT") { monitor.testBat() }
                    .buttonStyle(PrimaryPixelButtonStyle())
            }
            .padding(20)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 150)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.line))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// Decorative path from the design: M2 4 C70 4 130 46 266 30 in a 270 x 50 box.
private struct FlightPath: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 2, y: 4))
        p.addCurve(to: CGPoint(x: 266, y: 30), control1: CGPoint(x: 70, y: 4), control2: CGPoint(x: 130, y: 46))
        return p
    }
}

// MARK: - General

private struct GeneralTab: View {
    @ObservedObject var monitor: BatteryMonitor
    @State private var loginStatus = LoginItem.status
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RowStack(rows: [
                AnyView(SettingRow(title: "Launch at login", description: "So the bat is always on watch") {
                    PixelToggle(isOn: Binding(
                        get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                        set: setLogin
                    ))
                }),
                AnyView(SettingRow(title: "Menu bar shows", description: "What sits next to your clock") {
                    PixelSegmented(
                        options: [(false, "Icon"), (true, "Icon + \(monitor.reading?.level ?? 0)%")],
                        selection: $monitor.menuBarShowsPercent,
                        pixelFont: false,
                        segmentWidth: nil
                    )
                }),
            ])
            if loginStatus == .requiresApproval {
                Button("Approve Battery Bat in System Settings > Login Items") { LoginItem.openSettings() }
                    .buttonStyle(.plain)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.primary)
            }
            if let loginError {
                Text(loginError).font(Theme.body(13)).foregroundStyle(Theme.warning)
            }
        }
        .onAppear { loginStatus = LoginItem.status }
    }

    private func setLogin(_ enabled: Bool) {
        do {
            try LoginItem.set(enabled)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        loginStatus = LoginItem.status
    }
}
