#if canImport(SwiftData)
import SwiftData
import Foundation

@Model
final class DiaryEntry {
    var day: String
    var created: Date
    var meal: String
    var name: String
    var portion: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var servings: Double
    var barcode: String
    var sourceURL: String?
    @Attribute(.externalStorage) var photo: Data?

    init(day: String) {
        self.day = day
        self.created = Date()
        self.meal = Meal.lunch.rawValue
        self.name = ""
        self.portion = ""
        self.calories = 0
        self.protein = 0
        self.carbs = 0
        self.fat = 0
        self.servings = 1
        self.barcode = ""
        self.photo = nil
    }

    func update(meal: Meal, form: FoodForm, values: Nutrition, amount: Double, photo: Data?) {
        self.meal = meal.rawValue
        self.name = form.name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.portion = form.portion.trimmingCharacters(in: .whitespacesAndNewlines)
        self.calories = values.calories
        self.protein = values.protein
        self.carbs = values.carbs
        self.fat = values.fat
        self.servings = amount
        self.barcode = form.barcode
        self.sourceURL = form.sourceURL
        self.photo = photo
    }

    var form: FoodForm {
        FoodForm(name: name, portion: portion, calories: String(calories), protein: String(protein),
                 carbs: String(carbs), fat: String(fat), servings: String(servings), barcode: barcode, sourceURL: sourceURL)
    }

    var total: Nutrition {
        Nutrition(calories: calories, protein: protein, carbs: carbs, fat: fat).scaled(by: servings)
    }

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}
#endif
