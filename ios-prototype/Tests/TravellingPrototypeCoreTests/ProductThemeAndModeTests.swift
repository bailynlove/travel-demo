import XCTest
@testable import TravellingPrototypeCore

/// #30 destination-driven themes + #31 quick/deep mode.
final class ProductThemeAndModeTests: XCTestCase {
    func testThemeGeneratorReturnsSevenParsedThemes() async {
        let engine = ScriptedLLMEngine(responses: ["自然风光, 美食探店, 历史古迹, 温泉康养, 夜景, 登山, 摄影出片, 多余的"])

        let themes = await ThemeOptionGenerator().themes(forDestination: "京都", engine: engine)

        XCTAssertEqual(themes.count, 7, "capped at 7")
        XCTAssertEqual(themes.first, "自然风光")
        XCTAssertFalse(themes.contains("推荐"), "推荐 is added by the form, not the model")
    }

    func testThemeGeneratorFallsBackWhenModelEmpty() async {
        let engine = ScriptedLLMEngine(responses: [""])
        let themes = await ThemeOptionGenerator().themes(forDestination: "京都", engine: engine)
        XCTAssertEqual(themes.count, 7, "non-empty fallback set")
    }

    func testThemeGeneratorFiltersModelThemesLongerThanSixCharacters() async {
        let engine = ScriptedLLMEngine(responses: ["京都雨夜古寺巡礼, 美食探店, 超级适合全家旅行, 夜景, 摄影出片"])

        let themes = await ThemeOptionGenerator().themes(forDestination: "京都", engine: engine)

        XCTAssertEqual(themes.count, 7, "invalid long themes are backfilled")
        XCTAssertFalse(themes.contains("京都雨夜古寺巡礼"))
        XCTAssertFalse(themes.contains("超级适合全家旅行"))
        XCTAssertTrue(themes.allSatisfy { $0.count <= 6 })
    }

    func testThemeGeneratorUsesTripSemanticsAndFiltersWeakOrDuplicateTags() async {
        let engine = ScriptedLLMEngine(responses: ["推荐, 适合旅行, 京都古寺巡礼, 美食探店, 京都古寺巡礼, 鸭川夜散步"])
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["京都"],
            waypoints: [],
            styleTags: .init(pace: "适中", pacePercent: 58, themes: [], companions: "朋友", budget: "舒适"),
            freeText: "想多逛寺庙和夜间散步",
            startDate: "2026-06-24",
            endDate: "2026-06-27",
            memorySnapshot: ""
        )

        let themes = await ThemeOptionGenerator().themes(
            for: request,
            transport: "轨道",
            stay: "民宿",
            engine: engine
        )
        let prompt = await engine.prompts.first?.system

        XCTAssertNotNil(prompt)
        XCTAssertTrue(prompt?.contains("目的地「京都」") == true)
        XCTAssertTrue(prompt?.contains("同行方式：朋友") == true)
        XCTAssertTrue(prompt?.contains("交通偏好：轨道") == true)
        XCTAssertTrue(prompt?.contains("住宿偏好：民宿") == true)
        XCTAssertTrue(prompt?.contains("节奏强度 58%") == true)
        XCTAssertFalse(themes.contains("推荐"))
        XCTAssertFalse(themes.contains("适合旅行"))
        XCTAssertEqual(themes.filter { $0 == "京都古寺巡礼" }.count, 1, "deduplicated")
        XCTAssertEqual(themes.count, 7, "filled back up to a usable multi-select set")
    }

    func testPlanningModeMapsToThinkMode() {
        XCTAssertEqual(PlanningMode.deep.thinkMode, .thinking)
        XCTAssertEqual(PlanningMode.quick.thinkMode, .nonThinking)
    }

    /// #109 — generated plans enter the user-facing assistant through 快速模式 by
    /// default, while 深度搜索 remains available to code/tests but hidden from UI.
    func testFastModeIsDefaultAndDeepSearchSwitcherIsHidden() {
        let presentation = PlanningModePresentation.fastDefault

        XCTAssertEqual(presentation.defaultMode, .quick)
        XCTAssertEqual(presentation.visibleModes, [.quick])
        XCTAssertFalse(presentation.showsModeSwitcher)
        XCTAssertTrue(PlanningMode.allCases.contains(.deep), "deep mode remains available for tests/future code")
    }

    func testQuickModeUsesFewerModelCallsThanDeep() async {
        let deep = ScriptedLLMEngine(responses: Array(repeating: "x", count: 6))
        _ = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: deep, mode: .deep)
        let deepCalls = await deep.promptCount

        let quick = ScriptedLLMEngine(responses: Array(repeating: "x", count: 6))
        _ = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: quick, mode: .quick)
        let quickCalls = await quick.promptCount

        XCTAssertEqual(deepCalls, 3, "deep runs the 3-node workflow")
        XCTAssertLessThan(quickCalls, deepCalls, "quick mode is lighter")
    }

    func testPlannerPromptCarriesPacePercentSemantics() async {
        let engine = ScriptedLLMEngine(responses: ["x"])
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["京都"],
            waypoints: [],
            styleTags: .init(pace: "特种兵", pacePercent: 73, themes: ["历史古迹"], companions: "朋友", budget: "舒适"),
            freeText: "想要更紧凑一点",
            startDate: "2026-06-24",
            endDate: "2026-06-26",
            memorySnapshot: ""
        )

        _ = await DeepResearchPlanner().plan(request: request, engine: engine, mode: .quick)
        let prompt = await engine.prompts.first?.system

        XCTAssertNotNil(prompt)
        XCTAssertTrue(prompt?.contains("节奏强度 73%") == true)
        XCTAssertTrue(prompt?.contains("越接近100%越偏特种兵") == true)
        XCTAssertTrue(prompt?.contains("越接近0%越偏休闲慢游") == true)
    }
}
