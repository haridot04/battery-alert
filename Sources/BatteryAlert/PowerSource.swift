import Foundation
import IOKit.ps
import BatteryAlertCore

struct PowerStatus: Equatable {
    var reading: BatteryReading
    var isCharging: Bool
    var isCharged: Bool
    var minutesLeft: Int?
    var minutesToFull: Int?
}

/// Reads the internal battery via IOKit and reports changes.
final class PowerSource {
    private var runLoopSource: CFRunLoopSource?
    private let onChange: () -> Void

    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    deinit { stop() }

    /// Current reading, or nil if this Mac has no internal battery.
    static func read() -> BatteryReading? {
        readStatus()?.reading
    }

    /// Full status including charging state and time estimates, for the popover.
    static func readStatus() -> PowerStatus? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  desc[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = desc[kIOPSCurrentCapacityKey] as? Int,
                  let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0
            else { continue }

            let level = Int((Double(current) * 100 / Double(max)).rounded())
            let onBattery = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSBatteryPowerValue
            let isCharging = desc[kIOPSIsChargingKey] as? Bool ?? false
            let isCharged = desc[kIOPSIsChargedKey] as? Bool ?? false

            // Minutes; nil while macOS is still estimating.
            var minutesLeft: Int?
            if onBattery {
                let seconds = IOPSGetTimeRemainingEstimate()
                if seconds > 0 { minutesLeft = Int(seconds / 60) }
            }
            var minutesToFull: Int?
            if let m = desc[kIOPSTimeToFullChargeKey] as? Int, m >= 0, isCharging { minutesToFull = m }

            return PowerStatus(
                reading: BatteryReading(level: level, isOnBattery: onBattery),
                isCharging: isCharging,
                isCharged: isCharged || (!onBattery && !isCharging && level >= 100),
                minutesLeft: minutesLeft,
                minutesToFull: minutesToFull
            )
        }
        return nil
    }

    /// Subscribe to IOKit power source change notifications on the main run loop.
    func start() {
        guard runLoopSource == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            Unmanaged<PowerSource>.fromOpaque(context).takeUnretainedValue().onChange()
        }
        guard let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        runLoopSource = source
    }

    func stop() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .defaultMode)
            runLoopSource = nil
        }
    }
}
