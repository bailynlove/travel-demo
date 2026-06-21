import XCTest
@testable import TravellingPrototypeCore

/// #25 — 生成行程 runs the guide-collect deep-research workflow through the engine
/// (ADR-0004: Swift-owned workflow, model at nodes) and persists via the store.
final class ProductDeepResearchTests: XCTestCase {
    /// #25 — the planner runs the 3-node guide-collect workflow through the engine.
    /// #101 — prose with no album is now a parse failure (no template fallback).
    func testPlannerRunsWorkflowThroughEngineAndSurfacesParseFailureForProse() async {
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "清晨先去清水寺，错峰且出片"])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        if case .parseFailure(_, let reason, _) = outcome {
            XCTAssertEqual(reason, .noAlbumFence)
        } else {
            XCTFail("prose without an album must be a parse failure, not a template trip")
        }
        let prompts = await engine.promptCount
        XCTAssertEqual(prompts, 3, "guide-collect workflow has 3 nodes")
    }

    @MainActor
    func testProductStoreGeneratesThroughEngineAndPersists() async throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let reply = "```json\n\(albumJSON(title: "大阪 · 京都", city: "大阪"))\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", reply])

        let projection = await store.generate(from: ProductStore.defaultRequest, using: engine)

        XCTAssertEqual(projection.title, "大阪 · 京都")
        XCTAssertEqual(store.trips.count, 1)
        let prompts = await engine.promptCount
        XCTAssertGreaterThan(prompts, 0, "the model was consulted during generation")
    }

    @MainActor
    func testProductStoreDoesNotPersistOnParseFailure() async throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let engine = ScriptedLLMEngine(responses: ["q", "e", "端侧研究：京都东山线，但没给专辑。"])

        _ = await store.generate(from: ProductStore.defaultRequest, using: engine)

        XCTAssertEqual(store.trips.count, 0, "a parse failure must not persist a template trip")
    }

    // MARK: #102 — the planning path asks the model for a structured album

    /// #102 — the final workflow node must instruct the model to emit a fenced
    /// `json` album, otherwise a real engine returns prose and nothing is saved
    /// (the #92 regression).
    func testPlanningFinalNodeRequestsStructuredAlbumJSONOutput() async {
        let reply = "```json\n\(albumJSON(title: "大阪 · 京都", city: "大阪"))\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", reply])

        _ = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        let prompts = await engine.prompts
        XCTAssertEqual(prompts.count, 3, "guide-collect workflow has 3 nodes")
        let finalPrompt = prompts.last!
        XCTAssertTrue(finalPrompt.system.contains("```json"), "the final node must instruct the model to emit a fenced json album")
        XCTAssertTrue(finalPrompt.system.contains("专辑"), "the final node must name the structured album output")
    }

    /// #102 — the quick planning path also requests a structured album.
    func testQuickPlanningPathRequestsStructuredAlbumJSONOutput() async {
        let reply = "```json\n\(albumJSON(title: "大阪 · 京都", city: "大阪"))\n```"
        let engine = ScriptedLLMEngine(responses: [reply])

        _ = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine, mode: .quick)

        let prompts = await engine.prompts
        XCTAssertEqual(prompts.count, 1)
        XCTAssertTrue(prompts[0].system.contains("```json"))
        XCTAssertTrue(prompts[0].system.contains("专辑"))
    }

    /// #102 — explainable degradation: when the model returns a valid album whose
    /// stops are missing optional fields (no time / duration), the turn still
    /// succeeds and the gaps are filled with explainable defaults rather than
    /// failing or substituting the whole template.
    func testAlbumWithMissingOptionalStopFieldsDegradesExplainably() async throws {
        let thinAlbum = """
        {
          "title": "金泽慢旅",
          "destinations": ["金泽"],
          "dayCount": 1,
          "cover": { "title": "金泽慢旅", "subtitle": "金泽 1 天", "themeColorToken": "kansaiEarlySummerCover" },
          "keySuggestions": [],
          "trip": {
            "title": "金泽慢旅", "subtitle": "金泽 1 天", "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": [
              { "id": 0, "city": "金泽", "theme": "抵达", "tone": "terra",
                "stops": [ { "id": "stop-a", "kind": "景点", "name": "兼六园", "tone": "terra" } ] }
            ]
          }
        }
        """
        let reply = "研究：金泽一日。\n```json\n\(thinAlbum)\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", reply])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .success(let output, _) = outcome else {
            return XCTFail("a valid album with missing optional fields must degrade, not fail")
        }
        XCTAssertEqual(output.trip.title, "金泽慢旅")
        let stop = try XCTUnwrap(output.trip.days.first?.stops.first)
        XCTAssertEqual(stop.place.name, "兼六园", "the model's stop is kept")
        XCTAssertFalse(stop.plannedStart.isEmpty, "missing time is filled with an explainable default")
        XCTAssertGreaterThan(stop.plannedDurationMin, 0, "missing duration is filled with an explainable default")
    }

    /// #102 — degradation stays explainable: the model's title/city/win content is
    /// preserved; only gaps are filled. Different thin albums still produce
    /// different outputs (satisfies #92).
    func testDifferentThinAlbumsProduceDifferentOutputs() async {
        func thinAlbum(title: String, city: String, stopName: String) -> String {
            """
            {
              "title": "\(title)", "destinations": ["\(city)"], "dayCount": 1,
              "cover": { "title": "\(title)", "subtitle": "\(city) 1 天", "themeColorToken": "kansaiEarlySummerCover" },
              "keySuggestions": [],
              "trip": { "title": "\(title)", "subtitle": "\(city) 1 天", "todayIndex": 0,
                "albumThemeColorToken": "kansaiEarlySummerCover",
                "days": [ { "id": 0, "city": "\(city)", "theme": "抵达", "tone": "terra",
                  "stops": [ { "id": "stop-a", "kind": "景点", "name": "\(stopName)", "tone": "terra" } ] } ] }
            }
            """
        }
        let a = await DeepResearchPlanner().plan(
            request: ProductStore.defaultRequest,
            engine: ScriptedLLMEngine(responses: ["q", "e", "```json\n\(thinAlbum(title: "金泽慢旅", city: "金泽", stopName: "兼六园"))\n```"])
        )
        let b = await DeepResearchPlanner().plan(
            request: ProductStore.defaultRequest,
            engine: ScriptedLLMEngine(responses: ["q", "e", "```json\n\(thinAlbum(title: "高野山静修", city: "高野山", stopName: "金刚峰寺"))\n```"])
        )

        guard case .success(let outA, _) = a, case .success(let outB, _) = b else {
            return XCTFail("both thin albums must degrade to success")
        }
        XCTAssertNotEqual(outA.trip.title, outB.trip.title)
        XCTAssertNotEqual(outA.trip.days.first?.stops.first?.place.name, outB.trip.days.first?.stops.first?.place.name)
    }

    /// #100 — the planning path lifts the model output token ceiling ~10x so the
    /// multi-day album JSON isn't truncated. Every prompt the deep-research planner
    /// emits must carry the enlarged budget.
    func testPlanningPromptsCarryEnlargedOutputTokenBudget() async {
        let engine = ScriptedLLMEngine(responses: ["q", "e", "端侧研究：清晨清水寺"])
        _ = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        let prompts = await engine.prompts
        XCTAssertFalse(prompts.isEmpty)
        XCTAssertEqual(PlanningTokenBudget.deepOutputLimit / PlanningTokenBudget.baseOutputLimit, 10, "10x of the default ceiling")
        XCTAssertTrue(prompts.allSatisfy { $0.maxOutputTokens == PlanningTokenBudget.deepOutputLimit },
                      "planning prompts must request the enlarged output budget")
    }

    /// #149/#151 — the fast-planning album ceiling leaves enough room for a
    /// complete slimmed multi-day album so it isn't truncated on-device. The real
    /// device truncated a 2-day album at 8192, so the floor must exceed that
    /// substantially.
    func testFastAlbumOutputLimitFitsCompleteAlbum() {
        let twoDay = PlanningTokenBudget.fastAlbumOutputLimit(dayCount: 2)
        XCTAssertGreaterThan(twoDay, 16384, "2-day album floor must exceed the 16384 truncation point seen on device")
        // Scales with trip length.
        XCTAssertGreaterThan(PlanningTokenBudget.fastAlbumOutputLimit(dayCount: 10), twoDay)
    }

    /// #100 — the enlarged budget is reserved for the planning path. Quick assist
    /// and other non-planning turns keep the default (nil) ceiling so they don't
    /// accidentally allow long outputs.
    func testQuickAssistPromptsDoNotCarryPlanningOutputBudget() async {
        let engine = ScriptedLLMEngine(responses: ["快速回复"])
        _ = await QuickAssistConversation().reply(to: "在吗", engine: engine)

        let prompts = await engine.prompts
        XCTAssertFalse(prompts.isEmpty)
        XCTAssertTrue(prompts.allSatisfy { $0.maxOutputTokens == nil },
                      "quick-assist must not inherit the planning output budget")
    }

    // MARK: #101 — no silent template fallback when the model album fails to parse

    private func albumJSON(title: String, city: String) -> String {
        """
        {
          "title": "\(title)",
          "destinations": ["\(city)"],
          "dayCount": 1,
          "cover": { "title": "\(title)", "subtitle": "\(city) 1 天", "themeColorToken": "kansaiEarlySummerCover" },
          "keySuggestions": ["清晨错峰"],
          "trip": {
            "title": "\(title)", "subtitle": "\(city) 1 天", "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": [
              { "id": 0, "city": "\(city)", "theme": "抵达", "tone": "terra",
                "stops": [ { "id": "stop-a", "time": "09:00", "kind": "景点", "name": "\(city)主景", "duration": "90m", "tone": "terra", "meta": "错峰", "isWatched": false, "isVerified": true } ] }
            ]
          }
        }
        """
    }

    /// #101 — a complete, valid model album is the only thing that produces a
    /// success outcome, and the saved output is fully model-driven.
    func testValidModelAlbumYieldsSuccessOutcome() async {
        let reply = "研究：清晨错峰。\n```json\n\(albumJSON(title: "金泽慢旅", city: "金泽"))\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", reply])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .success(let output, _) = outcome else {
            return XCTFail("a valid model album must produce a success outcome")
        }
        XCTAssertEqual(output.trip.title, "金泽慢旅")
        XCTAssertEqual(output.trip.days.count, 1)
        XCTAssertEqual(output.guideCards.first?.placeID, "stop-a", "guide cards come from the model album, not the fixed template")
    }

    /// #101 — truncated album JSON must NOT fall back to the deterministic
    /// template trip. It surfaces a parse failure carrying the model's raw text.
    func testTruncatedAlbumJSONYieldsParseFailureInsteadOfTemplateFallback() async {
        let truncated = "研究：清晨清水寺。\n```json\n{\"title\":\"关西\",\"destinations\":[\"大阪\"\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", truncated])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(let raw, let reason, _) = outcome else {
            return XCTFail("truncated album JSON must not fall back to the template trip")
        }
        XCTAssertEqual(reason, .truncatedJSON)
        XCTAssertTrue(raw.contains("清水寺"), "the model's raw text is retained for the conversation")
    }

    /// #101 — an album fence that never closes is a parse failure, not a save.
    func testIncompleteAlbumFenceYieldsParseFailure() async {
        let unclosed = "研究内容。\n```json\n{\"title\":\"关西\",\"destinations\":[\"大阪\"]}"
        let engine = ScriptedLLMEngine(responses: ["q", "e", unclosed])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason, _) = outcome else {
            return XCTFail("an unclosed album fence must not fall back to the template trip")
        }
        XCTAssertEqual(reason, .incompleteFence)
    }

    /// #101 — prose with no album at all is a parse failure, not a save.
    func testProseWithoutAlbumYieldsParseFailure() async {
        let engine = ScriptedLLMEngine(responses: ["q", "e", "端侧研究：清晨先去清水寺，午后伏见稻荷。"])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason, _) = outcome else {
            return XCTFail("prose without an album must not fall back to the template trip")
        }
        XCTAssertEqual(reason, .noAlbumFence)
    }

    /// #101 — an album that parses but lacks the key fields (empty trip) is a
    /// parse failure, not a save.
    func testAlbumMissingKeyFieldsYieldsParseFailure() async {
        let empty = "```json\n{\"title\":\"空\",\"destinations\":[],\"dayCount\":0,\"cover\":{\"title\":\"空\",\"subtitle\":\"\",\"themeColorToken\":\"kansaiEarlySummerCover\"},\"keySuggestions\":[],\"trip\":{\"title\":\"空\",\"subtitle\":\"\",\"todayIndex\":0,\"albumThemeColorToken\":\"kansaiEarlySummerCover\",\"days\":[]}}\n```"
        let engine = ScriptedLLMEngine(responses: ["q", "e", empty])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason, _) = outcome else {
            return XCTFail("an album with no days must not fall back to the template trip")
        }
        XCTAssertEqual(reason, .incompleteAlbum)
    }

    /// Device regression — a complete fenced JSON blob can still be low-quality
    /// if the model fills core album fields with empty placeholders. That must
    /// fail validation instead of saving a Trip full of blank Place / Stop data.
    func testAlbumWithBlankCoreContentYieldsParseFailure() async {
        let blank = """
        ```json
        {
          "title": "上海 · 杭州 2 日",
          "destinations": ["杭州"],
          "dayCount": 2,
          "cover": { "title": "", "subtitle": "", "themeColorToken": "kansaiEarlySummerCover" },
          "trip": {
            "title": "",
            "subtitle": "",
            "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": [
              { "id": 0, "city": "", "theme": "", "tone": "terra",
                "stops": [ { "id": "", "time": "09:00", "kind": "景点", "name": "", "duration": "60m", "tone": "terra" } ] }
            ]
          }
        }
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["q", "e", blank])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason, _) = outcome else {
            return XCTFail("blank core album fields must not save a low-quality Trip")
        }
        XCTAssertEqual(reason, .incompleteAlbum)
    }

    /// Device regression — null placeholders are valid JSON but invalid album
    /// content. They should be reported as an unusable album, not as truncation.
    func testAlbumWithNullCoreContentYieldsIncompleteAlbumFailure() async {
        let nulls = """
        ```json
        {
          "title": "上海 · 杭州 2 日",
          "destinations": ["杭州"],
          "dayCount": 2,
          "cover": { "title": null, "subtitle": null, "themeColorToken": "kansaiEarlySummerCover" },
          "trip": {
            "title": "上海 · 杭州 2 日",
            "subtitle": "杭州 2 天",
            "todayIndex": 0,
            "albumThemeColorToken": "kansaiEarlySummerCover",
            "days": []
          }
        }
        ```
        """
        let engine = ScriptedLLMEngine(responses: ["q", "e", nulls])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason, _) = outcome else {
            return XCTFail("null placeholders must not save a low-quality Trip")
        }
        XCTAssertEqual(reason, .incompleteAlbum)
    }

    /// #92 regression / #101 — different valid model albums produce different
    /// saved content; the output is driven by the model, not a fixed template.
    func testDifferentModelAlbumsProduceDifferentOutputs() async {
        let a = await DeepResearchPlanner().plan(
            request: ProductStore.defaultRequest,
            engine: ScriptedLLMEngine(responses: ["q", "e", "```json\n\(albumJSON(title: "金泽慢旅", city: "金泽"))\n```"])
        )
        let b = await DeepResearchPlanner().plan(
            request: ProductStore.defaultRequest,
            engine: ScriptedLLMEngine(responses: ["q", "e", "```json\n\(albumJSON(title: "高野山静修", city: "高野山"))\n```"])
        )

        guard case .success(let outA, _) = a, case .success(let outB, _) = b else {
            return XCTFail("both valid albums must succeed")
        }
        XCTAssertNotEqual(outA.trip.title, outB.trip.title)
        XCTAssertNotEqual(outA.trip.destinations, outB.trip.destinations)
    }
}
