import Foundation
import IOKit.ps

enum BatteryEvent {
    case pluggedIn(Int)
    case unplugged(Int)
    case fullyCharged
    case low(Int)
}

/// Battery level and charging state, updated by macOS whenever they change.
@MainActor
final class BatteryService: ObservableObject {
    @Published private(set) var hasBattery = false
    @Published private(set) var percent = 100
    @Published private(set) var isCharging = false
    @Published private(set) var isPluggedIn = false
    @Published private(set) var isCharged = false
    /// Minutes to empty (on battery) or to full (charging), when macOS knows.
    @Published private(set) var minutesRemaining: Int?

    var onEvent: (@MainActor (BatteryEvent) -> Void)?

    private var source: CFRunLoopSource?

    func start() {
        refresh(announce: false)
        guard source == nil else { return }
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            let service = Unmanaged<BatteryService>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated {
                service.refresh(announce: true)
            }
        }
        if let loopSource = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), loopSource, .commonModes)
            source = loopSource
        }
    }

    func refresh(announce: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject] else {
            hasBattery = false
            return
        }

        for powerSource in list {
            guard let description = IOPSGetPowerSourceDescription(info, powerSource)?.takeUnretainedValue() as? [String: Any],
                  description["Type"] as? String == "InternalBattery" else { continue }

            let current = description["Current Capacity"] as? Int ?? 0
            let maximum = description["Max Capacity"] as? Int ?? 100
            let newPercent = maximum > 0 ? Int((Double(current) / Double(maximum) * 100).rounded()) : current
            let pluggedIn = description["Power Source State"] as? String == "AC Power"
            let charging = description["Is Charging"] as? Bool ?? false
            let charged = description["Is Charged"] as? Bool ?? false
            let toEmpty = description["Time to Empty"] as? Int ?? -1
            let toFull = description["Time to Full Charge"] as? Int ?? -1

            if announce && hasBattery {
                if pluggedIn && !isPluggedIn {
                    onEvent?(.pluggedIn(newPercent))
                } else if !pluggedIn && isPluggedIn {
                    onEvent?(.unplugged(newPercent))
                } else if pluggedIn && (charged || newPercent >= 100) && !(isCharged || percent >= 100) {
                    onEvent?(.fullyCharged)
                } else if !pluggedIn, [20, 10, 5].contains(where: { newPercent <= $0 && percent > $0 }) {
                    onEvent?(.low(newPercent))
                }
            }

            hasBattery = true
            percent = newPercent
            isPluggedIn = pluggedIn
            isCharging = charging
            isCharged = charged
            let minutes = pluggedIn ? toFull : toEmpty
            minutesRemaining = minutes > 0 ? minutes : nil
            return
        }
        hasBattery = false
    }

    // MARK: - Previews

    func setPreview(percent: Int, charging: Bool) {
        hasBattery = true
        self.percent = percent
        isCharging = charging
        isPluggedIn = charging
    }
}
