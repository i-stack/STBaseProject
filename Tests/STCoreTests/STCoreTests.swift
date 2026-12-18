import XCTest
@testable import STBaseProject

final class STCoreTests: XCTestCase {
    func testVersionIsNotEmpty() {
        XCTAssertFalse(STCore.version.isEmpty)
    }
}
