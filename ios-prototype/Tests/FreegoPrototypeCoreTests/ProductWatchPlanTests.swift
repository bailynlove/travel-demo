import XCTest
@testable import FreegoPrototypeCore

final class ProductWatchPlanTests: XCTestCase {
    func testTripGenerationDoesNotEnableWatchUntilUserExplicitlyStartsWatchPlan() {
        let output = samplePlanningOutput()

        XCTAssertEqual(output.trip.status, .confirmed)
        XCTAssertTrue(output.watchItems.isEmpty, "Trip planning can finish without enabling Watch")

        let draft = WatchPlanBuilder().enableWatch(
            for: output.trip,
            categories: [.transportation, .lodging]
        )

        XCTAssertEqual(draft.setupStatus.tripID, output.trip.id)
        XCTAssertEqual(draft.setupStatus.stage, .draftReady)
        XCTAssertEqual(output.trip.status, .confirmed, "WatchSetupStatus stays outside TripStatus")
        XCTAssertEqual(draft.categories, [.transportation, .lodging])
        XCTAssertEqual(draft.candidates.map(\.kind), [.flight, .lodging])

        let plan = WatchPlanBuilder().confirm(draft, frequencyTier: .every3h)
        XCTAssertEqual(plan.frequencyTier, .every3h)
    }

    func testUserCanRemoveWatchItemCandidatesBeforeConfirmingAndExportMarkdown() {
        let trip = samplePlanningOutput().trip
        let builder = WatchPlanBuilder()
        let draft = builder.enableWatch(for: trip, categories: [.transportation, .lodging, .tickets])

        let lodgingID = draft.candidates.first { $0.kind == .lodging }?.id
        let plan = builder.confirm(draft, removingCandidateIDs: Set([lodgingID].compactMap { $0 }))

        XCTAssertEqual(plan.setupStatus.stage, .monitoring)
        XCTAssertEqual(plan.items.map(\.kind), [.flight, .ticket])

        let markdown = builder.exportMarkdown(plan)
        XCTAssertTrue(markdown.contains("# 盯盘计划"))
        XCTAssertTrue(markdown.contains("上海 → 大阪"))
        XCTAssertTrue(markdown.contains("Frequency: every6h (每 6 小时)"))
        XCTAssertTrue(markdown.contains("清水寺门票"))
        XCTAssertFalse(markdown.contains("大阪 · 设计旅宿"))
    }

    func testWatchToolManifestDefinesHistorySchemaAndModelIntroductionFromSameContract() {
        let manifest = WatchToolManifest.default
        let historyTool = manifest.tool(named: "watch.query")

        XCTAssertEqual(historyTool?.requiredFields, ["mode", "provider", "watchItemIDs", "itemKinds", "startDate", "endDate", "frequencyMinutes", "frequencyTier", "notificationPolicy"])
        XCTAssertTrue(historyTool?.fields.first { $0.name == "mode" }?.enumValues.contains("history") == true)
        XCTAssertTrue(historyTool?.fields.first { $0.name == "mode" }?.enumValues.contains("monitor") == true)
        XCTAssertTrue(historyTool?.fields.first { $0.name == "mode" }?.enumValues.contains("refreshNow") == true)
        XCTAssertEqual(historyTool?.fields.first { $0.name == "frequencyTier" }?.enumValues, ["every12h", "every6h", "every3h"])
        XCTAssertTrue(historyTool?.returnShape.contains("PricePoint") == true)
        XCTAssertTrue(historyTool?.returnShape.contains("AvailabilityPoint") == true)
        XCTAssertTrue(historyTool?.returnShape.contains("PriceDataAvailability") == true)
        XCTAssertEqual(manifest.tool(named: "watch.refreshNow")?.requiredFields, ["provider", "watchItemIDs", "cooldownSeconds", "collectionMethod"])

        let intro = manifest.modelIntroduction()
        XCTAssertTrue(intro.contains("watch.query"))
        XCTAssertTrue(intro.contains("watch.refreshNow"))
        XCTAssertTrue(intro.contains("history"))
        XCTAssertTrue(intro.contains("refreshNow"))
        XCTAssertTrue(intro.contains("notificationPolicy"))
        XCTAssertTrue(intro.contains("PriceDataAvailability"))
    }

