import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import carsxe

/// Answers every request to api.carsxe.com without using the network.
final class MockURLProtocol: URLProtocol {
    enum Reply {
        case response(status: Int, body: String, headers: [String: String] = [:])
        /// Only for Apple platforms. Foundation on Linux crashes when a URLProtocol redirects.
        case redirect(to: String)
        case failure(Error)
    }

    struct Sent {
        let method: String?
        let path: String
        /// Percent-encoded, as sent.
        let query: [String: String]
        let contentType: String?
        let body: Data?
    }

    static var reply = Reply.response(status: 200, body: "{}")
    static var sent: [Sent] = []

    static func client(apiKey: String, reply: Reply) -> CarsXE {
        self.reply = reply
        sent = []
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return CarsXE(apiKey: apiKey, session: URLSession(configuration: config))
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "api.carsxe.com" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let items = (comps.percentEncodedQueryItems ?? []).map { ($0.name, $0.value ?? "") }
        Self.sent.append(Sent(
            method: request.httpMethod,
            path: comps.path,
            query: Dictionary(items, uniquingKeysWith: { "\($0),\($1)" }),
            contentType: request.value(forHTTPHeaderField: "Content-Type"),
            body: request.httpBody ?? request.httpBodyStream.map(Self.read)
        ))

        switch Self.reply {
        case .response(let status, let body, let headers):
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        case .redirect(let target):
            let headers = ["Location": target]
            let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: URL(string: target)!), redirectResponse: response)
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    /// Apple platforms pass the body to a URLProtocol as a stream.
    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { return data }
            data.append(buffer, count: count)
        }
    }
}
