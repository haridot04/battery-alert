import AppKit
import Combine
import BatteryAlertCore

/// App state: current battery, settings, and the bat director.
@MainActor
final class BatteryMonitor: ObservableObject {
    @Published private(set) var status: PowerStatus?
    var reading: BatteryReading? { status?.reading }

    @Published var thresholds: [Int] {
        didSet {
            // Reassigning inside didSet does not re-trigger it.
            let normalized = Thresholds.normalize(thresholds)
            if normalized != thresholds { thresholds = normalized }
            defaults.set(thresholds, forKey: Keys.thresholds)
            evaluate()
        }
    }
    @Published var nudgeEnabled: Bool {
        didSet { defaults.set(nudgeEnabled, forKey: Keys.nudgeEnabled); evaluate() }
    }
    @Published var unplugAt: Int {
        didSet { defaults.set(unplugAt, forKey: Keys.unplugAt); evaluate() }
    }
    @Published var shooMinutes: Int {
        didSet { defaults.set(shooMinutes, forKey: Keys.shooMinutes) }
    }
    @Published var soundEnabled: Bool {
        didSet { defaults.set(soundEnabled, forKey: Keys.soundEnabled) }
    }
    /// Sprite scale for the overlay bat: 3, 4 or 5.
    @Published var batScale: Int {
        didSet { defaults.set(batScale, forKey: Keys.batScale); bat.scale = CGFloat(batScale) }
    }
    /// nil follows the macOS Reduce Motion setting; set once the user flips the toggle.
    @Published var fadeOverride: Bool? {
        didSet { defaults.set(fadeOverride, forKey: Keys.fadeOverride) }
    }
    @Published var menuBarShowsPercent: Bool {
        didSet { defaults.set(menuBarShowsPercent, forKey: Keys.menuBarShowsPercent) }
    }

