import AppKit
import QuartzCore
import SwiftUI
import BatteryAlertCore

/// The bat on screen: a small transparent window that flies in, perches in the bottom right
/// corner of the main display, shakes, and flies away. While perched, a thought bubble above
/// and to the left of the bat says something. Click-through except on the bat's own pixels.
@MainActor
final class BatOverlay {
    /// Called when the user clicks the bat.
    var onClick: () -> Void = {}
    /// Called when the bat reaches the corner (for the chirp).
    var onArrived: () -> Void = {}

    /// Fade in and out instead of flying (Settings > Bat, or Reduce Motion).
    var shouldFade: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    /// Sprite scale (Settings > Bat > Bat size: 3, 4 or 5). The bubble uses the same scale.
    var scale: CGFloat = 4 {
        didSet {
            guard scale != oldValue else { return }
            layoutViews()
            screenChanged()
        }
    }
    private static let margin: CGFloat = 8

    // Sizes in sprite pixels. At 4x the window is 280 x 230 pt (Thought Bubble handoff).
    private static let windowPixels = CGSize(width: 70, height: 57.5)
    private static let bubblePixels = CGSize(width: 56, height: 34)

    private var size: CGSize {
        CGSize(width: (Self.windowPixels.width * scale).rounded(), height: (Self.windowPixels.height * scale).rounded())
    }

    // Timing (tune by eye).
    private static let flapFPS = 10.0
    private static let flyInDuration = 2.2
    private static let flyOutDuration = 1.6
    private static let landFrameTime = 0.1
    private static let shakeFrameTime = 0.06
    private static let shakeLoops = 2
    private static let fadeDuration = 0.4
    private static let bubbleDelay = 0.3
    private static let bubbleFade = 0.15
    private static let bubbleRise: CGFloat = 4
    private static let byeHold = 1.2

    private enum Phase {
        case away
        case flyingIn(from: CGPoint, control: CGPoint, start: TimeInterval)
        case landing(start: TimeInterval)
        case perched
        case shaking(start: TimeInterval)
        case takingOff(start: TimeInterval)
        case flyingOut(from: CGPoint, control: CGPoint, to: CGPoint, start: TimeInterval)
        case fading(in: Bool, start: TimeInterval)
    }

    private let sprites = BatSprites()
    private let window: NSPanel
    private let container: OverlayView
    private let batView: BatView
    private let bubbleView: NSHostingView<BubbleView>
    private var phase: Phase = .away
    private var timer: Timer?
    private var timerInterval: TimeInterval = 0
    private var pendingShake = false
    private var currentFrame = "idle_0"
    private var nextBlink: TimeInterval = 0
    private var nextTwitch: TimeInterval = 0
    private var idleOverride: (frame: String, until: TimeInterval)?
    private var monitors: [Any] = []

    // Bubble state.
    private var bubbleLine: BubbleLine?
    private var bubbleShown = false
    private var bubbleWork: DispatchWorkItem?
    private var departWork: [DispatchWorkItem] = []
    private var isDeparting: Bool { !departWork.isEmpty }

    var isVisible: Bool {
        if case .away = phase { return false }
        return true
    }

