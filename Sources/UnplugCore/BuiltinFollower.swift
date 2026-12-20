/// Decides what happens to the built-in screen after a display change: it
/// turns off when a monitor is plugged in, if the user asked for that, and it
/// always comes back when the last monitor goes away, so the Mac is never left
/// without a screen. Makes no display calls itself, so it can be tested.
public struct BuiltinFollower {
    public enum Action: Equatable {
        case none
        case turnOn
        case turnOff
    }

    /// External displays that were on at the last change, to notice one being
    /// plugged in or the last one going away.
    private var externalCount: Int
    /// Set when the last external display goes away while the built-in screen
    /// is off, until the built-in screen is back on.
    public private(set) var restorePending = false
    /// The built-in screen is on only because the monitors went away, for example
    /// for a few seconds after the Mac wakes. When they come back it turns off
    /// again, as the user had it.
    private var restoredForUser = false
    /// Turning the built-in screen off failed, usually because the monitor is
    /// online but still asleep, so it's asked again on the next change or wake.
    private var turnOffPending = false

    public init(_ displays: [Display]) {
        externalCount = Self.externals(displays)
    }

    /// Call after every display change (and on wake) with the current displays.
    public mutating func update(_ displays: [Display], turnOffWithExternal: Bool) -> Action {
        // With the lid closed the built-in screen isn't listed, which says nothing
        // about it, so nothing is updated until it's back.
        guard let builtin = displays.first(where: \.isBuiltin) else { return .none }
        let externals = Self.externals(displays)
        defer { externalCount = externals }
        if externals > 0 {
            restorePending = false
        } else {
            turnOffPending = false
            if externalCount > 0, !builtin.isConnected { restorePending = true }
        }
        if restorePending {
            if !builtin.isConnected { return .turnOn }
            restorePending = false
            return .none
        }
        guard builtin.isConnected else {
            restoredForUser = false
            turnOffPending = false
            return .none
        }
        if externalCount == 0, externals > 0, turnOffWithExternal || restoredForUser {
            turnOffPending = true
        }
        return turnOffPending ? .turnOff : .none
    }

    /// The built-in screen is back on, so nothing is pending any more.
    public mutating func restored() {
        restorePending = false
        restoredForUser = true
    }

    /// The user turned the built-in screen on or off, which replaces whatever
    /// the follower was waiting to do.
    public mutating func userChanged() {
        restorePending = false
        restoredForUser = false
        turnOffPending = false
    }

    private static func externals(_ displays: [Display]) -> Int {
        displays.filter { !$0.isBuiltin && $0.isConnected }.count
    }
}
