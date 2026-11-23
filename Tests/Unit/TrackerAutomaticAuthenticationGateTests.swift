import XCTest
@testable import ZakhoPrayer

final class TrackerAutomaticAuthenticationGateTests: XCTestCase {
    func testAutomaticAttemptRunsOnceUntilLockIsDisabled() {
        var gate = TrackerAutomaticAuthenticationGate()

        XCTAssertTrue(gate.beginIfNeeded())
        XCTAssertFalse(gate.beginIfNeeded(), "A failed or cancelled biometric prompt must not automatically repeat.")

        gate.reset()
        XCTAssertTrue(gate.beginIfNeeded(), "Turning the lock off and on allows one new automatic prompt.")
    }

    func testSettingsAuthenticationGrantIsConsumedExactlyOnce() {
        var grant = TrackerFaceIDSettingsGrant()

        XCTAssertFalse(grant.consume())
        grant.recordSuccess()
        XCTAssertTrue(grant.isPending)
        XCTAssertTrue(grant.consume())
        XCTAssertFalse(grant.consume(), "A successful settings check must not cause a second Tracker prompt.")
    }

    func testClearingSettingsAuthenticationGrantPreventsTrackerBypass() {
        var grant = TrackerFaceIDSettingsGrant()
        grant.recordSuccess()

        grant.clear()

        XCTAssertFalse(grant.isPending)
        XCTAssertFalse(grant.consume())
    }
}
