import Foundation

enum Meal: String, CaseIterable, Codable {
    case breakfast = "Breakfast", lunch = "Lunch", dinner = "Dinner", snack = "Snack"
}

struct Nutrition: Codable, Equatable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    static let zero = Nutrition(calories: 0, protein: 0, carbs: 0, fat: 0)

    func scaled(by amount: Double) -> Nutrition {
        Nutrition(calories: calories * amount, protein: protein * amount,
                  carbs: carbs * amount, fat: fat * amount)
    }

    static func + (lhs: Nutrition, rhs: Nutrition) -> Nutrition {
        Nutrition(calories: lhs.calories + rhs.calories, protein: lhs.protein + rhs.protein,
                  carbs: lhs.carbs + rhs.carbs, fat: lhs.fat + rhs.fat)
    }
}

struct FoodForm: Equatable {
    var name = ""
    var portion = "1 serving"
    var calories = ""
    var protein = ""
    var carbs = ""
    var fat = ""
    var servings = "1"
    var barcode = ""
    var sourceURL: String? = nil

    static func number(_ text: String, locale: Locale = .current) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let decimal = locale.decimalSeparator ?? "."
        let normalized = cleaned.replacingOccurrences(of: decimal, with: ".").map { character in
            if character.isNumber, let digit = character.wholeNumberValue,
               character.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains) {
                return String(digit)
            }
            return String(character)
        }.joined()
        guard !normalized.isEmpty,
              normalized.first != "-", normalized.allSatisfy({ "0123456789.eE+-".contains($0) }),
              let n = Double(normalized), n.isFinite, n >= 0, n <= 1_000_000 else { return nil }
        return n
    }

    var nutrition: Nutrition? {
        guard let energy = Self.number(calories), let p = Self.number(protein),
              let c = Self.number(carbs), let f = Self.number(fat) else { return nil }
        return Nutrition(calories: energy, protein: p, carbs: c, fat: f)
    }

    var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter a food name." }
        if portion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Enter the serving size from the label." }
        if (Self.number(servings) ?? 0) <= 0 { return "Enter the number of servings eaten, greater than zero." }
        for (label, text) in [("calories", calories), ("protein", protein), ("carbs", carbs), ("fat", fat)] {
            if Self.number(text) == nil { return "Enter \(label) per label serving. Use 0 only if the label says zero." }
        }
        if !barcode.isEmpty && !Self.validBarcode(barcode) { return "Check the product barcode." }
        return nil
    }

    var valid: Bool { validationMessage == nil }

    static func validBarcode(_ code: String) -> Bool {
        [8, 12, 13, 14].contains(code.count) && code.allSatisfy { "0123456789".contains($0) }
    }

    static func canonicalBarcode(_ code: String) -> String {
        guard validBarcode(code) else { return "" }
        return String(repeating: "0", count: 14 - code.count) + code
    }
}

struct ProductResult: Decodable {
    let product: Product?
    let status: Int

    struct Product: Decodable {
        let product_name: String?
        let serving_size: String?
        let nutriments: Values?
    }

    struct Values: Decodable {
        let fields: [String: Double]
        init(from decoder: Decoder) throws {
            let data = try decoder.container(keyedBy: Field.self)
            var numbers: [String: Double] = [:]
            for name in ["energy-kcal", "proteins", "carbohydrates", "fat"] {
                for suffix in ["_serving", "_100g"] {
                    let field = name + suffix
                    guard let key = Field(stringValue: field), data.contains(key) else { continue }
                    if try data.decodeNil(forKey: key) { continue }
                    if let number = try? data.decode(Double.self, forKey: key), number >= 0, number.isFinite {
                        numbers[field] = number
                    } else {
                        let value = try data.decode(String.self, forKey: key)
                        if value.isEmpty { continue }
                        guard let number = Double(value), number.isFinite, number >= 0 else {
                            throw DecodingError.dataCorruptedError(forKey: key, in: data, debugDescription: "Invalid nutrient value.")
                        }
                        numbers[field] = number
                    }
                }
            }
            fields = numbers
        }
        private struct Field: CodingKey {
            let stringValue: String
            var intValue: Int? { nil }
            init?(intValue: Int) { return nil }
            init?(stringValue: String) { self.stringValue = stringValue }
        }
    }

    func form(barcode: String) -> FoodForm? {
        guard status == 1, let product else { return nil }
        let values = product.nutriments?.fields ?? [:]
        let serving = product.serving_size?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let useServing = !serving.isEmpty && values["energy-kcal_serving"] != nil
        let basis = useServing ? "_serving" : "_100g"
        func nutrient(_ field: String) -> String {
            values[field + basis].map { String($0) } ?? ""
        }
        return FoodForm(name: product.product_name ?? "",
                        portion: useServing ? serving : "100 g or 100 mL (check label)",
                        calories: nutrient("energy-kcal"), protein: nutrient("proteins"),
                        carbs: nutrient("carbohydrates"), fat: nutrient("fat"),
                        servings: useServing ? "1" : "", barcode: barcode)
    }
}
