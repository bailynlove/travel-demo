import XCTest
@testable import TravellingPrototypeCore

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