    var fadeInsteadOfFlying: Bool {
        get { fadeOverride ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
        set { fadeOverride = newValue }
    }

    static let shooOptions = [5, 10, 15, 30, 60]

    /// The bat is out (perched, or shooed but still below a threshold) on this discharge.
    var isLow: Bool {
        guard let reading, reading.isOnBattery else { return false }
        return !director.engine.fired.isEmpty
    }

    /// The next threshold below the current level: where the bat will visit next.
    var nextThreshold: Int? {
        guard let level = reading?.level else { return nil }
        return thresholds.filter { $0 < level }.max()
    }

    private let defaults = UserDefaults.standard
    private let bat = BatOverlay()
    private var director: BatDirector
    private var brain = BubbleBrain(copy: BatteryMonitor.loadCopy())
    private var powerSource: PowerSource?
    private var pollTimer: Timer?
    private var shooTimer: Timer?
    private var testWorkItems: [DispatchWorkItem] = []

    private enum Keys {
        static let thresholds = "thresholds"
        static let fired = "firedThresholds"
        static let nudgeFired = "nudgeFired"
        static let nudgeEnabled = "unplugNudgeEnabled"
        static let unplugAt = "unplugAt"
        static let shooMinutes = "shooMinutes"
        static let soundEnabled = "soundEnabled"
        static let batScale = "batScale"
        static let fadeOverride = "fadeInsteadOfFlying"
        static let menuBarShowsPercent = "menuBarShowsPercent"
    }

    init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            Keys.nudgeEnabled: true, Keys.unplugAt: 80,
            Keys.shooMinutes: 10, Keys.soundEnabled: true,
            Keys.batScale: 4, Keys.menuBarShowsPercent: true,
        ])
        thresholds = Thresholds.normalize(d.array(forKey: Keys.thresholds) as? [Int] ?? Thresholds.defaults)
        nudgeEnabled = d.bool(forKey: Keys.nudgeEnabled)
        unplugAt = d.integer(forKey: Keys.unplugAt)
        soundEnabled = d.bool(forKey: Keys.soundEnabled)
        batScale = [3, 4, 5].contains(d.integer(forKey: Keys.batScale)) ? d.integer(forKey: Keys.batScale) : 4
        fadeOverride = d.object(forKey: Keys.fadeOverride) as? Bool
        menuBarShowsPercent = d.bool(forKey: Keys.menuBarShowsPercent)
        let storedShoo = d.integer(forKey: Keys.shooMinutes)
        shooMinutes = Self.shooOptions.min { abs($0 - storedShoo) < abs($1 - storedShoo) } ?? 10
        // Persisted so relaunching mid-discharge doesn't count thresholds as new.
        director = BatDirector(
            fired: Set(d.array(forKey: Keys.fired) as? [Int] ?? []),
            nudgeFired: d.bool(forKey: Keys.nudgeFired)
        )
    }

    private var settings: BatSettings {
        BatSettings(
            thresholds: thresholds,
            unplugAt: nudgeEnabled ? unplugAt : nil,
            shooDuration: TimeInterval(shooMinutes * 60)
        )
    }

    func start() {
        bat.scale = CGFloat(batScale)
        bat.shouldFade = { [weak self] in self?.fadeInsteadOfFlying ?? false }
        bat.onClick = { [weak self] in self?.shoo() }
        bat.onArrived = { [weak self] in
            if self?.soundEnabled == true { Chirp.play() }
        }

        powerSource = PowerSource { [weak self] in
            Task { @MainActor in self?.refresh() }
        }
        powerSource?.start()

        // Backup poll, in case a change notification is missed.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }

        // Re-check right after wake, when several thresholds may have been crossed.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }

        refresh()
    }

    /// Dev aid for `--render-ui`: show a given state without reading the battery or saving anything.
    private(set) var isPreview = false

    func setPreview(status: PowerStatus, fired: Set<Int>) {
        isPreview = true
        self.status = status
        director = BatDirector(fired: fired)
    }

    func refresh() {
        guard !isPreview else { return }
        status = PowerSource.readStatus()
        evaluate()
    }

    func addThreshold(_ value: Int) { thresholds.append(value) }
    func removeThreshold(_ value: Int) { thresholds.removeAll { $0 == value } }

    /// Click on the bat.
    func shoo() {
        cancelTest()
        let commands = director.shoo(settings: settings, now: Date())
        if commands.isEmpty {
            bat.depart() // e.g. the test bat
        } else {
            apply(commands, reading: reading, newlyFired: [])
        }
        scheduleShooReturn()
    }

    /// Full cycle: fly in, perch with a line, shake with a shake line, say bye and take off.
    /// Only when no real bat is out (otherwise the real bat just shakes).
    func testBat() {
        guard !director.isPresent else {
            bat.shake()
            return
        }
        cancelTest()
        var testBrain = BubbleBrain(copy: brain.copy)
        let level = reading?.level ?? 20
        bat.arrive(saying: testBrain.arrive(threshold: nextThreshold ?? 20, level: level))
        let shakeLine = testBrain.drop(level: level - BubbleBrain.shakeLineEvery, newThreshold: nil)
        let bye = testBrain.bye()
        let shake = DispatchWorkItem { [weak self] in self?.bat.shake(saying: shakeLine) }
        let leave = DispatchWorkItem { [weak self] in
            guard let self, !self.director.isPresent else { return }
            self.bat.depart(saying: bye)
        }
        testWorkItems = [shake, leave]
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: shake)
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: leave)
    }

    /// copy.json from the app bundle, so lines can be edited without code changes.
    private static func loadCopy() -> [BubblePool: [String]] {
        if let url = Bundle.main.url(forResource: "copy", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let copy = try? BubbleBrain.loadCopy(from: data), !copy.isEmpty {
            return copy
        }
        NSLog("BatteryAlert: copy.json missing or invalid, using fallback lines")
        return [.polite: ["Plug me in?"], .needy: ["Charger, please."], .dramatic: ["CHARGER."],
                .shake: ["Ow."], .full: ["Unplug me?"], .bye: ["Thanks!"]]
    }

    private func cancelTest() {
        testWorkItems.forEach { $0.cancel() }
        testWorkItems = []
    }

    private func evaluate() {
        guard let reading else { return }
        let firedBefore = director.engine.fired
        let commands = director.process(reading, settings: settings, now: Date())
        if !commands.isEmpty { cancelTest() }
        apply(commands, reading: reading, newlyFired: director.engine.fired.subtracting(firedBefore))
        defaults.set(Array(director.engine.fired), forKey: Keys.fired)
        defaults.set(director.nudgeFired, forKey: Keys.nudgeFired)
        scheduleShooReturn()
    }

    private func apply(_ commands: [BatCommand], reading: BatteryReading?, newlyFired: Set<Int>) {
        let level = reading?.level ?? 0
        let onBattery = reading?.isOnBattery ?? true
        for command in commands {
            switch command {
            case .arrive:
                // Low battery: the most urgent crossed threshold picks the pool. Plugged in: the 80% nudge.
                let threshold = onBattery ? director.engine.fired.min() : nil
                bat.arrive(saying: brain.arrive(threshold: threshold, level: level))
            case .shake:
                bat.shake(saying: brain.drop(level: level, newThreshold: newlyFired.min()))
            case .depart:
                // Leaving because the charger went in: say bye first. Other departures leave quietly.
                bat.depart(saying: onBattery ? nil : brain.bye())
            }
        }
    }

    private func scheduleShooReturn() {
        shooTimer?.invalidate()
        shooTimer = nil
        guard let wake = director.nextWake else { return }
        let t = Timer(fire: wake.addingTimeInterval(0.5), interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        RunLoop.main.add(t, forMode: .common)
        shooTimer = t
    }
}
