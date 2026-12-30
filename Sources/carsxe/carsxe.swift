import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Lightweight CarsXE client.
/// - API: https://api.carsxe.com
/// - Public HTTP methods are `async throws` and return `[String: Any]` (JSON) unless noted.
public final class CarsXE {
    private let apiKey: String
    private let sourceName = "swift"
    private let session: URLSession

    public init(apiKey: String, session: URLSession = .shared) {
        self.apiKey = apiKey
        self.session = session
    }

    // MARK: - Public helpers

    public func getBaseUrl() -> String { "https://api.carsxe.com" }
    public func getApiKey() -> String { apiKey }

    // MARK: - Errors

    public enum CarsXEError: Error, CustomStringConvertible {
        case invalidURL
        case networkError(Error)
        case httpError(statusCode: Int, data: Data?)
        case jsonDecodingError(Error)
        case missingRequiredParameter(String)

        public var description: String {
            switch self {
            case .invalidURL: return "Invalid URL"
            case .networkError(let e): return "Network error: \(e)"
            case .httpError(let code, _): return "HTTP error: status code \(code)"
            case .jsonDecodingError(let e): return "JSON decoding error: \(e)"
            case .missingRequiredParameter(let param): return "Missing required parameter: \(param)"
            }
        }
    }

    // MARK: - URL Building

