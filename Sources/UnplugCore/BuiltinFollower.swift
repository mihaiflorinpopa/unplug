import Foundation

/// Decides what happens to the built-in screen after a display change: it
/// turns off when a monitor is plugged in, if the user asked for that, and it
/// always comes back when the last monitor goes away, so the Mac is never left
/// without a screen. When the same monitors come back soon after, for example
/// a few seconds after the Mac wakes, the built-in screen goes back to how it
/// was with them. Makes no display calls itself, so it can be tested.
public struct BuiltinFollower {
    public enum Action: Equatable {
        case none
        case turnOn
        case turnOff
    }

    /// How long a drop-out counts as one: monitors on a dock leave and come
    /// back within seconds when the Mac wakes or the dock is replugged. Only
    /// compared when a display change arrives; nothing waits on it.
    public static let window: TimeInterval = 60

    /// External displays (UUIDs) that were on at the last change, to notice one
    /// being plugged in or the last one going away.
    private var externals: Set<String>
    /// Monitors that went away while others stayed, since a dock's monitors
    /// leave one at a time and can come back in another order.
    private var gone: Set<String> = []
    private var lastDeparture: Date?
    /// Set when the last external display goes away while the built-in screen
    /// is off, until the built-in screen is back on.
    public private(set) var restorePending = false
    /// The monitors that went away, and whether the built-in screen was meant to
    /// be on with them, until one comes back, the user changes the built-in
    /// screen, or the window passes.
    private var away: (monitors: Set<String>, builtinOn: Bool, time: Date)?
    /// When turning the built-in screen off was first asked. It's asked again on
    /// later changes and wakes, since it fails while a monitor is online but
    /// still asleep, until it works or the window passes.
    private var turnOffAsked: Date?
    /// The turn-off comes from "turn off when a monitor connects", so it ends if
    /// the user switches that off.
    private var turnOffForOption = false

    public init(_ displays: [Display]) {
        externals = Self.externals(displays)
    }

    /// Call after every display change (and on wake) with the current displays.
    public mutating func update(_ displays: [Display], turnOffWithExternal: Bool, at time: Date = Date()) -> Action {
        let before = externals
        let now = Self.externals(displays)
        externals = now
        let left = before.subtracting(now)
        if !left.isEmpty {
            if let lastDeparture, time.timeIntervalSince(lastDeparture) > Self.window { gone = [] }
            gone.formUnion(left)
            lastDeparture = time
        }
        gone.subtract(now)
        if let away, time.timeIntervalSince(away.time) > Self.window { self.away = nil }
        if let turnOffAsked, time.timeIntervalSince(turnOffAsked) > Self.window { self.turnOffAsked = nil }
        // With the lid closed the built-in screen isn't listed, which says nothing
        // about it, so only the monitors are tracked until it's back.
        guard let builtin = displays.first(where: \.isBuiltin) else { return .none }
        if now.isEmpty {
            if !before.isEmpty {
                away = (gone, builtin.isConnected && turnOffAsked == nil, time)
                if !builtin.isConnected { restorePending = true }
            }
            gone = []
            turnOffAsked = nil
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
            turnOffAsked = nil
            return .none
        }
        if let away, !now.isEmpty {
            self.away = nil
            if !away.monitors.isDisjoint(with: now) {
                turnOffAsked = away.builtinOn ? nil : time
                turnOffForOption = false
                return turnOffAsked == nil ? .none : .turnOff
            }
        }
        if before.isEmpty, !now.isEmpty, turnOffWithExternal {
            turnOffAsked = time
            turnOffForOption = true
        }
        if turnOffForOption, !turnOffWithExternal { turnOffAsked = nil }
        return turnOffAsked == nil ? .none : .turnOff
    }

    /// The built-in screen is back on, so nothing is pending any more.
    public mutating func restored() {
        restorePending = false
    }

    /// The user turned the built-in screen on or off, or reconnected all
    /// displays, which replaces whatever the follower was waiting to do.
    public mutating func userChanged() {
        restorePending = false
        away = nil
        gone = []
        turnOffAsked = nil
    }

    private static func externals(_ displays: [Display]) -> Set<String> {
        Set(displays.filter { !$0.isBuiltin && $0.isConnected }.map(\.uuid))
    }
}
