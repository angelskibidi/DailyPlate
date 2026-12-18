#if canImport(SwiftData)
import Foundation
import SwiftData
import XCTest
@testable import DailyPlateCore

final class DiaryStorageTests: XCTestCase {
    @MainActor
    func testSaveReopenEditAndDelete() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let config = ModelConfiguration(url: directory.appendingPathComponent("diary.store"), cloudKitDatabase: .none)
        func openStore() throws -> ModelContainer {
            try ModelContainer(for: DiaryEntry.self, configurations: config)
        }
        let form = FoodForm(name: " Yogurt ", portion: "170 g", calories: "120", protein: "16",
                            carbs: "8", fat: "2", servings: "1.5", barcode: "012345678905")
        let values = try XCTUnwrap(form.nutrition)
        do {
            let container = try openStore()
            for date in ["2026-12-15", "2026-12-16"] {
                let entry = DiaryEntry(day: date)
                entry.update(meal: .breakfast, form: form, values: values, amount: 1.5, photo: nil)
                container.mainContext.insert(entry)
            }
            try container.mainContext.save()
        }
        let today = FetchDescriptor<DiaryEntry>(predicate: #Predicate { $0.day == "2026-12-16" })
        do {
            let container = try openStore()
            let entries = try container.mainContext.fetch(today)
            XCTAssertEqual(entries.count, 1)
            let saved = try XCTUnwrap(entries.first)
            XCTAssertEqual(saved.name, "Yogurt")
            XCTAssertEqual(saved.total, Nutrition(calories: 180, protein: 24, carbs: 12, fat: 3))
            XCTAssertEqual(FoodForm.number(saved.form.servings), 1.5)
            saved.update(meal: .snack, form: saved.form, values: values, amount: 0.5, photo: nil)
            try container.mainContext.save()
        }
        do {
            let container = try openStore()
            let entry = try XCTUnwrap(container.mainContext.fetch(today).first)
            XCTAssertEqual(entry.total.calories, 60)
            XCTAssertEqual(entry.meal, Meal.snack.rawValue)
            container.mainContext.delete(entry)
            try container.mainContext.save()
        }
        let reopened = try ModelContainer(for: DiaryEntry.self, WeightRecord.self, configurations: config)
        XCTAssertEqual(try reopened.mainContext.fetchCount(today), 0)
        XCTAssertEqual(try reopened.mainContext.fetchCount(FetchDescriptor<DiaryEntry>()), 1)
        let stamp = WeightDay.stamp(.now)
        reopened.mainContext.insert(WeightRecord(day: stamp, kilograms: 70.25))
        try reopened.mainContext.save()
        let fresh = ModelContext(reopened)
        let saved = try XCTUnwrap(fresh.fetch(FetchDescriptor<WeightRecord>()).first)
        XCTAssertEqual(saved.kilograms, 70.25)
        XCTAssertEqual(saved.day, stamp)
        saved.kilograms = 70.5
        try fresh.save()
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<WeightRecord>()), 1)
        fresh.delete(saved)
        try fresh.save()
        XCTAssertEqual(try fresh.fetchCount(FetchDescriptor<WeightRecord>()), 0)
    }
}
#endif
