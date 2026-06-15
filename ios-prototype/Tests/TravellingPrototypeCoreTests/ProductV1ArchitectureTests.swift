import XCTest
@testable import TravellingPrototypeCore

final class ProductV1ArchitectureTests: XCTestCase {
    func testPredictionGuardRequiresRangeConfidenceDisclaimerAndRejectsBannedClaims() {
        let valid = PricePrediction(
            lowCents: 43_800,
            highCents: 52_000,
            buyWindowStart: "2026-06-12",
            buyWindowEnd: "2026-06-15",
            confidence: .medium,
            generatedAt: "2026-06-06T00:00:00Z",
            disclaimer: "价格预测仅供参考，请以官方渠道实际价格为准。"
        )

        XCTAssertEqual(PredictionGuard.validate(valid), .success)

        var missingRange = valid
        missingRange.highCents = nil
        XCTAssertEqual(PredictionGuard.validate(missingRange), .failure(.missingRange))

        var missingDisclaimer = valid
        missingDisclaimer.disclaimer = ""
        XCTAssertEqual(PredictionGuard.validate(missingDisclaimer), .failure(.missingDisclaimer))

        var banned = valid
        banned.disclaimer = "保证最低价，稳赚。"
        XCTAssertEqual(PredictionGuard.validate(banned), .failure(.bannedClaim("稳赚")))
    }

    func testToolRouterWritesPredictionThroughGuardAndRejectsInvalidToolCalls() throws {
        var store = ProductV1DomainStore()
        let watch = DomainWatchItem(
            id: "flight-sha-kix",
            kind: .flight,
            title: "上海 → 大阪",
            targetPriceCents: 45_000,
            currentPriceCents: 43_800,
            providerRef: .init(provider: "fliggy", externalID: "SHA-KIX-20260624"),
            isActive: true
        )
        store.upsertWatchItem(watch)
        var router = ToolRouter(store: store)

        let okJSON = """
        {"name":"writePrediction","arguments":{"watchItemId":"flight-sha-kix","lowCents":43800,"highCents":52000,"buyWindowStart":"2026-06-12","buyWindowEnd":"2026-06-15","confidence":"medium","generatedAt":"2026-06-06T00:00:00Z","disclaimer":"价格预测仅供参考，请以官方渠道实际价格为准。"}}
        """

        XCTAssertEqual(try router.execute(json: okJSON), .success("predictionWritten"))
        XCTAssertEqual(router.store.watchItem(id: "flight-sha-kix")?.prediction?.confidence, .medium)

        let bannedJSON = """
        {"name":"writePrediction","arguments":{"watchItemId":"flight-sha-kix","lowCents":43800,"highCents":52000,"buyWindowStart":"2026-06-12","buyWindowEnd":"2026-06-15","confidence":"high","generatedAt":"2026-06-06T00:00:00Z","disclaimer":"保证最低价。"}}
        """

        XCTAssertEqual(try router.execute(json: bannedJSON), .failure("predictionGuard:bannedClaim(保证最低价)"))
        XCTAssertEqual(router.store.auditEvents.last?.toolName, "writePrediction")
        XCTAssertFalse(router.store.auditEvents.last?.success == true)
    }

    func testMemoryStoreMaintainsBoundedPreferenceFilesAndContextBuilderInjectsFrozenBlock() throws {
        var memory = MemoryStore(preferenceLimit: 80, agentNotesLimit: 120)

        XCTAssertEqual(memory.apply(.add(target: .user, text: "不吃辣")), .success)
        XCTAssertEqual(memory.apply(.add(target: .user, text: "每天步行不超过 2 万步")), .success)
        XCTAssertEqual(memory.apply(.add(target: .user, text: "不吃辣")), .failure("duplicateMemory"))
        XCTAssertTrue(memory.preferenceFile.contains("§ 不吃辣"))

        let builder = ContextBuilder(memory: memory, tokenBudget: 240)
        let prompt = builder.build(skill: .guideCollect, tripTitle: "关西の初夏")

        XCTAssertTrue(prompt.system.contains("<frozen_memory>"))
        XCTAssertTrue(prompt.system.contains("不吃辣"))
        XCTAssertTrue(prompt.system.contains("每天步行不超过 2 万步"))
        XCTAssertLessThanOrEqual(prompt.estimatedTokens, 240)
    }

    func testPlanningEngineCreatesTripGuidesWatchItemsAndTripNowProjection() throws {
        var memory = MemoryStore()
        memory.apply(.add(target: .user, text: "不吃辣"))
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["大阪", "京都"],
            waypoints: ["伏见稻荷大社"],
            styleTags: .init(pace: "慢游", themes: ["历史古迹", "美食探店"], companions: "情侣", budget: "舒适"),
            freeText: "想保留日落时间",
            startDate: "2026-06-24",
            endDate: "2026-06-29",
            memorySnapshot: memory.preferenceFile
        )

        let engine = ProductV1PlanningEngine(pathSolver: PathSolver())
        let output = engine.generateTrip(from: request)

        XCTAssertEqual(output.trip.status, .confirmed)
        XCTAssertEqual(output.trip.days.count, 2)
        XCTAssertTrue(output.trip.days.flatMap(\.stops).contains { $0.place.name == "伏见稻荷大社" })
        XCTAssertTrue(output.guideCards.allSatisfy { $0.trustScore >= 0.7 && $0.isVerified })
        XCTAssertEqual(output.watchItems.map(\.kind), [.flight, .lodging, .ticket])
        XCTAssertEqual(output.tripNowProjection.title, "大阪 · 京都")
        XCTAssertEqual(output.tripNowProjection.days.first?.stops.first?.name, "上海 → 大阪")
    }

    func testSkillRunnerKeepsDeepResearchDeterministicAndQuickAssistBounded() async throws {
        let fake = ScriptedLLMEngine(responses: ["query", "extract", "decide", "quick-1", "quick-2", "quick-3", "quick-4"])
        let runner = SkillRunner(engine: fake)

        let guide = Skill.guideCollect
        let guideOutput = try await runner.run(guide, input: .init(text: "规划关西"))

        XCTAssertEqual(guide.controlFlow, .workflow(["formulateQuery", "extractGuideCards", "breakTies"]))
        XCTAssertEqual(guideOutput.steps, ["formulateQuery", "extractGuideCards", "breakTies"])
        let guidePrompts = await fake.promptCount
        XCTAssertEqual(guidePrompts, 3)

        let quick = Skill.quickAssist(maxSteps: 3)
        let quickOutput = try await runner.run(quick, input: .init(text: "时间不够怎么选"))

        XCTAssertEqual(quick.controlFlow, .boundedReAct(maxSteps: 3))
        XCTAssertEqual(quickOutput.steps.count, 3)
        let totalPrompts = await fake.promptCount
        XCTAssertEqual(totalPrompts, 6)
    }
}
