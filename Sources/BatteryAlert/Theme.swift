import AppKit
import SwiftUI

/// Design tokens from DESIGN_v2a.md / the Paper file "BatteryApp". Always dark.
enum Theme {
    static let bg = Color(hex: 0x0D0C0A)
    static let panel = Color(hex: 0x1A1814)
    static let line = Color(hex: 0x2E2A23)
    static let text = Color(hex: 0xF3EBDD)
    static let muted = Color(hex: 0x9A9182)
    static let primary = Color(hex: 0xFFB020)
    static let warning = Color(hex: 0xFF4A2B)
    static let selected = Color(hex: 0x26231D)
    static let control = Color(hex: 0x3A352D)
    static let subtle = Color(hex: 0x4A443A)

    static let nsBG = NSColor(red: 0x0D / 255, green: 0x0C / 255, blue: 0x0A / 255, alpha: 1)

    static let radiusSmall: CGFloat = 6
    static let radiusLarge: CGFloat = 14

    // MARK: Fonts

    /// Registers the bundled fonts (Resources/Fonts) for this process. Call once at launch.
    static func registerFonts() {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return }
        for url in files where url.pathExtension == "ttf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    /// Silkscreen: pixel display face. Only Regular (400) and Bold (700) exist.
    static func display(_ size: CGFloat, bold: Bool = false) -> Font {
        let name = bold ? "Silkscreen-Bold" : "Silkscreen-Regular"
        if NSFont(name: name, size: size) != nil { return .custom(name, fixedSize: size) }
        return .system(size: size, weight: bold ? .bold : .regular, design: .monospaced)
    }

    /// Space Grotesk at any weight (it is a variable font, so 600 is set via the wght axis).
    static func body(_ size: CGFloat, weight: CGFloat = 400) -> Font {
        variable("Space Grotesk", size: size, weight: weight)
    }

    /// Pixelify Sans Medium: the thought bubble text. Ligatures off: its "fi" ligature reads as "A".
    static func bubble(_ size: CGFloat) -> Font {
        variable("Pixelify Sans", size: size, weight: 500, ligatures: false)
    }

    private static func variable(_ family: String, size: CGFloat, weight: CGFloat, ligatures: Bool = true) -> Font {
        let wghtAxis = 0x7767_6874 // 'wght'
        var base = NSFontDescriptor(fontAttributes: [.family: family])
            .addingAttributes([.variation: [wghtAxis: weight]])
        if !ligatures {
            base = base.addingAttributes([.featureSettings: [[
                NSFontDescriptor.FeatureKey.typeIdentifier: kLigaturesType,
                NSFontDescriptor.FeatureKey.selectorIdentifier: kCommonLigaturesOffSelector,
            ]]])
        }
        if let font = NSFont(descriptor: base, size: size), font.familyName == family {
            return Font(font)
        }
        let fallback: Font.Weight = weight >= 600 ? .semibold : weight >= 500 ? .medium : .regular
        return .system(size: size, weight: fallback)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension View {
    /// Letter spacing in em, as the design specifies it.
    func trackingEm(_ em: CGFloat, size: CGFloat) -> some View { tracking(em * size) }

    /// Small caps label: Silkscreen, uppercase, 0.12 em tracking.
    func capsLabel(_ size: CGFloat = 11, color: Color = Theme.muted) -> some View {
        font(Theme.display(size)).trackingEm(0.12, size: size).foregroundStyle(color)
    }
}

// MARK: - Controls

/// 38 x 22 pill toggle with a 16 pt knob.
struct PixelToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.easeOut(duration: 0.15)) { isOn.toggle() }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule().fill(isOn ? Theme.primary : Theme.control)
                Circle().fill(isOn ? Theme.bg : Theme.muted).frame(width: 16, height: 16).padding(3)
            }
            .frame(width: 38, height: 22)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// − value + stepper, 30 pt tall.
struct PixelStepper: View {
    let label: String
    let canDecrement: Bool
    let canIncrement: Bool
    let decrement: () -> Void
    let increment: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            stepButton("−", enabled: canDecrement, action: decrement)
            Text(label)
                .font(Theme.display(13))
                .foregroundStyle(Theme.text)
                .frame(width: 64)
            stepButton("+", enabled: canIncrement, action: increment)
        }
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusSmall).strokeBorder(Theme.line))
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(Theme.body(15))
                .foregroundStyle(Theme.muted)
                .frame(width: 28, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Segmented control: panel fill, 2 pt inner padding, selected segment in `control`.
struct PixelSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var pixelFont = true
    var segmentWidth: CGFloat? = 40

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(pixelFont ? Theme.display(12) : Theme.body(13, weight: 500))
                        .foregroundStyle(isSelected ? Theme.text : Theme.muted)
                        .padding(.horizontal, segmentWidth == nil ? 12 : 0)
                        .frame(width: segmentWidth, height: 26)
                        .background(RoundedRectangle(cornerRadius: 4).fill(isSelected ? Theme.control : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: Theme.radiusSmall).strokeBorder(Theme.line))
    }
}

/// Amber filled button with Silkscreen label (TEST FLIGHT).
struct PrimaryPixelButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.display(12))
            .trackingEm(0.12, size: 12)
            .foregroundStyle(Theme.bg)
            .padding(.horizontal, 16)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(Theme.primary))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Simple wrapping layout for the threshold chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [(indices: [Int], width: CGFloat, height: CGFloat)] {
        var rows: [(indices: [Int], width: CGFloat, height: CGFloat)] = []
        var current: (indices: [Int], width: CGFloat, height: CGFloat) = ([], 0, 0)
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.indices.isEmpty {
                rows.append(current)
                current = ([index], size.width, size.height)
            } else {
                current = (current.indices + [index], needed, max(current.height, size.height))
            }
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}
