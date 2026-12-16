import XCTest
@testable import Runner

final class RunnerTests: XCTestCase {
  func testForegroundPermissionOnly() {
    let bundle = Bundle(for: AppDelegate.self)
    XCTAssertNotNil(bundle.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription"))
    let modes = bundle.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
    XCTAssertEqual(modes, ["remote-notification"])
  }
}
