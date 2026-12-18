import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum LookupFailure: LocalizedError {
    case missing
    case invalidCode
    case unexpected(Int?, Data, String)

    var errorDescription: String? {
        switch self {
        case .invalidCode: return "Check the digits under the barcode."
        case .missing: return "Product missing. You can enter the package label."
        case .unexpected(let status, _, _) where status == 429:
            return "Too many lookups. Try later or enter the package label."
        case .unexpected: return "The food database returned an unexpected reply. Retry or enter the package label."
        }
    }

    func printDiagnostic() {
        if case let .unexpected(status, bytes, detail) = self {
            let body = String(data: bytes, encoding: .utf8) ?? bytes.base64EncodedString()
            print("Open Food Facts HTTP \(status.map(String.init) ?? "unknown") | \(detail)\n\(body)")
        }
    }
}

enum ProductLookup {
    static let endpoint = URL(string: "https://world.openfoodfacts.org/api/v2/product/")!
    private static let session = URLSession(configuration: .ephemeral)

    static func fetch(_ code: String, at endpoint: URL = ProductLookup.endpoint) async throws -> FoodForm {
        guard FoodForm.validBarcode(code) else { throw LookupFailure.invalidCode }
        let url = endpoint.appendingPathComponent(code + ".json")
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "fields", value: "product_name,serving_size,nutriments")]
        guard let address = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: address, timeoutInterval: 12)
        request.setValue("DailyPlate/0.1 (Swift app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        try Task.checkCancellation()
        return try decode(data, status: (response as? HTTPURLResponse)?.statusCode, code: code)
    }

    static func decode(_ data: Data, status: Int?, code: String) throws -> FoodForm {
        guard status == 200 || status == 404 else { throw LookupFailure.unexpected(status, data, "HTTP status") }
        let result: ProductResult
        do {
            result = try JSONDecoder().decode(ProductResult.self, from: data)
        } catch {
            throw LookupFailure.unexpected(status, data, String(describing: error))
        }
        if result.status == 0 { throw LookupFailure.missing }
        guard status == 200, let form = result.form(barcode: code) else {
            throw LookupFailure.unexpected(status, data, "Inconsistent product status or missing product object")
        }
        return form
    }
}
