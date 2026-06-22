import XCTest
@testable import FreegoPrototypeCore

final class SearchSkillProxyTests: XCTestCase {
    func testStaticSearchSkillProxyClientReturnsStructuredResults() async throws {
        let client = StaticSearchSkillProxyClient(results: [
            SearchSkillResult(
                id: "west-lake",
                title: "西湖",
                url: "https://example.test/west-lake",
                snippet: "杭州经典湖区，适合慢游。",
                source: "flyai"
            )
        ])

        let results = try await client.search(SearchSkillRequest(
            query: "杭州 西湖 慢游",
            destination: "杭州",
            category: "poi",
            limit: 3
        ))

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results[0].id, "west-lake")
        XCTAssertEqual(results[0].title, "西湖")
        XCTAssertEqual(results[0].source, "flyai")
    }

    func testStaticSearchSkillProxyClientCanReturnStructuredFailures() async {
        let client = StaticSearchSkillProxyClient(error: .providerFailed("timeout"))

        do {
            _ = try await client.search(SearchSkillRequest(query: "杭州 美食", destination: "杭州"))
            XCTFail("expected provider failure")
        } catch let error as SearchSkillProxyError {
            XCTAssertEqual(error, .providerFailed("timeout"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBackendSearchSkillProxyClientPostsToBackendAndDecodesStructuredResults() async throws {
        let response = """
        {
          "llmInference": false,
          "results": [
            {
              "id": "fliggy-west-lake-ticket",
              "title": "西湖游船票",
              "url": "https://fliggy.example.test/west-lake-ticket",
              "snippet": "飞猪实时票务候选。",
              "source": "fliggy",
              "price": { "amount": 88, "currency": "CNY" },
              "location": { "city": "杭州", "address": "西湖风景名胜区" },
              "rating": 4.7,
              "rawProvenance": { "provider": "fliggy", "externalID": "fliggy-west-lake-ticket" }
            }
          ]
        }
        """.data(using: .utf8)!
        let transport = RecordingSearchHTTPTransport(status: 200, data: response)
        let client = BackendSearchSkillProxyClient(
            baseURL: URL(string: "https://backend.example.test")!,
            transport: transport
        )

        let results = try await client.search(SearchSkillRequest(
            query: "杭州 西湖 游船票",
            destination: "杭州",
            category: "ticket",
            limit: 3
        ))

        let request = await transport.lastRequest
        XCTAssertEqual(request?.url.absoluteString, "https://backend.example.test/search")
        XCTAssertEqual(request?.json["query"], "杭州 西湖 游船票")
        XCTAssertEqual(request?.json["destination"], "杭州")
        XCTAssertNil(request?.json["apiKey"], "the iOS client must never send provider credentials")
        XCTAssertEqual(results.first?.id, "fliggy-west-lake-ticket")
        XCTAssertEqual(results.first?.source, "fliggy")
        XCTAssertEqual(results.first?.price?.amount, 88)
        XCTAssertEqual(results.first?.location?.city, "杭州")
        XCTAssertEqual(results.first?.rating, 4.7)
        XCTAssertEqual(results.first?.rawProvenance?.provider, "fliggy")
    }

    func testBackendSearchSkillProxyClientDefaultsToConfiguredServer() async throws {
        let response = #"{"llmInference":false,"results":[]}"#.data(using: .utf8)!
        let transport = RecordingSearchHTTPTransport(status: 200, data: response)
        let client = BackendSearchSkillProxyClient(transport: transport)

        _ = try await client.search(SearchSkillRequest(query: "杭州 西湖", destination: "杭州"))

        let request = await transport.lastRequest
        XCTAssertEqual(request?.url.absoluteString, "http://124.220.30.153:8787/search")
    }

    func testBackendSearchSkillProxyClientMapsBackendFailures() async {
        let response = #"{"error":"search_provider_timeout","message":"provider timeout","llmInference":false}"#
            .data(using: .utf8)!
        let client = BackendSearchSkillProxyClient(
            baseURL: URL(string: "https://backend.example.test")!,
            transport: RecordingSearchHTTPTransport(status: 504, data: response)
        )

        do {
            _ = try await client.search(SearchSkillRequest(query: "杭州 美食", destination: "杭州"))
            XCTFail("expected provider failure")
        } catch let error as SearchSkillProxyError {
            XCTAssertEqual(error, .providerFailed("provider timeout"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testBackendSearchSkillProxyClientKeepsProviderFailureDiagnostics() async {
        let response = """
        {
          "error": "search_provider_failed",
          "message": "Command failed: flyai ai-search",
          "llmInference": false,
          "details": {
            "exitCode": 2,
            "stderr": "missing provider credentials",
            "command": "flyai",
            "subcommand": "ai-search",
            "category": "guide",
            "query": "杭州 两天行程"
          }
        }
        """.data(using: .utf8)!
        let client = BackendSearchSkillProxyClient(
            baseURL: URL(string: "https://backend.example.test")!,
            transport: RecordingSearchHTTPTransport(status: 502, data: response)
        )

        do {
            _ = try await client.search(SearchSkillRequest(query: "杭州 两天行程", destination: "杭州"))
            XCTFail("expected provider failure")
        } catch let error as SearchSkillProxyError {
            XCTAssertEqual(error, .providerFailed(
                "Command failed: flyai ai-search",
                details: SearchSkillFailureDetails(
                    exitCode: 2,
                    stderr: "missing provider credentials",
                    command: "flyai",
                    subcommand: "ai-search",
                    category: "guide",
                    query: "杭州 两天行程"
                )
            ))
            XCTAssertTrue(String(describing: error).contains("subcommand=ai-search"))
            XCTAssertTrue(String(describing: error).contains("stderr=missing provider credentials"))
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    /// Bugfix — the model sometimes emits a search task whose query spans
    /// multiple lines (malformed "思考过程" around the JSON). A newline in the
    /// query breaks the backend FlyAI CLI invocation. The decoded request must
    /// collapse whitespace to a single line so the backend never receives a
    /// multi-line query, and the in-app recorded/displayed query stays clean.
    func testSearchSkillRequestSanitizesNewlinesInQueryAndDestination() throws {
        let json = """
        {
          "query": "2天1夜的杭州西湖周边日落观景点\\n及休闲午餐推荐，适合情侣和素食者的行程规划\\n",
          "destination": "杭\\n州",
          "category": "guide",
          "limit": 2
        }
        """.data(using: .utf8)!

        let request = try JSONDecoder().decode(SearchSkillRequest.self, from: json)

        XCTAssertFalse(request.query.contains("\n"), "decoded query must not contain a newline")
        XCTAssertFalse(request.query.contains("\r"))
        XCTAssertEqual(request.query, "2天1夜的杭州西湖周边日落观景点 及休闲午餐推荐，适合情侣和素食者的行程规划")
        XCTAssertEqual(request.destination, "杭 州", "decoded destination newlines collapse to a single space")
        XCTAssertEqual(request.category, "guide")
        XCTAssertEqual(request.limit, 2)
    }
}

actor RecordingSearchHTTPTransport: SearchSkillHTTPTransport {
    struct RecordedRequest: Sendable {
        let url: URL
        let json: [String: String]
    }

    private let status: Int
    private let data: Data
    private(set) var lastRequest: RecordedRequest?

    init(status: Int, data: Data) {
        self.status = status
        self.data = data
    }

    func postJSON(_ body: Data, to url: URL) async throws -> (Data, Int) {
        let raw = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let json = raw.compactMapValues { $0 as? String }
        lastRequest = RecordedRequest(url: url, json: json)
        return (data, status)
    }
}

actor RecordingSearchSkillProxyClient: SearchSkillProxyClient {
    private(set) var requests: [SearchSkillRequest] = []
    private let results: [SearchSkillResult]
    private let error: SearchSkillProxyError?

    init(results: [SearchSkillResult] = [], error: SearchSkillProxyError? = nil) {
        self.results = results
        self.error = error
    }

    func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        requests.append(request)
        if let error { throw error }
        return results
    }
}

actor FlakySearchSkillProxyClient: SearchSkillProxyClient {
    private(set) var requests: [SearchSkillRequest] = []
    private var failuresRemaining: Int
    private let results: [SearchSkillResult]

    init(failuresBeforeSuccess: Int, results: [SearchSkillResult]) {
        self.failuresRemaining = failuresBeforeSuccess
        self.results = results
    }

    func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        requests.append(request)
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw SearchSkillProxyError.providerFailed("transient search failure")
        }
        return results
    }
}

actor CategoryAwareSearchSkillProxyClient: SearchSkillProxyClient {
    private(set) var requests: [SearchSkillRequest] = []
    private let resultsByCategory: [String: [SearchSkillResult]]

    init(resultsByCategory: [String: [SearchSkillResult]]) {
        self.resultsByCategory = resultsByCategory
    }

    func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        requests.append(request)
        return resultsByCategory[request.category] ?? []
    }
}

actor BlockingSearchSkillProxyClient: SearchSkillProxyClient {
    private let results: [SearchSkillResult]
    private var searchStarted = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var releaseContinuation: CheckedContinuation<Void, Never>?

    init(results: [SearchSkillResult] = []) {
        self.results = results
    }

    func waitForSearch() async {
        if searchStarted { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func releaseSearch() {
        releaseContinuation?.resume()
        releaseContinuation = nil
    }

    func search(_ request: SearchSkillRequest) async throws -> [SearchSkillResult] {
        searchStarted = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
        await withCheckedContinuation { continuation in
            releaseContinuation = continuation
        }
        return results
    }
}
