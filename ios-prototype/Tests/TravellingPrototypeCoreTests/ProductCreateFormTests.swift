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

    func testRecommendedThemeIsMutuallyExclusiveWithSpecificThemes() {
        var form = CreatePlanningForm(catalog: catalog)

        form.toggleTheme("美食探店")
        form.toggleTheme("历史古迹")

        XCTAssertFalse(form.isThemeSelected("推荐"))
        XCTAssertEqual(form.selectedThemes, ["美食探店", "历史古迹"])
        XCTAssertFalse(form.planningRequest().styleTags.themes.contains("推荐"))

        form.toggleTheme("推荐")

        XCTAssertEqual(form.selectedThemes, ["推荐"])
        XCTAssertEqual(form.planningRequest().styleTags.themes, ["推荐"])
    }

    func testSelectionsDriveThePlanningRequest() {
        var form = CreatePlanningForm(catalog: catalog)

        form.toggleTheme("美食探店")          // specific themes replace 推荐
        form.selectTransport("飞机")          // single
        form.selectStay("民宿")               // single

        let request = form.planningRequest()
        XCTAssertTrue(request.styleTags.themes.contains("美食探店"))
        XCTAssertFalse(request.styleTags.themes.contains("推荐"))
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

    func testThemeOptionRefreshStateReloadsWhenDestinationChanges() {
        var form = CreatePlanningForm(catalog: catalog)
        var refresh = CreateThemeOptionsRefreshState()

        XCTAssertTrue(refresh.beginLoadingIfNeeded(for: form))
        XCTAssertFalse(refresh.beginLoadingIfNeeded(for: form))

        form.selectLocation("奈良", for: .destination)

        XCTAssertTrue(refresh.beginLoadingIfNeeded(for: form))
        XCTAssertFalse(refresh.beginLoadingIfNeeded(for: form))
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

    // MARK: #98 — date range picker replaces the trip-duration stepper

    /// #98 — the form no longer takes 旅行时长 as a primary input; the day count is
    /// derived from the catalog's start/end dates (2026-06-24 → 2026-06-29 = 6 天).
    func testTripDayCountIsDerivedFromCatalogDateRange() {
        let form = CreatePlanningForm(catalog: catalog)

        XCTAssertEqual(form.startDate, "2026-06-24")
        XCTAssertEqual(form.endDate, "2026-06-29")
        XCTAssertEqual(form.tripDayCount, 6, "day count is derived from the date range, not a stepper")
        XCTAssertEqual(form.planningRequest().tripDayCount, 6)
    }

    /// #98 — selecting a date range updates both dates and the derived day count.
    func testSetDateRangeUpdatesDatesAndDerivedDayCount() {
        var form = CreatePlanningForm(catalog: catalog)

        form.setDateRange(start: "2026-07-01", end: "2026-07-04")

        XCTAssertEqual(form.startDate, "2026-07-01")
        XCTAssertEqual(form.endDate, "2026-07-04")
        XCTAssertEqual(form.tripDayCount, 4)
        XCTAssertEqual(form.planningRequest().tripDayCount, 4)
    }

    /// #98 — a return date earlier than the departure date is rejected; the range
    /// collapses to a single day instead of producing a negative/zero count.
    func testSetDateRangeRejectsEndDateEarlierThanStartDate() {
        var form = CreatePlanningForm(catalog: catalog)

        form.setDateRange(start: "2026-07-05", end: "2026-07-01")

        XCTAssertEqual(form.tripDayCount, 1, "end before start collapses to a 1-day range")
        XCTAssertFalse(form.endDate < form.startDate, "endDate is never earlier than startDate")
    }

    /// #98 — the request, prompt, and generated album all use the selected dates
    /// and the derived day count.
    func testPlanningRequestCarriesSelectedDatesAndDerivedDayCount() {
        var form = CreatePlanningForm(catalog: catalog)

        form.setDateRange(start: "2026-08-10", end: "2026-08-13")

        let request = form.planningRequest()
        XCTAssertEqual(request.startDate, "2026-08-10")
        XCTAssertEqual(request.endDate, "2026-08-13")
        XCTAssertEqual(request.tripDayCount, 4)
    }

    /// The create form's default destination is 北京 (not 大阪/京都).
    func testDefaultDestinationIsBeijing() {
        let form = CreatePlanningForm(catalog: catalog)

        XCTAssertEqual(form.destinations, ["北京"], "create form defaults to 北京")
        XCTAssertEqual(form.planningRequest().destinations, ["北京"])
        XCTAssertEqual(form.destinationRouteText, "北京")
    }

    func testLocationPickerShellUpdatesRouteFieldsAndPlanningRequest() {
        var form = CreatePlanningForm(catalog: catalog)

        let originPicker = form.locationPickerPresentation(for: .origin)
        XCTAssertEqual(originPicker.title, "选择出发地")
        XCTAssertEqual(originPicker.sheetHeightFraction, 0.85, accuracy: 0.001)

        form.selectLocation("杭州", for: .origin)
        XCTAssertEqual(form.originRouteText, "杭州")
        XCTAssertEqual(form.planningRequest().origin, "杭州")

        let destinationPicker = form.locationPickerPresentation(for: .destination)
        XCTAssertEqual(destinationPicker.title, "选择目的地")
        XCTAssertEqual(destinationPicker.sheetHeightFraction, 0.85, accuracy: 0.001)

        form.selectLocation("奈良", for: .destination)
        XCTAssertEqual(form.destinationRouteText, "奈良")
        XCTAssertEqual(form.planningRequest().destinations, ["奈良"])
    }

    func testOriginPickerSupportsCurrentLocationAndHotLocationsByScope() {
        var form = CreatePlanningForm(catalog: catalog)
        let picker = form.locationPickerPresentation(for: .origin)

        XCTAssertTrue(picker.showsCurrentLocation)
        XCTAssertEqual(form.currentLocationCandidate(for: .origin), "上海")

        form.selectCurrentLocation(for: .origin)
        XCTAssertEqual(form.originRouteText, "上海（当前定位）")
        XCTAssertEqual(form.planningRequest().origin, "上海")

        let domesticHot = form.hotLocationCandidates(for: .origin, scope: .domestic)
        XCTAssertEqual(domesticHot.count, 10)
        XCTAssertTrue(domesticHot.contains("杭州"))

        let internationalHot = form.hotLocationCandidates(for: .origin, scope: .international)
        XCTAssertEqual(internationalHot.count, 10)
        XCTAssertTrue(internationalHot.contains("东京"))

        form.selectLocation("杭州", for: .origin)
        XCTAssertEqual(form.originRouteText, "杭州")
        XCTAssertEqual(form.planningRequest().origin, "杭州")
    }

    func testDestinationPickerSupportsHotLocationsWithoutCurrentLocation() {
        var form = CreatePlanningForm(catalog: catalog)
        let picker = form.locationPickerPresentation(for: .destination)

        XCTAssertFalse(picker.showsCurrentLocation)
        XCTAssertNil(form.currentLocationCandidate(for: .destination))

        let domesticHot = form.hotLocationCandidates(for: .destination, scope: .domestic)
        XCTAssertEqual(domesticHot.count, 10)
        XCTAssertTrue(domesticHot.contains("三亚"))

        let internationalHot = form.hotLocationCandidates(for: .destination, scope: .international)
        XCTAssertEqual(internationalHot.count, 10)
        XCTAssertTrue(internationalHot.contains("伦敦"))

        form.selectLocation("三亚", for: .destination)
        XCTAssertEqual(form.destinationRouteText, "三亚")
        XCTAssertEqual(form.planningRequest().destinations, ["三亚"])
    }

    func testPinyinLocationGroupsSelectOriginAndDestinationByScope() {
        var form = CreatePlanningForm(catalog: catalog)

        let domesticGroups = form.pinyinLocationGroups(for: .origin, scope: .domestic)
        XCTAssertTrue(domesticGroups.contains { $0.letter == "H" && $0.cities.contains("杭州") })

        form.selectLocation("苏州", for: .origin)
        XCTAssertEqual(form.originRouteText, "苏州")
        XCTAssertEqual(form.planningRequest().origin, "苏州")

        let internationalGroups = form.pinyinLocationGroups(for: .destination, scope: .international)
        XCTAssertTrue(internationalGroups.contains { $0.letter == "L" && $0.cities.contains("伦敦") })

        form.selectLocation("伦敦", for: .destination)
        XCTAssertEqual(form.destinationRouteText, "伦敦")
        XCTAssertEqual(form.planningRequest().destinations, ["伦敦"])
    }

    func testLocationPickerContentUsesOneScopeForHotAndPinyinSections() {
        let form = CreatePlanningForm(catalog: catalog)

        let domesticContent = form.locationPickerContent(for: .destination, scope: .domestic)
        XCTAssertEqual(domesticContent.scope, .domestic)
        XCTAssertTrue(domesticContent.hotLocations.contains("杭州"))
        XCTAssertTrue(domesticContent.pinyinGroups.flatMap(\.cities).contains("杭州"))
        XCTAssertFalse(domesticContent.hotLocations.contains("东京"))

        let internationalContent = form.locationPickerContent(for: .destination, scope: .international)
        XCTAssertEqual(internationalContent.scope, .international)
        XCTAssertTrue(internationalContent.hotLocations.contains("东京"))
        XCTAssertTrue(internationalContent.pinyinGroups.flatMap(\.cities).contains("东京"))
        XCTAssertFalse(internationalContent.hotLocations.contains("杭州"))
    }

    func testPinyinCityCatalogExpandsBeyondHotLocationsAndLimitsInternationalCoverage() {
        let form = CreatePlanningForm(catalog: catalog)

        let domesticCities = form.allLocationNames(scope: .domestic)
        XCTAssertGreaterThan(domesticCities.count, form.hotLocationCandidates(for: .origin, scope: .domestic).count)
        for city in ["哈尔滨", "乌鲁木齐", "桂林", "昆明"] {
            XCTAssertTrue(domesticCities.contains(city), "Missing domestic city: \(city)")
        }

        let internationalCities = form.allLocationNames(scope: .international)
        XCTAssertGreaterThan(internationalCities.count, form.hotLocationCandidates(for: .origin, scope: .international).count)
        for city in ["东京", "首尔", "曼谷", "新加坡", "吉隆坡", "纽约", "伦敦"] {
            XCTAssertTrue(internationalCities.contains(city), "Missing international city: \(city)")
        }
        XCTAssertFalse(internationalCities.contains("巴黎"))
        XCTAssertFalse(internationalCities.contains("悉尼"))
    }

    func testLocationSearchUsesCurrentScopeAndSelectionRules() {
        var form = CreatePlanningForm(catalog: catalog)

        let domesticResults = form.searchLocationNames("州", scope: .domestic)
        XCTAssertTrue(domesticResults.contains("杭州"))
        XCTAssertTrue(domesticResults.contains("苏州"))
        XCTAssertFalse(domesticResults.contains("伦敦"))

        form.selectLocation(domesticResults.first { $0 == "苏州" }!, for: .origin)
        XCTAssertEqual(form.originRouteText, "苏州")

        let internationalResults = form.searchLocationNames("伦", scope: .international)
        XCTAssertEqual(internationalResults, ["伦敦"])

        form.selectLocation(internationalResults[0], for: .destination)
        XCTAssertEqual(form.destinationRouteText, "伦敦")
        XCTAssertEqual(form.planningRequest().destinations, ["伦敦"])

        XCTAssertTrue(form.searchLocationNames("   ", scope: .domestic).isEmpty)
    }
}
