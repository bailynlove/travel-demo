import XCTest
@testable import TravellingPrototypeCore

/// #25 — 生成行程 runs the guide-collect deep-research workflow through the engine
/// (ADR-0004: Swift-owned workflow, model at nodes) and persists via the store.
final class ProductDeepResearchTests: XCTestCase {
    func testPlannerRunsWorkflowThroughEngineAndFoldsResearchIntoGuides() async {
        let engine = ScriptedLLMEngine(responses: ["query", "extract", "清晨先去清水寺，错峰且出片"])

        let output = await DeepResearchPlanner().plan(request: ProductStore.defaultRequest, engine: engine)

        XCTAssertEqual(output.trip.destinations, ["大阪", "京都"])
        XCTAssertEqual(output.guideCards.first?.tips, "清晨先去清水寺，错峰且出片", "engine research folds into guides")
        let prompts = await engine.promptCount
        XCTAssertEqual(prompts, 3, "guide-collect workflow has 3 nodes")
    }

    @MainActor
    func testProductStoreGeneratesThroughEngineAndPersists() async throws {
        let store = ProductStore(repository: try SwiftDataTripRepository(inMemory: true), seedOnEmpty: false)
        let engine = ScriptedLLMEngine(responses: ["q", "e", "端侧研究：京都东山线"])

        let projection = await store.generate(from: ProductStore.defaultRequest, using: engine)

        XCTAssertEqual(projection.title, "大阪 · 京都")
        XCTAssertEqual(store.trips.count, 1)
        let prompts = await engine.promptCount
        XCTAssertGreaterThan(prompts, 0, "the model was consulted during generation")
    }
}
