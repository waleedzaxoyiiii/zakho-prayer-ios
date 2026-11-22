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
}
