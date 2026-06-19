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

        if case .parseFailure(_, let reason) = outcome {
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

        guard case .success(let output) = outcome else {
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

        guard case .parseFailure(let raw, let reason) = outcome else {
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

        guard case .parseFailure(_, let reason) = outcome else {
            return XCTFail("an unclosed album fence must not fall back to the template trip")
        }
        XCTAssertEqual(reason, .incompleteFence)
    }

    /// #101 — prose with no album at all is a parse failure, not a save.
    func testProseWithoutAlbumYieldsParseFailure() async {
        let engine = ScriptedLLMEngine(responses: ["q", "e", "端侧研究：清晨先去清水寺，午后伏见稻荷。"])

        let outcome = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        guard case .parseFailure(_, let reason) = outcome else {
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

        guard case .parseFailure(_, let reason) = outcome else {
            return XCTFail("an album with no days must not fall back to the template trip")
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

        guard case .success(let outA) = a, case .success(let outB) = b else {
            return XCTFail("both valid albums must succeed")
        }
        XCTAssertNotEqual(outA.trip.title, outB.trip.title)
        XCTAssertNotEqual(outA.trip.destinations, outB.trip.destinations)
    }
}
