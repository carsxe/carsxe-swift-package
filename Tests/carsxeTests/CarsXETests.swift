import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import carsxe

final class CarsXETests: XCTestCase {
    func testDownloadUrlIncludesKeySourceAndBatchId() throws {
        let client = CarsXE(apiKey: "test-key")
        let url = try client.getBulkRecallBatchDownloadUrl("brb_test")
        XCTAssertTrue(url.contains("https://api.carsxe.com/v1/recalls-batch/download"))
        XCTAssertTrue(url.contains("batchId=brb_test"))
        XCTAssertTrue(url.contains("key=test-key"))
        XCTAssertTrue(url.contains("source=swift"))
    }

    func testHelpersDoNotPerformIO() {
        let client = CarsXE(apiKey: "test-key")
        XCTAssertEqual(client.getBaseUrl(), "https://api.carsxe.com")
        XCTAssertEqual(client.getApiKey(), "test-key")
    }

    func testNetworkErrorsDoNotExposeApiKey() async throws {
        let key = "fake+key/1=2&3 4"
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FailingURLProtocol.self]
        let client = CarsXE(apiKey: key, session: URLSession(configuration: config))
        // As encoded by URLComponents (the request URL), strictly percent-encoded, and raw.
        let keyForms = ["fake+key/1%3D2%263%204", "fake%2Bkey%2F1%3D2%263%204", key]
        let url = try XCTUnwrap(URL(string: "https://api.carsxe.com/specs?key=\(keyForms[0])"))
        let userInfo: [String: Any] = [
            NSLocalizedDescriptionKey: "Failed: \(keyForms.joined(separator: " "))",
            NSURLErrorFailingURLErrorKey: url,
            NSURLErrorFailingURLStringErrorKey: url.absoluteString,
            NSUnderlyingErrorKey: NSError(domain: "Test", code: 1, userInfo: [NSURLErrorFailingURLErrorKey: url]),
        ]
        let requests: [(String, () async throws -> [String: Any])] = [
            ("GET", { try await client.specs(["vin": "TEST"]) }),
            ("POST", { try await client.submitBulkRecallBatch(["vins": ["TEST"]]) }),
        ]
        let failures: [Error] = [
            URLError(.cannotConnectToHost, userInfo: userInfo),
            NSError(domain: "Test", code: 42, userInfo: userInfo),
        ]

        for failure in failures {
            for (method, send) in requests {
                FailingURLProtocol.error = failure
                FailingURLProtocol.method = nil
                do {
                    _ = try await send()
                    XCTFail("Expected \(method) to fail")
                } catch let outer as CarsXE.CarsXEError {
                    guard case .networkError(let wrapped) = outer else {
                        XCTFail("Expected networkError")
                        continue
                    }
                    XCTAssertEqual(FailingURLProtocol.method, method)
                    XCTAssertEqual((wrapped as? URLError)?.code, (failure as? URLError)?.code)
                    XCTAssertNil((wrapped as? URLError)?.failingURL)
                    let nsError = wrapped as NSError
                    XCTAssertEqual(nsError.domain, (failure as NSError).domain)
                    XCTAssertEqual(nsError.code, (failure as NSError).code)
                    XCTAssertEqual(Array(nsError.userInfo.keys), [NSLocalizedDescriptionKey])
                    XCTAssertTrue(wrapped.localizedDescription.contains("[REDACTED]"))

                    for text in [
                        String(describing: outer), String(reflecting: outer),
                        String(describing: wrapped), String(reflecting: wrapped),
                        String(describing: nsError.userInfo), String(reflecting: nsError.userInfo),
                    ] {
                        for form in keyForms {
                            XCTAssertFalse(text.contains(form), "\(method) error exposes the API key")
                        }
                    }
                }
            }
        }
    }
}

private final class FailingURLProtocol: URLProtocol {
    static var error: Error = URLError(.unknown)
    static var method: String?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.method = request.httpMethod
        client?.urlProtocol(self, didFailWithError: Self.error)
    }
    override func stopLoading() {}
}
