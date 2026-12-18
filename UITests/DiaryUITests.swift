import XCTest

final class DiaryUITests: XCTestCase {
    func testManualFallbackSaveAndRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["DAILYPLATE_UI_TEST_STORE"] = UUID().uuidString
        app.launch()
        app.buttons["diary.add"].tap()
        let save = app.buttons["Save"]
        XCTAssertFalse(save.isEnabled)
        let name = app.textFields["Name"]
        name.tap()
        name.typeText("Fixture yogurt")
        app.buttons["Find by barcode"].tap()
        app.buttons["Enter label manually"].tap()
        XCTAssertEqual(name.value as? String, "Fixture yogurt")
        for (label, value) in [("Calories (kcal)", "120"), ("Protein (g)", "16"),
                               ("Carbs (g)", "8"), ("Fat (g)", "2")] {
            let field = app.textFields[label]
            field.tap()
            field.typeText(value)
        }
        XCTAssertTrue(save.isEnabled)
        save.tap()
        let total = app.staticTexts["diary.energy"]
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("120") || (total.value as? String)?.contains("120") == true)
        app.terminate()
        app.launch()
        XCTAssertTrue(total.waitForExistence(timeout: 5))
        XCTAssertTrue(total.label.contains("120") || (total.value as? String)?.contains("120") == true)
    }
}
