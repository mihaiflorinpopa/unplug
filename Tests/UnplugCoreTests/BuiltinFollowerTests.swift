import XCTest
@testable import UnplugCore

final class BuiltinFollowerTests: XCTestCase {
    func builtin(on: Bool) -> Display {
        Display(uuid: "BUILTIN", displayID: 1, name: "Built-in Retina Display", isBuiltin: true, isConnected: on)
    }

    func monitor(_ uuid: String, on: Bool = true) -> Display {
        Display(uuid: uuid, displayID: 2, name: "Monitor \(uuid)", isBuiltin: false, isConnected: on)
    }

    func testTurnsBuiltinOffWhenAMonitorConnects() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
    }

    func testLeavesBuiltinOnWhenTheOptionIsOff() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
    }

    func testDoesNotTurnBuiltinOffAgainWhileTheMonitorStays() {
        // The user turned the built-in screen back on with the monitor still in.
        var follower = BuiltinFollower([builtin(on: true), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .none)
    }

    func testTurnsBuiltinOnWhenTheLastMonitorIsUnplugged() {
        for option in [true, false] {
            var follower = BuiltinFollower([builtin(on: false), monitor("A")])
            XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: option), .turnOn)
            XCTAssertTrue(follower.restorePending)
        }
    }

    func testCountsAMonitorTurnedOffInUnplugAsGone() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A"), monitor("B", on: false)])
        XCTAssertEqual(follower.update([builtin(on: false), monitor("B", on: false)], turnOffWithExternal: false), .turnOn)
    }

    func testKeepsTryingOnLaterChangesUntilTheBuiltinIsBack() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        // The first try failed, so the next change (or wake) asks again.
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertFalse(follower.restorePending)
    }

    func testRestoredStopsTrying() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertFalse(follower.restorePending)
    }

    func testPluggingAMonitorBackInCancelsTheRestore() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: true), .turnOn)
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: true), .none)
        XCTAssertFalse(follower.restorePending)
    }

    func testUnpluggingOneOfTwoMonitorsLeavesBuiltinOff() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A"), monitor("B")])
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: false), .none)
    }

    // On wake, monitors on a dock can drop out for a few seconds. The built-in
    // screen comes back meanwhile, so the Mac always has a screen, and turns off
    // again when they return, because the user had turned it off.
    func testBuiltinTurnsOffAgainWhenMonitorsComeBackAfterWake() {
        for option in [true, false] {
            var follower = BuiltinFollower([builtin(on: false), monitor("A")])
            XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: option), .turnOn)
            follower.restored()
            XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: option), .none)
            XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: option), .turnOff)
            XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: option), .none)
        }
    }

    func testTurningBuiltinOnYourselfAfterARestoreKeepsItOn() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        follower.userChanged()
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
    }

    // A monitor can be online but still asleep, so turning the built-in screen
    // off fails (it would be the last active display). Ask again on later changes.
    func testKeepsAskingToTurnBuiltinOffUntilItIsOff() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: true), .none)
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: true), .none)
    }

    func testTurningBuiltinOnYourselfStopsTheTurnOff() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
        follower.userChanged()
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .none)
    }

    // With the lid closed the built-in screen isn't listed at all. That says
    // nothing about it, so it mustn't change what the follower remembers.
    func testLidClosedAfterARestoreStillTurnsBuiltinOffWhenTheLidOpens() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([monitor("A")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .turnOff)
    }

    // The user kept the built-in screen on next to the monitor. Waking up
    // mustn't turn it off when the option is off.
    func testBuiltinKeptOnStaysOnWhenMonitorsComeBackAfterWake() {
        var follower = BuiltinFollower([builtin(on: true), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
    }

    func testStopsAskingToTurnBuiltinOffWhenTheMonitorsGo() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: true), .none)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: true), .none)
    }

    // After a restore, the monitor comes back asleep (the turn-off fails), then
    // drops out again. When it's back, the built-in screen still turns off.
    func testMonitorsDroppingOutAgainAfterAFailedTurnOffStillTurnBuiltinOff() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .turnOff)
    }

    // Once the built-in screen is off, however that happened (the follower, the
    // CLI, Keep Displays Off), the restore is over: turning it on again with the
    // CLI keeps it on.
    func testBuiltinOffEndsTheRestore() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
    }

    // Unplugging a dock, monitors leave one at a time and can come back in
    // another order (seen on a dock with two monitors).
    func testMonitorsLeavingOneByOneAndReturningInAnotherOrder() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A"), monitor("B")])
        XCTAssertEqual(follower.update([builtin(on: false), monitor("A")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("B")], turnOffWithExternal: false), .turnOff)
    }

    // A different monitor after a restore, like a projector in a meeting room,
    // isn't the setup the user turned the built-in screen off for.
    func testADifferentMonitorAfterARestoreLeavesBuiltinOn() {
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([builtin(on: true), monitor("P")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
    }

    // The option is on, but the user turned the built-in screen back on next to
    // the monitor. Waking up mustn't turn it off again.
    func testBuiltinKeptOnNextToAMonitorStaysOnAfterWakeWithTheOptionOn() {
        var follower = BuiltinFollower([builtin(on: true), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: true)], turnOffWithExternal: true), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .none)
    }

    // Plugging a monitor in with the lid closed, then opening the lid, doesn't
    // count as the monitor connecting.
    func testOpeningTheLidOnAMonitorLeavesBuiltinOn() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([], turnOffWithExternal: true), .none)
        XCTAssertEqual(follower.update([monitor("A")], turnOffWithExternal: true), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .none)
    }

    func testSwitchingTheOptionOffStopsAPendingTurnOff() {
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false), .none)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true), .none)
    }

    // A drop-out is a few seconds. Monitors coming back much later, or a
    // monitor unplugged long before, follow the setting instead.
    func testMonitorsBackAfterTheWindowFollowTheSetting() {
        let t0 = Date()
        var follower = BuiltinFollower([builtin(on: false), monitor("A")])
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false, at: t0), .turnOn)
        follower.restored()
        let later = t0 + BuiltinFollower.window + 1
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false, at: later), .none)
    }

    func testAMonitorUnpluggedLongBeforeIsNotPartOfTheDropOut() {
        let t0 = Date()
        var follower = BuiltinFollower([builtin(on: false), monitor("A"), monitor("B")])
        XCTAssertEqual(follower.update([builtin(on: false), monitor("B")], turnOffWithExternal: false, at: t0), .none)
        let later = t0 + BuiltinFollower.window + 1
        XCTAssertEqual(follower.update([builtin(on: false)], turnOffWithExternal: false, at: later), .turnOn)
        follower.restored()
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: false, at: later + 5), .none)
    }

    func testAFailedTurnOffIsDroppedAfterTheWindow() {
        let t0 = Date()
        var follower = BuiltinFollower([builtin(on: true)])
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true, at: t0), .turnOff)
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true, at: t0 + 5), .turnOff)
        let later = t0 + BuiltinFollower.window + 1
        XCTAssertEqual(follower.update([builtin(on: true), monitor("A")], turnOffWithExternal: true, at: later), .none)
    }

    func testDoesNothingWithoutABuiltinScreen() {
        var follower = BuiltinFollower([monitor("A")])
        XCTAssertEqual(follower.update([], turnOffWithExternal: true), .none)
    }
}