    init() {
        let initial = CGSize(width: 280, height: 230)
        container = OverlayView(frame: CGRect(origin: .zero, size: initial))
        batView = BatView(frame: .zero)
        bubbleView = NSHostingView(rootView: BubbleView(line: nil, scale: 4))
        window = NSPanel(
            contentRect: CGRect(origin: .zero, size: initial),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .statusBar
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = container

        bubbleView.wantsLayer = true
        bubbleView.alphaValue = 0
        container.addSubview(bubbleView)
        container.addSubview(batView)
        container.batView = batView
        batView.onClick = { [weak self] in self?.onClick() }
        layoutViews()

        // Only the bat's own pixels take clicks: flip ignoresMouseEvents as the pointer moves.
        let update: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMouseHit() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: update) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: { event in
            update(event)
            return event
        }) {
            monitors.append(local)
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenChanged() }
        }
    }

    // MARK: Commands

    /// Fly in and perch; `line` appears in the bubble 300 ms after landing.
    func arrive(saying line: BubbleLine? = nil) {
        let now = CACurrentMediaTime()
        if isDeparting {
            // Changed its mind before taking off (e.g. unplugged again during the bye line).
            cancelDeparture()
            bubbleLine = line ?? bubbleLine
            if bubbleShown { refreshBubble() } else { scheduleBubble(after: 0) }
            return
        }
        bubbleLine = line
        switch phase {
        case .away:
            if shouldFade() {
                setOrigin(perchPoint)
                window.alphaValue = 0
                show()
                phase = .fading(in: true, start: now)
                onArrived()
            } else {
                window.alphaValue = 1
                let from = flyInStart
                setOrigin(from)
                show()
                phase = .flyingIn(from: from, control: flyInControl(from: from), start: now)
            }
            startTimer(fps: 60)
        case .takingOff, .flyingOut:
            // Turn around mid-departure.
            let from = window.frame.origin
            phase = .flyingIn(from: from, control: flyInControl(from: from), start: now)
            startTimer(fps: 60)
        case .fading(in: false, _):
            phase = .fading(in: true, start: now - (1 - window.alphaValue) * Self.fadeDuration)
        default:
            break
        }
    }

    /// Shake on a 1% drop. A non-nil `line` replaces the bubble text; the bubble itself stays still.
    func shake(saying line: BubbleLine? = nil) {
        if let line {
            bubbleLine = line
            if bubbleShown { refreshBubble() }
        }
        guard !isDeparting else { return }
        switch phase {
        case .perched:
            phase = .shaking(start: CACurrentMediaTime())
            startTimer(fps: 60)
        case .flyingIn, .landing, .fading(in: true, _):
            pendingShake = true
        default:
            break
        }
    }

    /// Leave. With `line` (plugged in), the bat says it for about 1.2 s first.
    /// The bubble always fades out before the bat moves.
    func depart(saying line: BubbleLine? = nil) {
        pendingShake = false
        guard !isDeparting else { return }
        bubbleWork?.cancel()

        let perched: Bool
        switch phase {
        case .perched, .shaking, .fading(in: true, _): perched = true
        default: perched = false
        }

        guard perched else {
            hideBubble(animated: false)
            leave()
            return
        }

        var delay: TimeInterval = 0
        if let line {
            bubbleLine = line
            if bubbleShown { refreshBubble() } else { showBubble() }
            delay = Self.byeHold
        }
        if bubbleShown || line != nil {
            queueDeparture(after: delay) { [weak self] in self?.hideBubble(animated: true) }
            delay += Self.bubbleFade
        }
        queueDeparture(after: delay) { [weak self] in
            self?.departWork = []
            self?.leave()
        }
    }

    // MARK: Bubble

    private func scheduleBubble(after delay: TimeInterval) {
        bubbleWork?.cancel()
        guard bubbleLine != nil else { return }
        let work = DispatchWorkItem { [weak self] in self?.showBubble() }
        bubbleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func refreshBubble() {
        bubbleView.rootView = BubbleView(line: bubbleLine, scale: scale)
    }

    /// Fade in over 150 ms with a 4 pt rise (no rise with Reduce Motion / fade mode).
    private func showBubble() {
        guard bubbleLine != nil, isVisible else { return }
        refreshBubble()
        let final = bubbleFrame
        let rise = shouldFade() ? 0 : Self.bubbleRise
        bubbleView.frame = final.offsetBy(dx: 0, dy: -rise)
        bubbleView.alphaValue = 0
        bubbleShown = true
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = Self.bubbleFade
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            bubbleView.animator().alphaValue = 1
            bubbleView.animator().frame = final
        }
    }

    private func hideBubble(animated: Bool) {
        bubbleWork?.cancel()
        guard bubbleShown else { return }
        bubbleShown = false
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Self.bubbleFade
                bubbleView.animator().alphaValue = 0
            }
        } else {
            bubbleView.alphaValue = 0
        }
    }

    private func queueDeparture(after delay: TimeInterval, _ block: @escaping () -> Void) {
        let work = DispatchWorkItem(block: block)
        departWork.append(work)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancelDeparture() {
        departWork.forEach { $0.cancel() }
        departWork = []
    }

    /// The bat itself leaves: take off and fly away, or fade out.
    private func leave() {
        let now = CACurrentMediaTime()
        if shouldFade(), isVisible {
            if case .fading(in: false, _) = phase { return }
            phase = .fading(in: false, start: now - (1 - window.alphaValue) * Self.fadeDuration)
            startTimer(fps: 60)
            return
        }
        switch phase {
        case .perched, .shaking, .landing, .fading:
            window.alphaValue = 1
            phase = .takingOff(start: now)
            startTimer(fps: 60)
        case .flyingIn:
            beginFlyOut(now: now)
        default:
            break
        }
    }

    // MARK: Animation

    private func tick() {
        let now = CACurrentMediaTime()
        switch phase {
        case .away:
            stopTimer()
            return

        case let .flyingIn(from, control, start):
            let s = min((now - start) / Self.flyInDuration, 1)
            let u = 1 - (1 - s) * (1 - s) // ease out
            var p = Self.bezier(from, control, perchPoint, u)
            p.y += CGFloat(sin(now * 2 * .pi * 1.5) * 8 * (1 - s)) // bob while flying
            setOrigin(p)
            setFrame(flapFrame(now))
            if s >= 1 {
                setOrigin(perchPoint)
                phase = .landing(start: now)
                onArrived()
            }

        case let .landing(start):
            let i = Int((now - start) / Self.landFrameTime)
            if i < 3 {
                setFrame("land_\(i)")
            } else {
                enterPerched(now: now, justLanded: true)
            }

        case .perched:
            setFrame(idleFrame(now))

        case let .shaking(start):
            let i = Int((now - start) / Self.shakeFrameTime)
            if i < 4 * Self.shakeLoops {
                setFrame("shake_\(i % 4)")
            } else {
                enterPerched(now: now, justLanded: false)
            }

        case let .takingOff(start):
            let i = Int((now - start) / Self.landFrameTime)
            if i < 3 {
                setFrame("land_\(2 - i)")
            } else {
                beginFlyOut(now: now)
            }

        case let .flyingOut(from, control, to, start):
            let s = min((now - start) / Self.flyOutDuration, 1)
            setOrigin(Self.bezier(from, control, to, s * s)) // ease in
            setFrame(flapFrame(now))
            if s >= 1 { hide() }

        case let .fading(fadeIn, start):
            let s = min((now - start) / Self.fadeDuration, 1)
            window.alphaValue = fadeIn ? s : 1 - s
            setFrame("idle_0")
            if s >= 1 {
                if fadeIn { enterPerched(now: now, justLanded: true) } else { hide() }
            }
        }
        updateMouseHit()
    }

    private func enterPerched(now: TimeInterval, justLanded: Bool) {
        window.alphaValue = 1
        if justLanded, !bubbleShown { scheduleBubble(after: Self.bubbleDelay) }
        if pendingShake {
            pendingShake = false
            phase = .shaking(start: now)
            return
        }
        phase = .perched
        idleOverride = nil
        nextBlink = now + .random(in: 3...4)
        nextTwitch = now + .random(in: 7...9)
        setFrame("idle_0")
        startTimer(fps: 20) // idle needs few updates
    }

    private func beginFlyOut(now: TimeInterval) {
        let from = window.frame.origin
        let screen = Self.screenFrame
        let to = CGPoint(x: screen.maxX + 40, y: screen.maxY + 40)
        let control = CGPoint(x: from.x - 150, y: from.y + 350)
        phase = .flyingOut(from: from, control: control, to: to, start: now)
        startTimer(fps: 60)
    }

    private func flapFrame(_ now: TimeInterval) -> String {
        "fly_\(Int(now * Self.flapFPS) % 4)"
    }

    private func idleFrame(_ now: TimeInterval) -> String {
        if let o = idleOverride {
            if now < o.until { return o.frame }
            idleOverride = nil
        }
        if now >= nextBlink {
            nextBlink = now + .random(in: 3...4)
            idleOverride = ("idle_1", now + 0.15)
            return "idle_1"
        }
        if now >= nextTwitch {
            nextTwitch = now + .random(in: 7...9)
            idleOverride = ("idle_2", now + 0.25)
            return "idle_2"
        }
        return "idle_0"
    }

    // MARK: Geometry

    /// Main display (the one with the menu bar).
    private static var mainScreen: NSScreen? { NSScreen.screens.first }
    private static var screenFrame: CGRect { mainScreen?.frame ?? .zero }

    /// Window origin that puts it in the bottom right of the visible frame, clear of the Dock.
    private var perchPoint: CGPoint {
        let visible = Self.mainScreen?.visibleFrame ?? .zero
        return CGPoint(x: visible.maxX - size.width - Self.margin, y: visible.minY + Self.margin)
    }

    private var flyInStart: CGPoint {
        let screen = Self.screenFrame
        return CGPoint(x: max(screen.minX, perchPoint.x - 650), y: screen.maxY + 20)
    }

    private func flyInControl(from: CGPoint) -> CGPoint {
        // Swoop down first, then glide right into the corner.
        CGPoint(x: from.x + (perchPoint.x - from.x) * 0.25, y: perchPoint.y + 60)
    }

    private static func bezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ t: Double) -> CGPoint {
        let t = CGFloat(t), mt = 1 - t
        return CGPoint(
            x: mt * mt * p0.x + 2 * mt * t * p1.x + t * t * p2.x,
            y: mt * mt * p0.y + 2 * mt * t * p1.y + t * t * p2.y
        )
    }

    /// Bat: bottom right of the window. Bubble: top left.
    private var batFrame: CGRect {
        let w = CGFloat(BatSprites.width) * scale, h = CGFloat(BatSprites.height) * scale
        return CGRect(x: size.width - w, y: 0, width: w, height: h)
    }

    private var bubbleFrame: CGRect {
        let w = Self.bubblePixels.width * scale, h = Self.bubblePixels.height * scale
        return CGRect(x: 0, y: size.height - h, width: w, height: h)
    }

    private func layoutViews() {
        window.setContentSize(size)
        container.frame = CGRect(origin: .zero, size: size)
        batView.frame = batFrame
        bubbleView.frame = bubbleFrame
        refreshBubble()
    }

    private func screenChanged() {
        switch phase {
        case .perched, .shaking, .landing, .fading(in: true, _): setOrigin(perchPoint)
        default: break
        }
    }

    // MARK: Window plumbing

    private func setOrigin(_ p: CGPoint) {
        window.setFrameOrigin(CGPoint(x: p.x.rounded(), y: p.y.rounded()))
    }

    private func setFrame(_ name: String) {
        guard name != currentFrame || batView.layer?.contents == nil else { return }
        currentFrame = name
        batView.setImage(sprites.image(name))
    }

    private func show() {
        batView.setImage(sprites.image(currentFrame))
        window.orderFrontRegardless()
    }

    private func hide() {
        phase = .away
        pendingShake = false
        cancelDeparture()
        hideBubble(animated: false)
        bubbleLine = nil
        window.ignoresMouseEvents = true
        window.orderOut(nil)
        stopTimer()
    }

    private func startTimer(fps: Double) {
        let interval = 1 / fps
        if timer != nil, timerInterval == interval { return }
        timer?.invalidate()
        timerInterval = interval
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    /// Let clicks through unless the pointer is over an opaque pixel of the bat (never the bubble).
    private func updateMouseHit() {
        guard isVisible else { return }
        let mouse = NSEvent.mouseLocation
        let bat = batFrame.offsetBy(dx: window.frame.minX, dy: window.frame.minY)
        var hit = false
        if bat.contains(mouse) {
            let x = Int((mouse.x - bat.minX) / scale)
            let y = BatSprites.height - 1 - Int((mouse.y - bat.minY) / scale)
            hit = sprites.isOpaque(currentFrame, x: x, y: y)
        }
        if window.ignoresMouseEvents == hit { window.ignoresMouseEvents = !hit }
    }
}

