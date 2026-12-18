import Foundation

struct ProduceFood: Identifiable {
    struct Measure: Identifiable {
        let title: String
        let grams: Double
        var id: String { "\(title)@\(grams)" }
    }

    let name: String
    let portion: String
    let grams: Double
    let nutrition: Nutrition
    var fdcID: Int?
    var extraMeasures: [Measure] = []
    var id: String { fdcID.map { "fdc-\($0)" } ?? name }
    var source: String {
        if let fdcID { return "https://fdc.nal.usda.gov/food-details/\(fdcID)/nutrients" }
        return "https://www.fda.gov/food/nutrition-food-labeling-and-critical-foods/nutrition-information-raw-fruits-vegetables-and-fish"
    }

    init(_ name: String, _ portion: String, grams: Double, kcal: Double, protein: Double, carbs: Double, fat: Double) {
        self.name = name
        self.portion = portion
        self.grams = grams
        nutrition = Nutrition(calories: kcal, protein: protein, carbs: carbs, fat: fat)
    }

    var measures: [Measure] {
        if fdcID != nil { return extraMeasures }
        return [Measure(title: portion, grams: grams)]
    }

    func label(amount: Double, measure: Measure? = nil) -> FoodForm? {
        guard amount.isFinite, amount > 0, amount <= 1_000_000 else { return nil }
        let portionGrams = measure?.grams ?? amount
        let values = nutrition.scaled(by: portionGrams / grams)
        let mass = portionGrams.formatted(.number.grouping(.never).precision(.fractionLength(0...4)))
        let form = FoodForm(name: fdcID == nil ? "\(name) (raw)" : name,
                            portion: measure.map { "\($0.title) (\(mass) g)" } ?? "\(mass) g",
                            calories: String(values.calories), protein: String(values.protein),
                            carbs: String(values.carbs), fat: String(values.fat),
                            servings: measure == nil ? "1" : String(amount), sourceURL: source)
        return form.valid ? form : nil
    }

    func matches(_ query: String) -> Bool {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if term.isEmpty { return true }
        let searchable = name.replacingOccurrences(of: " (Snap)", with: "") + " " + name
        let singular = term.hasSuffix("ies") ? String(term.dropLast(3)) + "y" :
            (term.hasSuffix("s") ? String(term.dropLast()) : term)
        return searchable.localizedStandardContains(term) ||
            searchable.replacingOccurrences(of: "ies", with: "y").localizedStandardContains(singular)
    }

    static let fruits = [
        ProduceFood("Apple", "1 large", grams: 242, kcal: 130, protein: 1, carbs: 34, fat: 0),
        ProduceFood("Avocado", "California, 1/5 medium", grams: 30, kcal: 50, protein: 1, carbs: 3, fat: 4.5),
        ProduceFood("Banana", "1 medium", grams: 126, kcal: 110, protein: 1, carbs: 30, fat: 0),
        ProduceFood("Cantaloupe", "1/4 medium", grams: 134, kcal: 50, protein: 1, carbs: 12, fat: 0),
        ProduceFood("Grapefruit", "1/2 medium", grams: 154, kcal: 60, protein: 1, carbs: 15, fat: 0),
        ProduceFood("Grapes", "3/4 cup", grams: 126, kcal: 90, protein: 0, carbs: 23, fat: 0),
        ProduceFood("Honeydew Melon", "1/10 medium melon", grams: 134, kcal: 50, protein: 1, carbs: 12, fat: 0),
        ProduceFood("Kiwifruit", "2 medium", grams: 148, kcal: 90, protein: 1, carbs: 20, fat: 1),
        ProduceFood("Lemon", "1 medium", grams: 58, kcal: 15, protein: 0, carbs: 5, fat: 0),
        ProduceFood("Lime", "1 medium", grams: 67, kcal: 20, protein: 0, carbs: 7, fat: 0),
        ProduceFood("Nectarine", "1 medium", grams: 140, kcal: 60, protein: 1, carbs: 15, fat: 0.5),
        ProduceFood("Orange", "1 medium", grams: 154, kcal: 80, protein: 1, carbs: 19, fat: 0),
        ProduceFood("Peach", "1 medium", grams: 147, kcal: 60, protein: 1, carbs: 15, fat: 0.5),
        ProduceFood("Pear", "1 medium", grams: 166, kcal: 100, protein: 1, carbs: 26, fat: 0),
        ProduceFood("Pineapple", "2 slices, 3\" diameter, 3/4\" thick", grams: 112, kcal: 50, protein: 1, carbs: 13, fat: 0),
        ProduceFood("Plums", "2 medium", grams: 151, kcal: 70, protein: 1, carbs: 19, fat: 0),
        ProduceFood("Strawberries", "8 medium", grams: 147, kcal: 50, protein: 1, carbs: 11, fat: 0),
        ProduceFood("Sweet Cherries", "21 cherries; 1 cup", grams: 140, kcal: 100, protein: 1, carbs: 26, fat: 0),
        ProduceFood("Tangerine", "1 medium", grams: 109, kcal: 50, protein: 1, carbs: 13, fat: 0),
        ProduceFood("Watermelon", "1/18 medium melon; 2 cups diced pieces", grams: 280, kcal: 80, protein: 1, carbs: 21, fat: 0)
    ]

