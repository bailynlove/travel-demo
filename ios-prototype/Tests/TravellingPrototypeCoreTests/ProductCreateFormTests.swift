import XCTest
@testable import TravellingPrototypeCore

/// #27 — interactive 新建行程 form state. 推荐 is first in each group and the
/// default selection; live selections build the PlanningRequest.
final class ProductCreateFormTests: XCTestCase {
    private var catalog: CreateFlowCatalog { ProductDataStore.bundled.createCatalog }

    func testDefaultsPinRecommendedFirstAndSelected() {
        let form = CreatePlanningForm(catalog: catalog)

        XCTAssertEqual(form.themeOptions.first, "推荐")
        XCTAssertEqual(form.transportOptions.first, "推荐")
        XCTAssertEqual(form.stayOptions.first, "推荐")

        XCTAssertEqual(form.selectedThemes, ["推荐"])
        XCTAssertEqual(form.selectedTransport, "推荐")
        XCTAssertEqual(form.selectedStay, "推荐")
    }

    func testSelectionsDriveThePlanningRequest() {
        var form = CreatePlanningForm(catalog: catalog)

        form.toggleTheme("美食探店")          // multi: add alongside 推荐
        form.selectTransport("飞机")          // single
        form.selectStay("民宿")               // single

        let request = form.planningRequest()
        XCTAssertTrue(request.styleTags.themes.contains("美食探店"))
        XCTAssertTrue(request.styleTags.themes.contains("推荐"))
        XCTAssertEqual(form.selectedTransport, "飞机")
        XCTAssertEqual(form.selectedStay, "民宿")

        form.toggleTheme("美食探店")          // remove
        XCTAssertFalse(form.planningRequest().styleTags.themes.contains("美食探店"))
    }

    func testRemovingLastThemeFallsBackToRecommended() {
        var form = CreatePlanningForm(catalog: catalog)
        form.toggleTheme("推荐")              // removing the only selection
        XCTAssertTrue(form.selectedThemes.isEmpty, "推荐 can be fully cleared")
        XCTAssertTrue(form.planningRequest().styleTags.themes.isEmpty)
    }

    func testSetThemeOptionsKeepsRecommendedFirstAndSelected() {
        var form = CreatePlanningForm(catalog: catalog)
        form.setThemeOptions(["温泉", "登山", "夜景"])
        XCTAssertEqual(form.themeOptions.first, "推荐")
        XCTAssertEqual(form.themeOptions.count, 4)        // 推荐 + 3
        XCTAssertEqual(form.selectedThemes, ["推荐"])
    }

    func testPaceSelectionUpdatesRequest() {
        var form = CreatePlanningForm(catalog: catalog)

        form.setPaceIndex(0)
        XCTAssertEqual(form.pace, "休闲")
        XCTAssertEqual(form.paceIndex, 0)
        XCTAssertEqual(form.pacePercent, 0)

        form.setPaceProgress(0.73)
        let request = form.planningRequest()
        XCTAssertEqual(form.pacePercent, 73)
        XCTAssertEqual(form.pace, "特种兵")
        XCTAssertEqual(request.styleTags.pacePercent, 73)
        XCTAssertEqual(request.styleTags.pace, "特种兵")
    }
}
