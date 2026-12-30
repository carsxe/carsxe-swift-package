import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import carsxe

/// Checks that the API key is encoded in URLs, and that no error shows it or the request URL.
final class ApiKeyLeakTests: XCTestCase {
    private let key = "fake+key/1=2&3 4%41"
    private let encodedKey = "fake%2Bkey%2F1%3D2%263%204%2541"
    /// Raw, encoded, as `URLQueryItem` encodes it, and decoded once more.
    private var keyForms: [String] { [key, encodedKey, "fake+key/1%3D2%263%204%2541", "fake+key/1=2&3 4A"] }
    private var requestUrl: String { "https://api.carsxe.com/specs?key=\(encodedKey)&source=swift" }

    /// Send GET, POST and DELETE requests, and return the errors.
    private func errors(for reply: MockURLProtocol.Reply, line: UInt = #line) async -> [CarsXE.CarsXEError] {
        let client = MockURLProtocol.client(apiKey: key, reply: reply)
        let calls: [() async throws -> Any] = [
            { try await client.specs(["vin": "VIN"]) },
            { try await client.marketValueV1(["vin": "VIN"]) },
            { try await client.watchlistTest(["vin": "VIN"]) },
            { try await client.watchlistUnregister(["vins": ["VIN"]]) },
            { try await client.downloadBulkRecallBatch("b1") },
        ]
        var errors: [CarsXE.CarsXEError] = []
        for call in calls {
            do {
                _ = try await call()
            } catch let error as CarsXE.CarsXEError {
                errors.append(error)
            } catch {
                XCTFail("Unexpected error type", line: line)
            }
        }
        XCTAssertEqual(MockURLProtocol.sent.map(\.method), ["GET", "GET", "POST", "DELETE", "GET"], line: line)
        XCTAssertEqual(MockURLProtocol.sent.map { $0.query["key"] }, Array(repeating: encodedKey, count: 5), line: line)
        return errors
    }

    private func assertNoLeak(_ error: CarsXE.CarsXEError, line: UInt = #line) {
        var texts = [error.description, error.localizedDescription, String(reflecting: error)]
        var dumped = ""
        dump(error, to: &dumped)
        texts.append(dumped)
        switch error {
        case .networkError(let inner), .jsonDecodingError(let inner):
            let nsError = inner as NSError
            XCTAssertEqual(Array(nsError.userInfo.keys), [NSLocalizedDescriptionKey], line: line)
            texts += [inner.localizedDescription, String(reflecting: inner), String(reflecting: nsError.userInfo)]
        case .httpError(_, let data):
            texts.append(String(decoding: data ?? Data(), as: UTF8.self))
        default:
            break
        }
        for text in texts {
            for form in keyForms {
                XCTAssertFalse(text.contains(form), "The error shows the API key", line: line)
            }
            XCTAssertFalse(text.contains("api.carsxe.com"), "The error shows the request URL", line: line)
        }
    }

    func testApiKeyIsEncodedInUrls() throws {
        let url = try CarsXE(apiKey: key).getBulkRecallBatchDownloadUrl("b1")
        XCTAssertTrue(url.contains("key=\(encodedKey)&"), url)
        XCTAssertEqual(URLComponents(string: url)?.queryItems?.first { $0.name == "key" }?.value, key)
    }

    func testNetworkFailure() async {
        let userInfo: [String: Any] = [
            NSLocalizedDescriptionKey: "Failed: \(requestUrl) \(keyForms.joined(separator: " "))",
            NSURLErrorFailingURLErrorKey: URL(string: requestUrl)!,
            NSURLErrorFailingURLStringErrorKey: requestUrl,
            NSUnderlyingErrorKey: NSError(domain: "Test", code: 1, userInfo: [NSLocalizedDescriptionKey: requestUrl]),
        ]
        let failures: [Error] = [
            URLError(.cannotConnectToHost, userInfo: userInfo),
            NSError(domain: "Test", code: 42, userInfo: userInfo),
        ]
        for failure in failures {
            let errors = await errors(for: .failure(failure))
            XCTAssertEqual(errors.count, 5)
            for error in errors {
                assertNoLeak(error)
                guard case .networkError(let inner) = error else {
                    XCTFail("Expected networkError")
                    continue
                }
                XCTAssertEqual((inner as? URLError)?.code, (failure as? URLError)?.code)
                XCTAssertNil((inner as? URLError)?.failingURL)
                XCTAssertEqual((inner as NSError).domain, (failure as NSError).domain)
                XCTAssertEqual((inner as NSError).code, (failure as NSError).code)
            }
        }
    }

    func testUnauthorized() async {
        let body = #"{"message":"Invalid key \#(key)","key":"\#(encodedKey)"}"#
        let errors = await errors(for: .response(status: 401, body: body))
        XCTAssertEqual(errors.count, 5)
        for error in errors {
            assertNoLeak(error)
            guard case .httpError(401, let data?) = error else {
                XCTFail("Expected httpError 401")
                continue
            }
            XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"message":"Invalid key [REDACTED]","key":"[REDACTED]"}"#)
        }
    }

    func testErrorBodyWithoutTheKeyIsUnchanged() async {
        let errors = await errors(for: .response(status: 401, body: #"{"message":"Invalid key"}"#))
        for error in errors {
            guard case .httpError(401, let data?) = error else {
                XCTFail("Expected httpError 401")
                continue
            }
            XCTAssertEqual(String(decoding: data, as: UTF8.self), #"{"message":"Invalid key"}"#)
        }
    }

    func testInvalidJson() async {
        let errors = await errors(for: .response(status: 200, body: "<html>\(requestUrl) \(key)</html>"))
        // The CSV download returns text, so it does not fail.
        XCTAssertEqual(errors.count, 4)
        for error in errors {
            assertNoLeak(error)
            guard case .jsonDecodingError = error else {
                XCTFail("Expected jsonDecodingError")
                continue
            }
        }
    }

    func testRedirectThatFails() async {
        // Nothing listens on port 1, so following the redirect fails. The key is in the path and the query string.
        let target = "http://127.0.0.1:1/\(encodedKey)?key=\(encodedKey)"
        #if canImport(FoundationNetworking)
        // A URLProtocol cannot redirect on Linux, so get the real error for the target and let the mock report it.
        let failure: Error = await withCheckedContinuation { continuation in
            URLSession.shared.dataTask(with: URL(string: target)!) { _, _, error in
                continuation.resume(returning: error ?? URLError(.unknown))
            }.resume()
        }
        XCTAssertEqual((failure as? URLError)?.code, .cannotConnectToHost)
        let reply = MockURLProtocol.Reply.failure(failure)
        #else
        let reply = MockURLProtocol.Reply.redirect(to: target)
        #endif
        let errors = await errors(for: reply)
        XCTAssertEqual(errors.count, 5)
        for error in errors {
            assertNoLeak(error)
            guard case .networkError = error else {
                XCTFail("Expected networkError")
                continue
            }
        }
    }

    func testRedirectThatIsNotFollowed() async {
        let headers = ["Location": requestUrl]
        let errors = await errors(for: .response(status: 302, body: "Moved to /\(encodedKey)", headers: headers))
        XCTAssertEqual(errors.count, 5)
        for error in errors {
            assertNoLeak(error)
            guard case .httpError(302, _) = error else {
                XCTFail("Expected httpError 302")
                continue
            }
        }
    }
}