    static let vegetables = [
        ProduceFood("Asparagus", "5 spears", grams: 93, kcal: 20, protein: 2, carbs: 4, fat: 0),
        ProduceFood("Bell Pepper", "1 medium", grams: 148, kcal: 25, protein: 1, carbs: 6, fat: 0),
        ProduceFood("Broccoli", "1 medium stalk", grams: 148, kcal: 45, protein: 4, carbs: 8, fat: 0.5),
        ProduceFood("Carrot", "1 carrot, 7\" long, 1 1/4\" diameter", grams: 78, kcal: 30, protein: 1, carbs: 7, fat: 0),
        ProduceFood("Cauliflower", "1/6 medium head", grams: 99, kcal: 25, protein: 2, carbs: 5, fat: 0),
        ProduceFood("Celery", "2 medium stalks", grams: 110, kcal: 15, protein: 0, carbs: 4, fat: 0),
        ProduceFood("Cucumber", "1/3 medium", grams: 99, kcal: 10, protein: 1, carbs: 2, fat: 0),
        ProduceFood("Green (Snap) Beans", "3/4 cup cut", grams: 83, kcal: 20, protein: 1, carbs: 5, fat: 0),
        ProduceFood("Green Cabbage", "1/12 medium head", grams: 84, kcal: 25, protein: 1, carbs: 5, fat: 0),
        ProduceFood("Green Onion", "1/4 cup chopped", grams: 25, kcal: 10, protein: 0, carbs: 2, fat: 0),
        ProduceFood("Iceberg Lettuce", "1/6 medium head", grams: 89, kcal: 10, protein: 1, carbs: 2, fat: 0),
        ProduceFood("Leaf Lettuce", "1 1/2 cups shredded", grams: 85, kcal: 15, protein: 1, carbs: 2, fat: 0),
        ProduceFood("Mushrooms", "5 medium", grams: 84, kcal: 20, protein: 3, carbs: 3, fat: 0),
        ProduceFood("Onion", "1 medium", grams: 148, kcal: 45, protein: 1, carbs: 11, fat: 0),
        ProduceFood("Potato", "1 medium", grams: 148, kcal: 110, protein: 3, carbs: 26, fat: 0),
        ProduceFood("Radishes", "7 radishes", grams: 85, kcal: 10, protein: 0, carbs: 3, fat: 0),
        ProduceFood("Summer Squash", "1/2 medium", grams: 98, kcal: 20, protein: 1, carbs: 4, fat: 0),
        ProduceFood("Sweet Corn", "kernels from 1 medium ear", grams: 90, kcal: 90, protein: 4, carbs: 18, fat: 2.5),
        ProduceFood("Sweet Potato", "1 medium, 5\" long, 2\" diameter", grams: 130, kcal: 100, protein: 2, carbs: 23, fat: 0),
        ProduceFood("Tomato", "1 medium", grams: 148, kcal: 25, protein: 1, carbs: 5, fat: 0)
    ]
}
