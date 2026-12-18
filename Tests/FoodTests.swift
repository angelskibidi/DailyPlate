import Foundation
import XCTest
@testable import DailyPlateCore

final class FoodTests: XCTestCase {
    func testFractionalServingsAndTotals() {
        let food = Nutrition(calories: 120, protein: 4, carbs: 15, fat: 4)
        XCTAssertEqual(food.scaled(by: 0.5) + food, Nutrition(calories: 180, protein: 6, carbs: 22.5, fat: 6))
    }

    func testValidation() {
        var form = FoodForm(name: "Yogurt", calories: "120", protein: "16", carbs: "8", fat: "0")
        XCTAssertTrue(form.valid)
        form.servings = "0"
        XCTAssertFalse(form.valid)
        form.servings = "1.5"
        form.fat = ""
        XCTAssertFalse(form.valid)
        XCTAssertNil(FoodForm.number("-1"))
        XCTAssertNil(FoodForm.number("nan"))
        XCTAssertEqual(FoodForm.number("0,5", locale: Locale(identifier: "fr_FR")), 0.5)
    }

    func testEquivalentRetailCodesMatch() {
        XCTAssertEqual(FoodForm.canonicalBarcode("012345678905"), FoodForm.canonicalBarcode("0012345678905"))
        XCTAssertFalse(FoodForm.validBarcode("1234abcd"))
        XCTAssertFalse(FoodForm.validBarcode(""))
    }

    func testServingBasisAndUnknownNutrients() throws {
        let json = #"{"status":1,"product":{"product_name":"Yogurt","serving_size":"170 g","nutriments":{"energy-kcal_serving":120,"proteins_serving":"16","fat_serving":0,"carbohydrates_100g":5,"fat_unit":"g"}}}"#
        let result = try JSONDecoder().decode(ProductResult.self, from: Data(json.utf8))
        let form = try XCTUnwrap(result.form(barcode: "12345678"))
        XCTAssertEqual(form.portion, "170 g")
        XCTAssertEqual(FoodForm.number(form.protein), 16)
        XCTAssertEqual(FoodForm.number(form.fat), 0)
        XCTAssertEqual(form.carbs, "")
        XCTAssertFalse(form.valid)
    }

    func testHundredGramFallback() throws {
        let json = #"{"status":1,"product":{"serving_size":"30 g","nutriments":{"energy-kcal_100g":420,"proteins_serving":5}}}"#
        let form = try XCTUnwrap(JSONDecoder().decode(ProductResult.self, from: Data(json.utf8)).form(barcode: "12345678"))
        XCTAssertTrue(form.portion.contains("100"))
        XCTAssertEqual(FoodForm.number(form.calories), 420)
        XCTAssertEqual(form.protein, "")
    }
}