/// Window content: only the bat view takes part in hit testing.
private final class OverlayView: NSView {
    weak var batView: NSView?

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let batView else { return nil }
        let local = convert(point, from: superview)
        return batView.frame.contains(local) ? batView : nil
    }
}

/// Draws one sprite frame scaled up with nearest-neighbour filtering.
private final class BatView: NSView {
    var onClick: () -> Void = {}

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.magnificationFilter = .nearest
        layer?.minificationFilter = .nearest
        layer?.contentsGravity = .resize
    }

    required init?(coder: NSCoder) { fatalError() }

    func setImage(_ image: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = image
        CATransaction.commit()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { onClick() }
}

/// The thought bubble: pixel bubble art plus centred Pixelify Sans text.
/// At 4x: bubble 224 x 136 pt, text box at x 30, y 22, 152 x 60 pt; all scale with the bat.
struct BubbleView: View {
    let line: BubbleLine?
    let scale: CGFloat

    private var unit: CGFloat { scale / 4 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let line, let image = Self.image(line.tone) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.none)
                    .antialiased(false)
                    .frame(width: 56 * scale, height: 34 * scale)
                Text(line.text)
                    .font(Theme.bubble(16 * unit))
                    .lineSpacing(0)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(hex: 0x0D0C0A))
                    .fixedSize() // lines carry their own breaks; never wrap
                    .frame(width: 152 * unit, height: 60 * unit)
                    .offset(x: 30 * unit, y: 22 * unit)
            }
        }
        .frame(width: 56 * scale, height: 34 * scale, alignment: .topLeading)
    }

    private static var cache: [BubbleTone: CGImage] = [:]

    static func image(_ tone: BubbleTone) -> CGImage? {
        if let cached = cache[tone] { return cached }
        let name = tone == .red ? "bubble_red" : "bubble_amber"
        guard let url = Bundle.main.resourceURL?.appendingPathComponent("\(name).png"),
              let image = NSImage(contentsOf: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else { return nil }
        cache[tone] = image
        return image
    }
}
