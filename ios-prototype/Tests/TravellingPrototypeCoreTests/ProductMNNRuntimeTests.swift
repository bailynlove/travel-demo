import XCTest
@testable import TravellingPrototypeCore

/// #22 — the Swift-side seam for the MNN runtime. The native framework plugs in
/// behind `MNNRuntimeBridge`; until linked, the stub reports "未链接".
final class ProductMNNRuntimeTests: XCTestCase {
    private struct LinkedFake: MNNRuntimeBridge {
        var isAvailable: Bool { true }
        func runtimeVersion() -> String? { "3.0.0" }
    }

    func testStatusShowsVersionWhenRuntimeLinked() {
        XCTAssertEqual(MNNRuntimeStatus.displayText(LinkedFake()), "MNN 3.0.0")
    }

    func testStatusShowsNotLinkedWhenRuntimeAbsent() {
        XCTAssertEqual(MNNRuntimeStatus.displayText(UnavailableMNNRuntime()), "MNN 未链接")
        XCTAssertFalse(UnavailableMNNRuntime().isAvailable)
        XCTAssertNil(UnavailableMNNRuntime().runtimeVersion())
    }
}
