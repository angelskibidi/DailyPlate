import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum USDALookup {
    struct Hit: Decodable, Identifiable {
        let fdcId: Int
        let description: String
        let dataType: String
        let foodCategory: String?
        var id: Int { fdcId }
    }

    private struct Results: Decodable { let foods: [Hit] }
    private struct Search: Encodable {
        let query: String
        let dataType = ["Foundation", "SR Legacy"]
        let pageSize = 50
    }
    private struct Detail: Decodable {
        struct Nutrient: Decodable {
            struct Kind: Decodable { let id: Int; let unitName: String }
            let nutrient: Kind
            let amount: Double?
        }
        struct Portion: Decodable {
            struct Unit: Decodable { let name: String? }
            let gramWeight: Double?
            let amount: Double?
            let modifier: String?
            let portionDescription: String?
            let measureUnit: Unit?

            var measure: ProduceFood.Measure? {
                guard let weight = gramWeight, weight > 0, weight.isFinite else { return nil }
                if let text = portionDescription?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                    return .init(title: text, grams: weight)
                }
                let parts = [measureUnit?.name, modifier].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty && !["undetermined", "undetermined unit", "quantity not specified"].contains($0.lowercased()) }
                guard !parts.isEmpty, let amount, amount.isFinite, amount > 0 else { return nil }
                let label = "\(amount.formatted()) \(parts.joined(separator: " "))"
                return .init(title: label, grams: weight)
            }
        }
        let fdcId: Int
        let description: String
        let dataType: String
        let foodNutrients: [Nutrient]
        let foodPortions: [Portion]?
    }

    enum Problem: LocalizedError {
        case quota, incomplete, reply(Int)
        var errorDescription: String? {
            switch self {
            case .quota: return "USDA’s request limit was reached. Try later or choose an FDA portion."
            case .incomplete: return "This USDA record lacks a complete calorie and macro profile. Choose another record."
            case .reply(let code): return "USDA returned an unexpected response (HTTP \(code))."
            }
        }
    }

    private static let root = URL(string: "https://api.nal.usda.gov/fdc/v1/")!
    private static let session = URLSession(configuration: .ephemeral)

    private static func request(_ path: String, body: Data? = nil) async throws -> Data {
        var request = URLRequest(url: root.appendingPathComponent(path).appending(queryItems: [
            URLQueryItem(name: "api_key", value: "DEMO_KEY")
        ]), timeoutInterval: 15)
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (bytes, response) = try await session.data(for: request)
        try Task.checkCancellation()
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            print("USDA HTTP \(status)\n\(String(decoding: bytes, as: UTF8.self))")
            throw status == 429 ? Problem.quota : Problem.reply(status)
        }
        return bytes
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ bytes: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: bytes) }
        catch {
            print("USDA decode error: \(error)\n\(String(decoding: bytes, as: UTF8.self))")
            throw error
        }
    }

    static func search(_ term: String) async throws -> [Hit] {
        let bytes = try await request("foods/search", body: JSONEncoder().encode(Search(query: term)))
        return try decode(Results.self, bytes).foods.filter {
            guard ["Foundation", "SR Legacy"].contains($0.dataType) else { return false }
            guard let category = $0.foodCategory, !category.isEmpty else { return true }
            return ["Fruits and Fruit Juices", "Vegetables and Vegetable Products", "Legumes and Legume Products",
                    "Nut and Seed Products", "Spices and Herbs"].contains { $0.caseInsensitiveCompare(category) == .orderedSame }
        }
    }

    static func food(_ id: Int) async throws -> ProduceFood {
        let bytes = try await request("food/\(id)")
        return try record(bytes, expectedID: id)
    }

    static func record(_ bytes: Data, expectedID: Int) throws -> ProduceFood {
        let item = try decode(Detail.self, bytes)
        guard item.fdcId == expectedID, ["Foundation", "SR Legacy"].contains(item.dataType) else {
            print("Unexpected USDA record\n\(String(decoding: bytes, as: UTF8.self))")
            throw Problem.reply(200)
        }
        func nutrient(_ id: Int, _ unit: String) -> Double? {
            item.foodNutrients.first {
                $0.nutrient.id == id && $0.nutrient.unitName.lowercased() == unit &&
                $0.amount.map { $0.isFinite && $0 >= 0 } == true
            }?.amount
        }
        let energies = item.dataType == "Foundation" ? [2048, 2047, 1008] : [1008, 2048, 2047]
        guard let kcal = energies.compactMap({ nutrient($0, "kcal") }).first,
              let protein = nutrient(1003, "g"), let carbs = nutrient(1005, "g"),
              let fat = nutrient(1004, "g") else { throw Problem.incomplete }
        var food = ProduceFood(item.description, "100 g", grams: 100, kcal: kcal, protein: protein, carbs: carbs, fat: fat)
        food.fdcID = item.fdcId
        var seen = Set<String>()
        food.extraMeasures = (item.foodPortions ?? []).compactMap(\.measure).filter { seen.insert($0.id).inserted }
        return food
    }
}
