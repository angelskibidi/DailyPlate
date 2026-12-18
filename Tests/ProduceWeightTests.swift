import Foundation
import XCTest
@testable import DailyPlateCore

final class ProduceWeightTests: XCTestCase {
    private let banana = #"{"fdcId":173944,"dataType":"SR Legacy","description":"Bananas, raw","foodNutrients":[{"nutrient":{"id":1008,"unitName":"kcal"},"amount":89},{"nutrient":{"id":1003,"unitName":"g"},"amount":1.09},{"nutrient":{"id":1004,"unitName":"g"},"amount":0.33},{"nutrient":{"id":1005,"unitName":"g"},"amount":22.84}],"foodPortions":[{"modifier":"medium (7\" to 7-7/8\" long)","amount":1,"gramWeight":118,"measureUnit":{"name":"undetermined"}}]}"#

    func testUSDAEdibleWeightAndHouseholdPortion() throws {
        let food = try USDALookup.record(Data(banana.utf8), expectedID: 173944)
        let weighed = try XCTUnwrap(food.label(amount: 150))
        let values = try XCTUnwrap(weighed.nutrition)
        XCTAssertEqual(values.calories, 133.5, accuracy: 0.000001)
        XCTAssertEqual(values.protein, 1.635, accuracy: 0.000001)
        XCTAssertEqual(values.carbs, 34.26, accuracy: 0.000001)
        XCTAssertEqual(values.fat, 0.495, accuracy: 0.000001)
        let medium = try XCTUnwrap(food.measures.first)
        XCTAssertEqual(medium.grams, 118)
        let byCount = try XCTUnwrap(food.label(amount: 2, measure: medium))
        let two = try XCTUnwrap(byCount.nutrition).scaled(by: try XCTUnwrap(Double(byCount.servings)))
        XCTAssertEqual(two.calories, 210.04, accuracy: 0.000001)
        XCTAssertEqual(weighed.sourceURL, food.source)
        XCTAssertNil(food.label(amount: 0))
    }

    func testNoInventedNutrientsOrWrongRecords() throws {
        XCTAssertThrowsError(try USDALookup.record(Data(banana.utf8), expectedID: 42))
        let missing = banana.replacingOccurrences(of: #""id":1003"#, with: #""id":9999"#)
        XCTAssertThrowsError(try USDALookup.record(Data(missing.utf8), expectedID: 173944))
        let wrongUnit = banana.replacingOccurrences(of: #""unitName":"kcal""#, with: #""unitName":"kJ""#)
        XCTAssertThrowsError(try USDALookup.record(Data(wrongUnit.utf8), expectedID: 173944))
    }

    func testOfflinePortionsAndWeightUnits() throws {
        let foods = ProduceFood.fruits + ProduceFood.vegetables
        XCTAssertEqual(Set(foods.map(\.id)).count, 40)
        for food in foods {
            XCTAssertEqual(try XCTUnwrap(food.label(amount: food.grams)).nutrition, food.nutrition)
            XCTAssertNil(food.label(amount: .nan))
        }
        let kg = WeightUnit.pounds.toKilograms(150)
        XCTAssertEqual(kg, 68.0388555, accuracy: 0.0000001)
        XCTAssertEqual(WeightUnit.pounds.display(kg), 150, accuracy: 0.0000001)
        XCTAssertEqual(WeightUnit.kilograms.display(kg), kg)
    }

    func testCivilDayAcrossTimeZones() throws {
        let stamp = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-01T12:00:00Z"))
        for id in ["America/Los_Angeles", "Pacific/Kiritimati", "Asia/Kolkata"] {
            let zone = try XCTUnwrap(TimeZone(identifier: id))
            let local = WeightDay.localDate(stamp, zone: zone)
            XCTAssertEqual(WeightDay.stamp(local, zone: zone), stamp)
        }
    }
}