    /// The API key, percent-encoded for a URL. `URLQueryItem` leaves "+" as it is, and servers read that as a space.
    private var encodedApiKey: String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return apiKey.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    private func buildURL(endpoint: String, params: [String: String] = [:]) throws -> URL {
        guard var comps = URLComponents(string: "\(getBaseUrl())/\(endpoint)") else {
            throw CarsXEError.invalidURL
        }

        var items: [URLQueryItem] = []
        for (k, v) in params {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        comps.percentEncodedQueryItems = (comps.percentEncodedQueryItems ?? []) + [
            URLQueryItem(name: "key", value: encodedApiKey),
            URLQueryItem(name: "source", value: sourceName),
        ]

        guard let url = comps.url else { throw CarsXEError.invalidURL }
        return url
    }

    // MARK: - Networking

    /// Perform a request with native async URLSession on Darwin, or an async
    /// continuation wrapper on Linux (`FoundationNetworking`).
    private func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        #if canImport(FoundationNetworking)
        try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, let response {
                    continuation.resume(returning: (data, response))
                } else {
                    continuation.resume(throwing: URLError(.badServerResponse))
                }
            }
            task.resume()
        }
        #else
        try await session.data(for: request)
        #endif
    }

    /// Rebuild an error with only its domain and code. Its message and `userInfo` can hold the request URL,
    /// which contains the API key, or parts of the response.
    private func withoutDetails(_ error: Error) -> Error {
        let nsError = error as NSError
        let userInfo = [NSLocalizedDescriptionKey: "Request failed (\(nsError.domain) error \(nsError.code))"]

        if let urlError = error as? URLError {
            return URLError(urlError.code, userInfo: userInfo)
        }
        return NSError(domain: nsError.domain, code: nsError.code, userInfo: userInfo)
    }

    /// Remove the API key from an error response, in case the server repeats it. Other bodies stay as they are.
    private func withoutApiKey(_ data: Data) -> Data {
        guard !apiKey.isEmpty else { return data }
        let text = String(decoding: data, as: UTF8.self)
        let clean = [encodedApiKey, apiKey].reduce(text) {
            $0.replacingOccurrences(of: $1, with: "[REDACTED]", options: .caseInsensitive)
        }
        return clean == text ? data : Data(clean.utf8)
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await self.data(for: request)
        } catch let error as CarsXEError {
            throw error
        } catch {
            throw CarsXEError.networkError(withoutDetails(error))
        }

        guard let http = response as? HTTPURLResponse else {
            throw CarsXEError.networkError(NSError(domain: "CarsXE", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid response"]))
        }

        guard (200...299).contains(http.statusCode) else {
            throw CarsXEError.httpError(statusCode: http.statusCode, data: withoutApiKey(data))
        }

        return data
    }

    private func fetch(url: URL) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        return try parseJSONObject(from: try await perform(request))
    }

    private func post(url: URL, jsonBody: [String: Any]) async throws -> [String: Any] {
        try await sendJSON(method: "POST", url: url, jsonBody: jsonBody)
    }

    private func delete(url: URL, jsonBody: [String: Any]) async throws -> [String: Any] {
        try await sendJSON(method: "DELETE", url: url, jsonBody: jsonBody)
    }

    private func sendJSON(method: String, url: URL, jsonBody: [String: Any]) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: jsonBody, options: [])
        return try parseJSONObject(from: try await perform(request))
    }

    private func fetchText(url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let data = try await perform(request)
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }

    // MARK: - JSON Parsing

    private func parseJSONObject(from data: Data) throws -> [String: Any] {
        do {
            let obj = try JSONSerialization.jsonObject(with: data, options: [])
            if let dict = obj as? [String: Any] {
                return dict
            } else if let arr = obj as? [Any] {
                return ["data": arr]
            } else {
                return ["value": obj]
            }
        } catch {
            throw CarsXEError.jsonDecodingError(withoutDetails(error))
        }
    }

    // MARK: - Validation

    private func checkRequired(_ endpoint: EndpointParams, in params: [String: Any]) throws {
        if let missing = endpoint.required.first(where: { params[$0] == nil }) {
            throw CarsXEError.missingRequiredParameter(missing)
        }
    }

    // MARK: - Public API Methods

    /// Get vehicle specifications
    /// Required: vin
    /// Optional: deepdata, disableIntVINDecoding
    public func specs(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "specs", params: params)
        return try await fetch(url: url)
    }

    /// Get market value
    /// Required: vin
    /// Optional: state (US state code), mileage (numeric string), condition (excellent|clean|average|rough)
    public func marketValue(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v2/marketvalue", params: params)
        return try await fetch(url: url)
    }

    /// Get market value from the legacy v1 endpoint. Use `marketValue` (v2) for new code.
    /// Required: vin
    /// Optional: format (keep the default, json, because this method parses JSON)
    public func marketValueV1(_ params: [String: String]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.marketValueV1, in: params)
        let url = try buildURL(endpoint: "marketvalue", params: params)
        return try await fetch(url: url)
    }

    /// Get vehicle history
    /// Required: vin
    public func history(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "history", params: params)
        return try await fetch(url: url)
    }

    /// Get vehicle recalls
    /// Required: vin
    public func recalls(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/recalls", params: params)
        return try await fetch(url: url)
    }

    /// Decode international VIN
    /// Required: vin
    public func internationalVinDecoder(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/international-vin-decoder", params: params)
        return try await fetch(url: url)
    }

    /// Decode license plate
    /// Required: plate, country
    /// Optional: state, district
    public func platedecoder(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v2/platedecoder", params: params)
        return try await fetch(url: url)
    }

    /// Get vehicle images
    /// Required: make, model
    public func images(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "images", params: params)
        return try await fetch(url: url)
    }

    /// Decode OBD codes
    /// Required: code
    public func obdcodesdecoder(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "obdcodesdecoder", params: params)
        return try await fetch(url: url)
    }

    /// Recognize license plate from image (POST)
    /// Required: imageUrl (string)
    public func plateImageRecognition(imageUrl: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "platerecognition")
        let body: [String: Any] = ["image": imageUrl]
        return try await post(url: url, jsonBody: body)
    }

    /// Extract VIN from image using OCR (POST)
    /// Required: imageUrl (string)
    public func vinOcr(imageUrl: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/vinocr")
        let body: [String: Any] = ["image": imageUrl]
        return try await post(url: url, jsonBody: body)
    }

    /// Search by year, make, model
    /// Required: year, make, model
    public func yearMakeModel(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/ymm", params: params)
        return try await fetch(url: url)
    }

    /// Get lien and theft information
    /// Required: vin
    public func lienAndTheft(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/lien-theft", params: params)
        return try await fetch(url: url)
    }

    /// Get safety recall data by year, make, and model
    /// Required: year, make, model
    public func recallsYmm(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/recalls-ymm", params: params)
        return try await fetch(url: url)
    }

    /// Submit a bulk recalls batch (POST)
    /// Required: at least one of vins, csv, csvUrl
    /// Optional: webhookUrl
    public func submitBulkRecallBatch(_ body: [String: Any]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/recalls-batch/submit")
        return try await post(url: url, jsonBody: body)
    }

    /// Get bulk recalls batch status
    /// Required: batchId
    public func getBulkRecallBatchStatus(_ batchId: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/recalls-batch/status", params: ["batchId": batchId])
        return try await fetch(url: url)
    }

    /// Get bulk recalls batch results
    /// Required: batchId
    public func getBulkRecallBatchResults(_ batchId: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/recalls-batch/results", params: ["batchId": batchId])
        return try await fetch(url: url)
    }

    /// Build the CSV download URL for a bulk recalls batch (includes `key` and `source` query items).
    /// Does not perform I/O.
    /// Required: batchId
    public func getBulkRecallBatchDownloadUrl(_ batchId: String) throws -> String {
        let url = try buildURL(endpoint: "v1/recalls-batch/download", params: ["batchId": batchId])
        return url.absoluteString
    }

    /// Download bulk recalls batch results as CSV text
    /// Required: batchId
    public func downloadBulkRecallBatch(_ batchId: String) async throws -> String {
        let url = try buildURL(endpoint: "v1/recalls-batch/download", params: ["batchId": batchId])
        return try await fetchText(url: url)
    }

    /// Get year/make/model/variant option lists for cascading dropdowns
    /// Optional: dimension, year, make, model, trim
    public func ymmOptions(_ params: [String: String] = [:]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/ymm-options", params: params)
        return try await fetch(url: url)
    }

    /// Look up one manufacturer recall campaign code
    /// Required: make, code
    public func recallsCampaigns(_ params: [String: String]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.recallsCampaigns, in: params)
        let url = try buildURL(endpoint: "v1/recalls-campaigns", params: params)
        return try await fetch(url: url)
    }

    /// Look up recall campaign codes for one make (POST)
    /// Required: make, codes (1 to 100)
    public func recallsCampaignsBulk(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.recallsCampaignsBulk, in: body)
        let url = try buildURL(endpoint: "v1/recalls-campaigns/bulk")
        return try await post(url: url, jsonBody: body)
    }

    /// Get vehicle measurements, parking category and weight class
    /// Required: exactly one of vin; plate and state (US); or year, make, model and trim
    public func vehicleDimensions(_ params: [String: String]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/vehicle/dimensions", params: params)
        return try await fetch(url: url)
    }

    /// Get the same data as `vehicleDimensions` from a photo of one US plate (POST)
    /// Required: imageUrl (string)
    public func vehicleClassify(imageUrl: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/vehicle/classify")
        return try await post(url: url, jsonBody: ["upload_url": imageUrl])
    }

    /// Project the total cost of ownership
    /// Required: vin, zip, annual_miles (numeric string)
    /// Optional: years (numeric string)
    public func vehicleTco(_ params: [String: String]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.vehicleTco, in: params)
        let url = try buildURL(endpoint: "v1/vehicle/tco", params: params)
        return try await fetch(url: url)
    }

    /// Score vehicle collateral risk (POST)
    /// Required: vin, mileage, zip (string)
    /// Optional: loan_term_months
    public func collateralScore(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.collateralScore, in: body)
        let url = try buildURL(endpoint: "v1/vehicle/collateral-score")
        return try await post(url: url, jsonBody: body)
    }

    /// Submit a collateral score batch (POST)
    /// Required: vehicles (1 to 500, each with the `collateralScore` parameters)
    /// Optional: webhook_url
    public func collateralScoreBatchSubmit(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.collateralScoreBatchSubmit, in: body)
        let url = try buildURL(endpoint: "v1/vehicle/collateral-score/batch")
        return try await post(url: url, jsonBody: body)
    }

    /// Get collateral score batch progress and results
    /// Required: batchId
    public func collateralScoreBatchStatus(_ batchId: String) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/vehicle/collateral-score/batch", params: ["batch_id": batchId])
        return try await fetch(url: url)
    }

    /// List monitored VINs
    /// Optional: limit (numeric string), cursor
    public func watchlist(_ params: [String: String] = [:]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/watchlist", params: params)
        return try await fetch(url: url)
    }

    /// Monitor VINs and get webhooks for recall and value changes (POST)
    /// Required: vins (1 to 25), events (recall_new|recall_remedy_available|value_shift), webhook_url
    /// Optional: metadata, value_alert (interval_days, threshold_percent, comparison_days; only with value_shift)
    public func watchlistRegister(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.watchlistRegister, in: body)
        let url = try buildURL(endpoint: "v1/watchlist/register")
        return try await post(url: url, jsonBody: body)
    }

    /// Stop monitoring VINs (DELETE)
    /// Required: vins (1 to 25)
    public func watchlistUnregister(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.watchlistUnregister, in: body)
        let url = try buildURL(endpoint: "v1/watchlist/unregister")
        return try await delete(url: url, jsonBody: body)
    }

    /// Get a summary of the monitored vehicles
    public func watchlistDashboard() async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/watchlist/dashboard")
        return try await fetch(url: url)
    }

    /// Send a test webhook event for a registered VIN (POST)
    /// Required: vin
    public func watchlistTest(_ body: [String: Any]) async throws -> [String: Any] {
        try checkRequired(APIEndpoints.watchlistTest, in: body)
        let url = try buildURL(endpoint: "v1/watchlist/test")
        return try await post(url: url, jsonBody: body)
    }

    /// List webhook events and delivery status
    /// Optional: limit (numeric string), cursor
    public func watchlistEvents(_ params: [String: String] = [:]) async throws -> [String: Any] {
        let url = try buildURL(endpoint: "v1/watchlist/events", params: params)
        return try await fetch(url: url)
    }
}