    func testHistoryModeWritesNormalizedWatchDataToLocalTruthSource() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .tickets])
        )
        var store = ProductV1DomainStore(watchItems: plan.items)
        let flightID = try XCTUnwrap(plan.items.first { $0.kind == .flight }?.id)
        let ticketID = try XCTUnwrap(plan.items.first { $0.kind == .ticket }?.id)

        let service = WatchHistoryService(fetch: { request, _ in
            XCTAssertEqual(request.mode, .history)
            XCTAssertEqual(request.provider, "flyai")
            return WatchDataBatch(
                pricePoints: [
                    .init(
                        id: "flight-p1",
                        watchItemID: flightID,
                        timestamp: "2026-06-19T00:00:00Z",
                        priceCents: 43_200,
                        source: "flyai",
                        collectionMethod: .history,
                        deepLink: "https://www.fliggy.com/flight"
                    )
                ],
                availabilityPoints: [
                    .init(
                        id: "ticket-a1",
                        watchItemID: ticketID,
                        timestamp: "2026-06-19T00:00:00Z",
                        status: .saleNotOpen,
                        reservationOpensAt: "2026-06-22",
                        bookableDate: "2026-06-29",
                        remainingInventory: nil,
                        demandLevel: .high,
                        source: "flyai",
                        bookingChannel: "飞猪",
                        deepLink: "https://www.fliggy.com/ticket"
                    )
                ],
                dataAvailability: [
                    .init(watchItemID: flightID, state: .hasHistoricalSeries, reason: nil),
                    .init(watchItemID: ticketID, state: .historicalDataInsufficient, reason: "门票仅返回开售窗口")
                ]
            )
        })

        let request = WatchQueryRequest(
            mode: .history,
            provider: "flyai",
            itemKinds: [.flight, .ticket],
            startDate: "2026-06-19",
            endDate: "2026-06-29",
            frequencyMinutes: 720
        )

        let batch = try service.run(request, for: plan, into: &store)

        XCTAssertEqual(batch.pricePoints.count, 1)
        XCTAssertEqual(store.pricePoints(forWatch: flightID).first?.collectionMethod, .history)
        XCTAssertEqual(store.pricePoints(forWatch: flightID).first?.deepLink, "https://www.fliggy.com/flight")
        XCTAssertEqual(store.availabilityPoints(forWatch: ticketID).first?.demandLevel, .high)
        XCTAssertEqual(store.priceDataAvailability(forWatch: ticketID)?.state, .historicalDataInsufficient)
    }

    func testWatchAgentLoopCreatesWatchItemsExportsJSONAndCallsFlypigSkillAdapter() throws {
        let trip = samplePlanningOutput().trip

        let output = WatchAgentLoop().startWatch(
            for: trip,
            categories: [.transportation, .lodging, .tickets],
            frequencyTier: .every3h,
            now: "2026-06-19T08:00:00Z"
        )

        let flight = try XCTUnwrap(output.plan.items.first { $0.kind == .flight })
        let ticket = try XCTUnwrap(output.plan.items.first { $0.kind == .ticket })

        XCTAssertEqual(output.plan.frequencyTier, .every3h)
        XCTAssertEqual(output.plan.items.map(\.providerRef.provider), ["flyai", "flyai", "flyai"])
        XCTAssertEqual(flight.providerRef.kind, "flight")
        XCTAssertEqual(flight.providerRef.query?["origin"], "上海")
        XCTAssertEqual(ticket.reservationWindow?.bookingChannels.first, "飞猪")
        XCTAssertEqual(output.planFile.fileName, "盯盘计划.json")
        XCTAssertTrue(output.planFile.json.contains(#""frequencyTier" : "every3h""#))
        XCTAssertTrue(output.planFile.json.contains(#""provider" : "飞猪""#))
        XCTAssertTrue(output.planFile.json.contains(#""agentLoop""#))
        XCTAssertTrue(output.planFile.json.contains(#""mode" : "history""#))
        XCTAssertTrue(output.planFile.json.contains(#""mode" : "monitor""#))
        XCTAssertFalse(output.planFile.json.contains("flyai"))
        XCTAssertFalse(output.planFile.json.contains("fliggy"))
        XCTAssertEqual(output.runSteps.map(\.id), WatchAgentLoopStage.allCases.map(\.rawValue))
        XCTAssertTrue(output.runSteps.map(\.title).contains("创建盯盘项目"))
        XCTAssertTrue(output.runSteps.map(\.title).contains("分析盯盘项并调用飞猪查询工具"))
        XCTAssertTrue(output.runSteps.map(\.title).contains("刷新建议并进入持续盯盘"))
        XCTAssertFalse(output.store.pricePoints(forWatch: flight.id).isEmpty)
        XCTAssertEqual(output.store.availabilityPoints(forWatch: ticket.id).first?.source, "flyai")
        XCTAssertEqual(output.store.availabilityPoints(forWatch: ticket.id).first?.demandLevel, .extreme)
    }

    func testForecastEngineBuildsPredictionAndSingleItemPriceTrendFromHistory() throws {
        let watch = DomainWatchItem(
            id: "flight-sha-kix",
            kind: .flight,
            title: "上海 → 大阪",
            targetPriceCents: 45_000,
            providerRef: .init(provider: "flyai", externalID: "SHA-KIX"),
            isActive: true
        )
        let points = [
            PricePoint(id: "p1", watchItemID: watch.id, timestamp: "2026-06-17T00:00:00Z", priceCents: 46_000, source: "flyai", collectionMethod: .history),
            PricePoint(id: "p2", watchItemID: watch.id, timestamp: "2026-06-18T00:00:00Z", priceCents: 43_200, source: "flyai", collectionMethod: .history),
            PricePoint(id: "p3", watchItemID: watch.id, timestamp: "2026-06-19T00:00:00Z", priceCents: 43_800, source: "flyai", collectionMethod: .history)
        ]

        let result = DefaultForecastEngine().forecast(
            watchItem: watch,
            pricePoints: points,
            dataAvailability: .init(watchItemID: watch.id, state: .hasHistoricalSeries, reason: nil),
            generatedAt: "2026-06-19T08:00:00Z"
        )

        XCTAssertEqual(result.prediction.confidence, .medium)
        XCTAssertEqual(result.prediction.lowCents, 43_200)
        XCTAssertEqual(result.prediction.highCents, 47_840)
        XCTAssertEqual(PredictionGuard.validate(result.prediction), .success)
        XCTAssertEqual(result.trend.watchItemID, watch.id)
        XCTAssertEqual(result.trend.historicalPoints.map(\.priceCents), [46_000, 43_200, 43_800])
        XCTAssertEqual(result.trend.currentLowestPriceCents, 43_200)
    }

    func testForecastEngineLowersConfidenceWhenHistoryIsInsufficient() {
        let watch = DomainWatchItem(
            id: "ticket-kiyomizu",
            kind: .ticket,
            title: "清水寺门票",
            providerRef: .init(provider: "flyai", externalID: "kiyomizu"),
            isActive: true
        )

        let result = DefaultForecastEngine().forecast(
            watchItem: watch,
            pricePoints: [
                PricePoint(id: "p1", watchItemID: watch.id, timestamp: "2026-06-19T00:00:00Z", priceCents: 4_000, source: "flyai", collectionMethod: .history)
            ],
            dataAvailability: .init(watchItemID: watch.id, state: .historicalDataInsufficient, reason: "只有当前门票价格"),
            generatedAt: "2026-06-19T08:00:00Z"
        )

        XCTAssertEqual(result.prediction.confidence, .low)
        XCTAssertTrue(result.rationale.contains("历史数据不足"))
        XCTAssertEqual(PredictionGuard.validate(result.prediction), .success)
        XCTAssertFalse(result.prediction.disclaimer.contains("保证最低价"))
        XCTAssertFalse(result.prediction.disclaimer.contains("一定降"))
    }

    func testForecastEngineSuggestsImmediateBuyWindowWhenCurrentPriceBeatsTarget() {
        let watch = DomainWatchItem(
            id: "flight-sha-kix",
            kind: .flight,
            title: "上海 → 大阪",
            targetPriceCents: 45_000,
            providerRef: .init(provider: "flyai", externalID: "SHA-KIX"),
            isActive: true
        )
        let result = DefaultForecastEngine().forecast(
            watchItem: watch,
            pricePoints: [
                PricePoint(id: "p1", watchItemID: watch.id, timestamp: "2026-06-17T00:00:00Z", priceCents: 47_000, source: "flyai", collectionMethod: .history),
                PricePoint(id: "p2", watchItemID: watch.id, timestamp: "2026-06-18T00:00:00Z", priceCents: 45_800, source: "flyai", collectionMethod: .scheduled),
                PricePoint(id: "p3", watchItemID: watch.id, timestamp: "2026-06-19T00:00:00Z", priceCents: 43_800, source: "flyai", collectionMethod: .manualRefresh)
            ],
            dataAvailability: .init(watchItemID: watch.id, state: .hasHistoricalSeries, reason: nil),
            generatedAt: "2026-06-19T08:00:00Z"
        )

        XCTAssertEqual(result.prediction.buyWindowStart, "2026-06-19")
        XCTAssertEqual(result.prediction.buyWindowEnd, "2026-06-20")
        XCTAssertTrue(result.rationale.contains("已低于目标价"))
        XCTAssertEqual(PredictionGuard.validate(result.prediction), .success)
    }

    func testWatchTrendSummaryKeepsEachWatchItemSeparate() {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging])
        )
        let summaries = WatchTrendSummaryBuilder().summarize(
            plan: plan,
            trends: plan.items.map {
                PriceTrend(
                    watchItemID: $0.id,
                    historicalPoints: [],
                    currentLowestPriceCents: $0.currentPriceCents,
                    predictedLowCents: $0.currentPriceCents,
                    predictedHighCents: $0.currentPriceCents,
                    summary: $0.title
                )
            }
        )

        XCTAssertEqual(summaries.tripID, trip.id)
        XCTAssertEqual(summaries.items.map(\.kind), [.flight, .lodging])
        XCTAssertEqual(summaries.items.count, plan.items.count)
    }

    func testWatchDashboardProjectsPlansAsTripFoldersBeforeItemDetail() {
        let kansai = samplePlanningOutput().trip
        let hangzhou = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: PlanningRequest(
            origin: "北京",
            destinations: ["杭州"],
            waypoints: [],
            styleTags: .init(pace: "适中", themes: ["博物馆"], companions: "朋友", budget: "舒适"),
            freeText: "想看西湖和博物馆",
            startDate: "2026-07-12",
            endDate: "2026-07-15",
            memorySnapshot: ""
        )).trip
        let builder = WatchPlanBuilder()
        let kansaiPlan = builder.confirm(builder.enableWatch(for: kansai, categories: [.transportation, .lodging, .tickets]))
        let hangzhouPlan = builder.confirm(builder.enableWatch(for: hangzhou, categories: [.lodging, .tickets]))
        var store = ProductV1DomainStore(
            watchItems: kansaiPlan.items + hangzhouPlan.items,
            trips: [kansai, hangzhou]
        )
        store.appendPricePoint(.init(
            id: "kansai-flight-latest",
            watchItemID: kansaiPlan.items[0].id,
            timestamp: "2026-06-19T09:00:00Z",
            priceCents: 43_800,
            source: "flyai",
            collectionMethod: .scheduled
        ))

        let dashboard = WatchProjectionBuilder().dashboard(
            plans: [kansaiPlan, hangzhouPlan],
            store: store
        )

        XCTAssertEqual(dashboard.folders.map(\.title), ["大阪 · 京都", "杭州"])
        XCTAssertEqual(dashboard.folders.map(\.itemCount), [3, 2])
        XCTAssertEqual(dashboard.folders.first?.subtitle, "3 项 · 交通 / 住宿 / 门票 · 每 6 小时刷新")
        XCTAssertEqual(dashboard.folders.first?.highlight, "上海 → 大阪 · ¥438")
        XCTAssertEqual(dashboard.folders.first?.statusText, "监控中")
    }

    func testWatchPlanSelectionUsesAlbumTripIDInsteadOfFirstPlan() {
        let kansai = samplePlanningOutput().trip
        let hangzhou = ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: PlanningRequest(
            origin: "北京",
            destinations: ["杭州"],
            waypoints: [],
            styleTags: .init(pace: "适中", themes: ["博物馆"], companions: "朋友", budget: "舒适"),
            freeText: "想看西湖和博物馆",
            startDate: "2026-07-12",
            endDate: "2026-07-15",
            memorySnapshot: ""
        )).trip
        let builder = WatchPlanBuilder()
        let kansaiPlan = builder.confirm(builder.enableWatch(for: kansai, categories: [.transportation, .lodging, .tickets]))
        let hangzhouPlan = builder.confirm(builder.enableWatch(for: hangzhou, categories: [.lodging, .tickets]))

        let selectedPlanID = WatchPlanSelection().planID(
            forTripID: hangzhou.id,
            in: [kansaiPlan, hangzhouPlan]
        )

        XCTAssertEqual(selectedPlanID, hangzhouPlan.id)
    }

    func testWatchPlanSelectionIgnoresPlansWithoutActiveItems() {
        let trip = samplePlanningOutput().trip
        let builder = WatchPlanBuilder()
        let plan = builder.confirm(builder.enableWatch(for: trip, categories: [.transportation, .lodging]))
        let inactivePlan = WatchPlan(
            id: plan.id,
            tripID: plan.tripID,
            categories: plan.categories,
            frequencyTier: plan.frequencyTier,
            items: plan.items.map { item in
                var inactive = item
                inactive.isActive = false
                return inactive
            },
            setupStatus: plan.setupStatus
        )

        let selectedPlanID = WatchPlanSelection().planID(forTripID: trip.id, in: [inactivePlan])

        XCTAssertNil(selectedPlanID)
    }

    func testWatchDetailProjectionReadsPricePredictionAndTicketReservationFromDomainStore() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging, .tickets])
        )
        let flight = try XCTUnwrap(plan.items.first { $0.kind == .flight })
        let ticket = try XCTUnwrap(plan.items.first { $0.kind == .ticket })
        var ticketWithWindow = ticket
        ticketWithWindow.reservationWindow = .init(
            opensAt: "2026-06-22T20:00:00+08:00",
            closesAt: nil,
            bookableDates: ["2026-06-29"],
            bookingChannels: ["清水寺官方预约", "飞猪"],
            source: "provider",
            deepLink: "https://example.com/kiyomizu"
        )
        let projectedPlan = WatchPlan(
            id: plan.id,
            tripID: plan.tripID,
            categories: plan.categories,
            items: plan.items.map { $0.id == ticket.id ? ticketWithWindow : $0 },
            setupStatus: plan.setupStatus
        )
        var store = ProductV1DomainStore(watchItems: projectedPlan.items, trips: [trip])
        [
            PricePoint(id: "flight-p1", watchItemID: flight.id, timestamp: "2026-06-17T00:00:00Z", priceCents: 46_000, source: "flyai", collectionMethod: .history),
            PricePoint(id: "flight-p2", watchItemID: flight.id, timestamp: "2026-06-17T06:00:00Z", priceCents: 45_800, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "flight-p3", watchItemID: flight.id, timestamp: "2026-06-17T12:00:00Z", priceCents: 45_600, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "flight-p4", watchItemID: flight.id, timestamp: "2026-06-17T18:00:00Z", priceCents: 45_200, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "flight-p5", watchItemID: flight.id, timestamp: "2026-06-18T00:00:00Z", priceCents: 43_800, source: "flyai", collectionMethod: .manualRefresh)
        ].forEach { store.appendPricePoint($0) }
        store.upsertPriceDataAvailability(.init(watchItemID: flight.id, state: .hasHistoricalSeries, reason: nil))
        _ = PredictionRefreshService(engine: DefaultForecastEngine()).refresh(
            plan: projectedPlan,
            store: &store,
            generatedAt: "2026-06-19T08:10:00Z"
        )
        store.appendAvailabilityPoint(.init(
            id: "ticket-a1",
            watchItemID: ticket.id,
            timestamp: "2026-06-19T08:00:00Z",
            status: .saleNotOpen,
            reservationOpensAt: "2026-06-22T20:00:00+08:00",
            bookableDate: "2026-06-29",
            remainingInventory: nil,
            demandLevel: .extreme,
            source: "flyai",
            bookingChannel: "清水寺官方预约",
            deepLink: "https://example.com/kiyomizu",
            collectionMethod: .scheduled
        ))

        let detail = WatchProjectionBuilder().detail(
            plan: projectedPlan,
            store: store,
            generatedAt: "2026-06-19T08:10:00Z"
        )
        let flightItem = try XCTUnwrap(detail.items.first { $0.id == flight.id })
        let ticketItem = try XCTUnwrap(detail.items.first { $0.id == ticket.id })

        XCTAssertEqual(detail.tripTitle, "大阪 · 京都")
        XCTAssertTrue(detail.summarySubtitle.contains("每 6 小时刷新"))
        XCTAssertTrue(detail.summarySubtitle.contains("1 项处于建议行动时段"))
        XCTAssertEqual(flightItem.price, "¥438")
        XCTAssertEqual(flightItem.delta, "↓ ¥14")
        XCTAssertEqual(flightItem.trend, [460.0, 458.0, 456.0, 452.0, 438.0])
        XCTAssertEqual(flightItem.trendPoints.map(\.timestamp), [
            "2026-06-17T00:00:00Z",
            "2026-06-17T06:00:00Z",
            "2026-06-17T12:00:00Z",
            "2026-06-17T18:00:00Z",
            "2026-06-18T00:00:00Z"
        ])
        XCTAssertEqual(flightItem.trendPoints.map(\.price), [460.0, 458.0, 456.0, 452.0, 438.0])
        assertMaximumTrendGap(flightItem.trendPoints, seconds: 6 * 60 * 60)
        XCTAssertEqual(flightItem.collectionMethod, .manualRefresh)
        XCTAssertTrue(flightItem.predictionText?.contains("建议") == true)
        XCTAssertEqual(ticketItem.reservation?.saleStatusText, "待开售")
        XCTAssertEqual(ticketItem.reservation?.opensAtText, "6月22日 20:00 开放预约")
        XCTAssertEqual(ticketItem.reservation?.availableDatesText, "可预约 6月29日")
        XCTAssertEqual(ticketItem.reservation?.demandText, "极高热度")
        XCTAssertEqual(ticketItem.reservation?.bookingChannel, "清水寺官方预约")
        XCTAssertEqual(ticketItem.reservation?.deepLink, "https://example.com/kiyomizu")
        XCTAssertEqual(ticketItem.predictionText, "等待 6月22日 20:00 开放预约 · 开售前不建议下单")
    }

    func testWatchDetailTrendUsesOnlyActualQueryTimestampsWithoutSyntheticCadenceTicks() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation]),
            frequencyTier: .every6h
        )
        let flight = try XCTUnwrap(plan.items.first { $0.kind == .flight })
        var store = ProductV1DomainStore(watchItems: plan.items, trips: [trip])
        [
            PricePoint(id: "flight-p1", watchItemID: flight.id, timestamp: "2026-06-17T00:00:00Z", priceCents: 46_000, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "flight-p2", watchItemID: flight.id, timestamp: "2026-06-17T12:00:00Z", priceCents: 45_200, source: "flyai", collectionMethod: .scheduled)
        ].forEach { store.appendPricePoint($0) }

        let detail = WatchProjectionBuilder().detail(plan: plan, store: store, generatedAt: "2026-06-17T12:10:00Z")
        let flightItem = try XCTUnwrap(detail.items.first { $0.id == flight.id })

        XCTAssertEqual(flightItem.trendPoints.map(\.timestamp), [
            "2026-06-17T00:00:00Z",
            "2026-06-17T12:00:00Z"
        ])
        XCTAssertFalse(flightItem.trendPoints.map(\.timestamp).contains("2026-06-17T06:00:00Z"))
    }

    func testPredictionRefreshWritesForecastsBackForEachWatchItemAndReturnsTrendSummary() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging])
        )
        var store = ProductV1DomainStore(watchItems: plan.items)
        let flightID = try XCTUnwrap(plan.items.first { $0.kind == .flight }?.id)
        let lodgingID = try XCTUnwrap(plan.items.first { $0.kind == .lodging }?.id)

        [
            PricePoint(id: "flight-p1", watchItemID: flightID, timestamp: "2026-06-17T00:00:00Z", priceCents: 46_000, source: "flyai", collectionMethod: .history),
            PricePoint(id: "flight-p2", watchItemID: flightID, timestamp: "2026-06-18T00:00:00Z", priceCents: 43_200, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "flight-p3", watchItemID: flightID, timestamp: "2026-06-19T00:00:00Z", priceCents: 43_800, source: "flyai", collectionMethod: .manualRefresh),
            PricePoint(id: "lodging-p1", watchItemID: lodgingID, timestamp: "2026-06-17T00:00:00Z", priceCents: 186_000, source: "flyai", collectionMethod: .history),
            PricePoint(id: "lodging-p2", watchItemID: lodgingID, timestamp: "2026-06-18T00:00:00Z", priceCents: 181_000, source: "flyai", collectionMethod: .scheduled),
            PricePoint(id: "lodging-p3", watchItemID: lodgingID, timestamp: "2026-06-19T00:00:00Z", priceCents: 179_000, source: "flyai", collectionMethod: .manualRefresh)
        ].forEach { store.appendPricePoint($0) }
        store.upsertPriceDataAvailability(.init(watchItemID: flightID, state: .hasHistoricalSeries, reason: nil))
        store.upsertPriceDataAvailability(.init(watchItemID: lodgingID, state: .hasHistoricalSeries, reason: nil))

        let report = PredictionRefreshService(engine: DefaultForecastEngine()).refresh(
            plan: plan,
            store: &store,
            generatedAt: "2026-06-19T08:00:00Z"
        )

        XCTAssertEqual(report.refreshedWatchItemIDs, [flightID, lodgingID])
        XCTAssertTrue(report.failures.isEmpty)
        XCTAssertEqual(store.watchItem(id: flightID)?.prediction?.confidence, .medium)
        XCTAssertEqual(store.watchItem(id: lodgingID)?.prediction?.confidence, .medium)
        XCTAssertEqual(report.summary.items.map(\.watchItemID), [flightID, lodgingID])
        XCTAssertEqual(report.summary.items.compactMap(\.trend).map(\.watchItemID), [flightID, lodgingID])
    }

    func testFixedPriceTicketCanBeWatchedThroughReservationWindowAndAvailabilityPoint() {
        let ticket = DomainWatchItem(
            id: "ticket-palace",
            kind: .ticket,
            title: "故宫门票",
            targetPriceCents: 6_000,
            currentPriceCents: 6_000,
            providerRef: .init(provider: "flyai", externalID: "forbidden-city"),
            isActive: true,
            reservationWindow: .init(
                opensAt: "2026-06-22T20:00:00+08:00",
                closesAt: nil,
                bookableDates: ["2026-06-29"],
                bookingChannels: ["故宫博物院官方小程序", "飞猪"],
                source: "provider",
                deepLink: "https://www.dpm.org.cn"
            )
        )
        var store = ProductV1DomainStore(watchItems: [ticket])
        store.appendAvailabilityPoint(.init(
            id: "ticket-palace-a1",
            watchItemID: ticket.id,
            timestamp: "2026-06-19T08:00:00Z",
            status: .saleNotOpen,
            reservationOpensAt: "2026-06-22T20:00:00+08:00",
            bookableDate: "2026-06-29",
            remainingInventory: nil,
            demandLevel: .extreme,
            source: "flyai",
            bookingChannel: "故宫博物院官方小程序",
            deepLink: "https://www.dpm.org.cn"
        ))

        let status = TicketReservationStatusBuilder().status(for: ticket, store: store)

        XCTAssertTrue(store.pricePoints(forWatch: ticket.id).isEmpty)
        XCTAssertEqual(status.saleStatus, .saleNotOpen)
        XCTAssertEqual(status.reservationWindow?.opensAt, "2026-06-22T20:00:00+08:00")
        XCTAssertEqual(status.availableDates, ["2026-06-29"])
        XCTAssertEqual(status.demandLevel, .extreme)
        XCTAssertEqual(status.bookingChannel, "故宫博物院官方小程序")
        XCTAssertEqual(status.deepLink, "https://www.dpm.org.cn")
    }

    func testManualPriceRefreshUpdatesOnlyCurrentWatchItemAndEnforcesCooldown() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging])
        )
        var store = ProductV1DomainStore(watchItems: plan.items)
        let flightID = try XCTUnwrap(plan.items.first { $0.kind == .flight }?.id)
        var calledItemIDs: [String] = []
        var service = ManualPriceRefreshService(cooldownSeconds: 60) { item, now in
            calledItemIDs.append(item.id)
            return WatchDataBatch(
                pricePoints: [
                    PricePoint(id: "\(item.id)-manual", watchItemID: item.id, timestamp: now, priceCents: 42_000, source: "flyai")
                ],
                availabilityPoints: [],
                dataAvailability: [.init(watchItemID: item.id, state: .currentOnly, reason: nil)]
            )
        }

        let first = try service.refreshItem(
            watchItemID: flightID,
            in: plan,
            store: &store,
            now: "2026-06-19T08:00:00Z"
        )
        let second = try service.refreshItem(
            watchItemID: flightID,
            in: plan,
            store: &store,
            now: "2026-06-19T08:00:30Z"
        )

        XCTAssertEqual(first, .refreshed(itemIDs: [flightID], cooldownRemainingSeconds: 60))
        XCTAssertEqual(second, .throttled(remainingSeconds: 30))
        XCTAssertEqual(calledItemIDs, [flightID])
        XCTAssertEqual(store.pricePoints(forWatch: flightID).first?.collectionMethod, .manualRefresh)
        XCTAssertEqual(store.watchItem(id: flightID)?.currentPriceCents, 42_000)
    }

    func testManualPriceRefreshCanRefreshWatchPlanItemByItemFromSummary() throws {
        let trip = samplePlanningOutput().trip
        let plan = WatchPlanBuilder().confirm(
            WatchPlanBuilder().enableWatch(for: trip, categories: [.transportation, .lodging])
        )
        var store = ProductV1DomainStore(watchItems: plan.items)
        var calledItemIDs: [String] = []
        var service = ManualPriceRefreshService(cooldownSeconds: 60) { item, now in
            calledItemIDs.append(item.id)
            return WatchDataBatch(
                pricePoints: [
                    PricePoint(id: "\(item.id)-manual", watchItemID: item.id, timestamp: now, priceCents: 42_000, source: "flyai")
                ],
                availabilityPoints: [],
                dataAvailability: [.init(watchItemID: item.id, state: .currentOnly, reason: nil)]
            )
        }

        let result = try service.refreshPlan(plan, store: &store, now: "2026-06-19T08:00:00Z")

        XCTAssertEqual(result, .refreshed(itemIDs: plan.items.map(\.id), cooldownRemainingSeconds: 60))
        XCTAssertEqual(calledItemIDs, plan.items.map(\.id))
        XCTAssertTrue(plan.items.allSatisfy { store.pricePoints(forWatch: $0.id).first?.collectionMethod == .manualRefresh })
    }

    func testBookingActionRecordsRecommendationAdoptionAndActualPriceInHistory() {
        var store = ProductV1DomainStore()

        let event = store.recordBookingAction(
            tripID: "trip-osaka",
            watchItemID: "flight-sha-kix",
            title: "上海 → 大阪",
            followedRecommendation: true,
            actualPriceCents: 43_000,
            timestamp: "2026-06-19T08:00:00Z"
        )

        XCTAssertEqual(event.kind, .watchBooking)
        XCTAssertEqual(store.searchHistory("采纳建议").first?.id, event.id)
        XCTAssertEqual(store.searchHistory("实际成交价 ¥430").first?.id, event.id)
    }

    private func samplePlanningOutput() -> ProductV1PlanningOutput {
        let request = PlanningRequest(
            origin: "上海",
            destinations: ["大阪", "京都"],
            waypoints: [],
            styleTags: .init(pace: "慢游", themes: ["历史古迹"], companions: "情侣", budget: "舒适"),
            freeText: "想去清水寺",
            startDate: "2026-06-24",
            endDate: "2026-06-29",
            memorySnapshot: ""
        )
        return ProductV1PlanningEngine(pathSolver: PathSolver()).generateTrip(from: request)
    }

    private func assertMaximumTrendGap(
        _ points: [WatchTrendPoint],
        seconds expectedMaximumSeconds: TimeInterval,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let parser = ISO8601DateFormatter()
        let dates = points.compactMap { parser.date(from: $0.timestamp) }
        XCTAssertEqual(dates.count, points.count, "Trend timestamps should be ISO8601", file: file, line: line)
        for pair in zip(dates, dates.dropFirst()) {
            XCTAssertLessThanOrEqual(pair.1.timeIntervalSince(pair.0), expectedMaximumSeconds, file: file, line: line)
        }
    }
}
