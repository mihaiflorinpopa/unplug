/// Decides what happens to the built-in screen after a display change: it
/// turns off when a monitor is plugged in, if the user asked for that, and it
/// always comes back when the last monitor goes away, so the Mac is never left
/// without a screen. When the same monitors come back, for example a few
/// seconds after the Mac wakes, the built-in screen goes back to how it was
/// with them. Makes no display calls itself, so it can be tested.
public struct BuiltinFollower {
    public enum Action: Equatable {
        case none
        case turnOn
        case turnOff
    }

    /// External displays (UUIDs) that were on at the last change, to notice one
    /// being plugged in or the last one going away.
    private var externals: Set<String>
    /// Monitors that went away while others stayed, since a dock's monitors
    /// leave one at a time and can come back in another order.
    private var gone: Set<String> = []
    /// Set when the last external display goes away while the built-in screen
    /// is off, until the built-in screen is back on.
    public private(set) var restorePending = false
    /// The monitors that went away, and whether the built-in screen was meant to
    /// be on with them. Kept until a monitor comes back or the user changes the
    /// built-in screen.
    private var away: (monitors: Set<String>, builtinOn: Bool)?
    /// Turning the built-in screen off failed, usually because a monitor is
    /// online but still asleep, so it's asked again on the next change or wake.
    private var turnOffPending = false
    /// The pending turn-off comes from "turn off when a monitor connects", so it
    /// ends if the user switches that off.
    private var turnOffForOption = false

    public init(_ displays: [Display]) {
        externals = Self.externals(displays)
    }

    /// Call after every display change (and on wake) with the current displays.
    public mutating func update(_ displays: [Display], turnOffWithExternal: Bool) -> Action {
        let before = externals
        let now = Self.externals(displays)
        externals = now
        gone = gone.union(before.subtracting(now)).subtracting(now)
        // With the lid closed the built-in screen isn't listed, which says nothing
        // about it, so only the monitors are tracked until it's back.
        guard let builtin = displays.first(where: \.isBuiltin) else { return .none }
        if now.isEmpty {
            if !before.isEmpty {
                away = (gone, builtin.isConnected && !turnOffPending)
                if !builtin.isConnected { restorePending = true }
            }
            gone = []
            turnOffPending = false
        } else {
            restorePending = false
        }
        if restorePending {
            if !builtin.isConnected { return .turnOn }
            restorePending = false
            return .none
        }
        guard builtin.isConnected else {
            away = nil
            turnOffPending = false
            return .none
        }
        if let away, !now.isEmpty {
            self.away = nil
            if !away.monitors.isDisjoint(with: now) {
                turnOffPending = !away.builtinOn
                turnOffForOption = false
                return turnOffPending ? .turnOff : .none
            }
        }
        if before.isEmpty, !now.isEmpty, turnOffWithExternal {
            turnOffPending = true
            turnOffForOption = true
        }
        if turnOffForOption, !turnOffWithExternal { turnOffPending = false }
        return turnOffPending ? .turnOff : .none
    }

    /// The built-in screen is back on, so nothing is pending any more.
    public mutating func restored() {
        restorePending = false
    }

    /// The user turned the built-in screen on or off, which replaces whatever
    /// the follower was waiting to do.
    public mutating func userChanged() {
        restorePending = false
        away = nil
        gone = []
        turnOffPending = false
    }

    private static func externals(_ displays: [Display]) -> Set<String> {
        Set(displays.filter { !$0.isBuiltin && $0.isConnected }.map(\.uuid))
    }
}
