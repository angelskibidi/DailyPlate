import Foundation
import XCTest
@testable import DailyPlateCore

final class LookupTests: XCTestCase {
    func testUnexpectedResponsesPreserveExactBody() {
        for (status, raw) in [(429, "rate limited"), (502, "<html>proxy error</html>"),
                              (200, "{}"), (200, #"{"status":1}"#), (200, #"{"status":2}"#),
                              (404, "<html>wrong route</html>"),
                              (200, #"{"status":1,"product":{"nutriments":{"fat_100g":"oops"}}}"#)] {
            let bytes = Data(raw.utf8)
            XCTAssertThrowsError(try ProductLookup.decode(bytes, status: status, code: "12345678")) { error in
                guard let failure = error as? LookupFailure,
                      case let .unexpected(actual, body, _) = failure else { return XCTFail("\(error)") }
                XCTAssertEqual(actual, status)
                XCTAssertEqual(body, bytes)
            }
        }
    }

    func testNotFound() {
        for code in [200, 404] {
            XCTAssertThrowsError(try ProductLookup.decode(Data(#"{"status":0}"#.utf8), status: code, code: "12345678")) { error in
                guard let failure = error as? LookupFailure, case .missing = failure else { return XCTFail("\(error)") }
            }
        }
    }

    func testNumericRoundTripAndInvalidValues() {
        XCTAssertEqual(FoodForm.number(String(0.00001)), 0.00001)
        XCTAssertEqual(FoodForm.number("١٫٥", locale: Locale(identifier: "ar_EG")), 1.5)
        for text in ["1.2.3", "NaN", "1e999", "-4", "0x20", "1e", "1,000"] {
            XCTAssertNil(FoodForm.number(text, locale: Locale(identifier: "en_US")), text)
        }
    }

    func testFallbackRequiresAnExplicitAmount() throws {
        let data = Data(#"{"status":1,"product":{"product_name":"Cereal","serving_size":"40 g","nutriments":{"energy-kcal_100g":400,"fat_100g":5,"carbohydrates_100g":70,"proteins_100g":10}}}"#.utf8)
        var form = try ProductLookup.decode(data, status: 200, code: "12345678")
        XCTAssertFalse(form.valid)
        form.servings = "0.4"
        XCTAssertTrue(form.valid)
        XCTAssertEqual(try XCTUnwrap(form.nutrition).scaled(by: 0.4).calories, 160)
    }

    func testLocalHTTPFlow() async throws {
        guard let address = ProcessInfo.processInfo.environment["DAILYPLATE_FIXTURE_URL"],
              let endpoint = URL(string: address) else { throw XCTSkip("Run Tools/test_lookup.py for the local HTTP test.") }
        let form = try await ProductLookup.fetch("012345678905", at: endpoint)
        XCTAssertTrue(form.valid)
        XCTAssertEqual(form.portion, "40 g")
        XCTAssertEqual(form.nutrition?.calories, 160)
        for (code, expected) in [("12345670", 404), ("12345671", 429), ("12345672", 200), ("12345673", 503)] {
            do {
                _ = try await ProductLookup.fetch(code, at: endpoint)
                XCTFail("Expected failure for \(code)")
            } catch let failure as LookupFailure {
                switch failure {
                case .missing: XCTAssertEqual(expected, 404)
                case .unexpected(let status, let body, _):
                    XCTAssertEqual(status, expected)
                    XCTAssertFalse(body.isEmpty)
                default: XCTFail("\(failure)")
                }
            }
        }
    }
}
