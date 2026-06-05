import XCTest
@testable import TravellingPrototypeCore

final class NavigationModelTests: XCTestCase {
    func testBottomNavigationMatchesDesignReference() {
        let items = BottomNavigationModel.designReferenceItems

        XCTAssertEqual(items.map(\.title), ["首页", "盯盘", "", "游记", "我的"])
        XCTAssertEqual(items.map(\.route), [.home, .watch, .create, .journal, .me])
        XCTAssertEqual(items.map(\.isPrimary), [false, false, true, false, false])
    }

    func testPrimaryCreateItemIsAlignedWithOtherTabIcons() {
        let layout = BottomNavigationLayout(selection: .home)

        XCTAssertEqual(layout.presentation(for: .create).verticalOffset, 0)
    }

    func testPrimaryCreateItemOnlyCastsShadowWhenSelected() {
        let homeSelectedLayout = BottomNavigationLayout(selection: .home)
        let createSelectedLayout = BottomNavigationLayout(selection: .create)

        XCTAssertFalse(homeSelectedLayout.presentation(for: .create).castsShadow)
        XCTAssertTrue(createSelectedLayout.presentation(for: .create).castsShadow)
    }
}
