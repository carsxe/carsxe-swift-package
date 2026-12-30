import XCTest
@testable import carsxe

/// Checks the request that each market value, vehicle, campaign and watchlist method sends.
final class EndpointTests: XCTestCase {
    private typealias Call = (CarsXE) async throws -> [String: Any]

    private let loan: [String: Any] = ["vin": "VIN", "mileage": 42000, "zip": "01234", "loan_term_months": 48]
    private let watch: [String: Any] = [
        "vins": ["VIN"],
        "events": ["recall_new", "value_shift"],
        "webhook_url": "https://example.com/hook",
        "metadata": ["fleet_id": "f1"],
        "value_alert": ["interval_days": 7, "threshold_percent": 8],
    ]

    private func assertSends(
        _ method: String, _ path: String, query: [String: String] = [:], body: [String: Any]? = nil,
        line: UInt = #line, _ call: Call
    ) async throws {
        let client = MockURLProtocol.client(apiKey: "test-key", reply: .response(status: 200, body: #"{"success":true}"#))
        let result = try await call(client)
        XCTAssertEqual(result["success"] as? Bool, true, line: line)

        XCTAssertEqual(MockURLProtocol.sent.count, 1, line: line)
        let sent = try XCTUnwrap(MockURLProtocol.sent.first, line: line)
        XCTAssertEqual(sent.method, method, line: line)
        XCTAssertEqual(sent.path, path, line: line)
        let auth = ["key": "test-key", "source": "swift"]
        XCTAssertEqual(sent.query, query.merging(auth) { $1 }, line: line)
        if let body {
            XCTAssertEqual(sent.contentType, "application/json", line: line)
            let json = try JSONSerialization.jsonObject(with: try XCTUnwrap(sent.body, line: line))
            XCTAssertEqual(try sortedJSON(json), try sortedJSON(body), line: line)
        } else {
            XCTAssertTrue(sent.body?.isEmpty ?? true, line: line)
        }
    }

    private func sortedJSON(_ value: Any) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: .sortedKeys), as: UTF8.self)
    }

    func testMarketValue() async throws {
        let params = ["vin": "VIN", "state": "CA"]
        try await assertSends("GET", "/v2/marketvalue", query: params) { try await $0.marketValue(params) }
    }

    func testMarketValueV1() async throws {
        try await assertSends("GET", "/marketvalue", query: ["vin": "VIN"]) { try await $0.marketValueV1(["vin": "VIN"]) }
        // The API can answer with JSON when XML was requested. It ignores the case of format.
        for format in ["json", "xml", "XML"] {
            let params = ["vin": "VIN", "format": format]
            try await assertSends("GET", "/marketvalue", query: params) { try await $0.marketValueV1(params) }
        }
    }

    func testRecallsCampaigns() async throws {
        let params = ["make": "volkswagen", "code": "37M2"]
        try await assertSends("GET", "/v1/recalls-campaigns", query: params) { try await $0.recallsCampaigns(params) }
    }

    func testRecallsCampaignsBulk() async throws {
        let body: [String: Any] = ["make": "volkswagen", "codes": ["37M2", "24TT"]]
        try await assertSends("POST", "/v1/recalls-campaigns/bulk", body: body) { try await $0.recallsCampaignsBulk(body) }
    }

    func testVehicleDimensions() async throws {
        for params in [
            ["vin": "VIN"],
            ["plate": "7XER187", "state": "CA"],
            ["year": "2023", "make": "Toyota", "model": "Camry", "trim": "LE"],
        ] {
            try await assertSends("GET", "/v1/vehicle/dimensions", query: params) { try await $0.vehicleDimensions(params) }
        }
    }

    func testVehicleClassify() async throws {
        let imageUrl = "https://example.com/plate.jpg"
        try await assertSends("POST", "/v1/vehicle/classify", body: ["upload_url": imageUrl]) {
            try await $0.vehicleClassify(imageUrl: imageUrl)
        }
    }

    func testVehicleTco() async throws {
        for params in [
            ["vin": "VIN", "zip": "01234", "annual_miles": "0"],
            ["vin": "VIN", "zip": "01234", "annual_miles": "12000", "years": "3"],
        ] {
            try await assertSends("GET", "/v1/vehicle/tco", query: params) { try await $0.vehicleTco(params) }
        }
    }

    func testCollateralScore() async throws {
        try await assertSends("POST", "/v1/vehicle/collateral-score", body: loan) { try await $0.collateralScore(loan) }
    }

    func testCollateralScoreBatchSubmit() async throws {
        let body: [String: Any] = ["vehicles": [loan], "webhook_url": "https://example.com/hook"]
        try await assertSends("POST", "/v1/vehicle/collateral-score/batch", body: body) {
            try await $0.collateralScoreBatchSubmit(body)
        }
    }

    func testCollateralScoreBatchStatus() async throws {
        try await assertSends("GET", "/v1/vehicle/collateral-score/batch", query: ["batch_id": "b1"]) {
            try await $0.collateralScoreBatchStatus("b1")
        }
    }

    func testWatchlist() async throws {
        let params = ["limit": "25", "cursor": "c1"]
        try await assertSends("GET", "/v1/watchlist", query: params) { try await $0.watchlist(params) }
        try await assertSends("GET", "/v1/watchlist") { try await $0.watchlist() }
    }

    func testWatchlistRegister() async throws {
        try await assertSends("POST", "/v1/watchlist/register", body: watch) { try await $0.watchlistRegister(watch) }
    }

    func testWatchlistUnregister() async throws {
        let body: [String: Any] = ["vins": ["VIN"]]
        try await assertSends("DELETE", "/v1/watchlist/unregister", body: body) { try await $0.watchlistUnregister(body) }
    }

    func testWatchlistDashboard() async throws {
        try await assertSends("GET", "/v1/watchlist/dashboard") { try await $0.watchlistDashboard() }
    }

    func testWatchlistTest() async throws {
        try await assertSends("POST", "/v1/watchlist/test", body: ["vin": "VIN"]) { try await $0.watchlistTest(["vin": "VIN"]) }
    }

    func testWatchlistEvents() async throws {
        let params = ["limit": "25", "cursor": "c1"]
        try await assertSends("GET", "/v1/watchlist/events", query: params) { try await $0.watchlistEvents(params) }
        try await assertSends("GET", "/v1/watchlist/events") { try await $0.watchlistEvents() }
    }

    func testOlderPostMethodsSendTheSameRequests() async throws {
        let imageUrl = "https://example.com/plate.jpg"
        try await assertSends("POST", "/platerecognition", body: ["image": imageUrl]) {
            try await $0.plateImageRecognition(imageUrl: imageUrl)
        }
        try await assertSends("POST", "/v1/vinocr", body: ["image": imageUrl]) { try await $0.vinOcr(imageUrl: imageUrl) }
        try await assertSends("POST", "/v1/recalls-batch/submit", body: ["vins": ["VIN"]]) {
            try await $0.submitBulkRecallBatch(["vins": ["VIN"]])
        }
    }

    func testMissingRequiredParameters() async throws {
        let campaign = ["make": "volkswagen", "code": "37M2"]
        let tco = ["vin": "VIN", "zip": "01234", "annual_miles": "12000"]
        let cases: [(params: [String: Any], required: [String], call: (CarsXE, [String: Any]) async throws -> [String: Any])] = [
            (["vin": "VIN"], ["vin"], { try await $0.marketValueV1($1 as! [String: String]) }),
            (campaign, ["make", "code"], { try await $0.recallsCampaigns($1 as! [String: String]) }),
            (["make": "volkswagen", "codes": ["37M2"]], ["make", "codes"], { try await $0.recallsCampaignsBulk($1) }),
            (tco, ["vin", "zip", "annual_miles"], { try await $0.vehicleTco($1 as! [String: String]) }),
            (loan, ["vin", "mileage", "zip"], { try await $0.collateralScore($1) }),
            (["vehicles": [loan]], ["vehicles"], { try await $0.collateralScoreBatchSubmit($1) }),
            (watch, ["vins", "events", "webhook_url"], { try await $0.watchlistRegister($1) }),
            (["vins": ["VIN"]], ["vins"], { try await $0.watchlistUnregister($1) }),
            (["vin": "VIN"], ["vin"], { try await $0.watchlistTest($1) }),
        ]
        let client = MockURLProtocol.client(apiKey: "test-key", reply: .response(status: 200, body: "{}"))
        for (params, required, call) in cases {
            for name in required {
                do {
                    _ = try await call(client, params.filter { $0.key != name })
                    XCTFail("Expected an error without \(name)")
                } catch CarsXE.CarsXEError.missingRequiredParameter(let missing) {
                    XCTAssertEqual(missing, name)
                }
            }
        }
        XCTAssertTrue(MockURLProtocol.sent.isEmpty)
    }
}
