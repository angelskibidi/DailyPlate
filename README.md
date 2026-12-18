# Daily Plate

Daily Plate is a SwiftUI food and weight diary for iPhone and Mac. Weigh a piece of fruit, scan a packaged food, or enter a label by hand. The diary tracks daily calories and macros alongside a weight chart. Meals, photos, and weigh-ins stay on the device.

**Built with** Swift · SwiftUI · SwiftData · Swift Charts · VisionKit

## A portion you can check

[USDA’s raw banana record](https://fdc.nal.usda.gov/food-details/173944/nutrients) lists **89 kcal per 100 g** and **118 g for a medium banana**. Entering **150 g** gives **133.5 kcal** in the portion preview. Choosing **two medium bananas** uses the record’s own serving weight: `2 × 118 × 89 / 100 = 210.04 kcal`. The food editor keeps a link to the source, so the calculation can be checked later.

[Portion calculation](Core/ProduceFood.swift) · [Regression test using the USDA record](Tests/ProduceWeightTests.swift)

## Logging food

| What you have | How Daily Plate handles it |
| --- | --- |
| Loose produce | Search USDA FoodData Central by name, choose the variety and preparation, then enter edible grams or a household portion from that record. An offline catalog covers 40 raw fruits and vegetables using FDA portions. |
| A packaged food | Scan the barcode on a supported iPhone or type the digits on either platform. Lookup checks the local diary first, then Open Food Facts. You can review the serving size and nutrients before saving. |
| A nutrition label | Enter values per serving and how much you ate. Fractional servings work offline. Recent foods can be reused, and a meal can include a photo. |

The **Weight** tab shows dated weigh-ins over 30 days, 90 days, or the full history. Each calendar day has one entry. Logging another weight for the same date asks before replacing it.

## Engineering decisions

- **Missing nutrients stay unknown.** The [USDA client](Core/USDALookup.swift) checks the record ID, nutrient IDs, and units before accepting a result. A missing fat value and a reported zero mean different things. The [barcode tests](Tests/LookupTests.swift) also distinguish a missing product from a malformed server response.
- **Weight has one stored unit.** [WeightRecord](Core/WeightRecord.swift) stores kilograms and a normalized calendar day. Switching to pounds changes the display. The [tests](Tests/ProduceWeightTests.swift) exercise unit conversion and calendar dates across time zones.
- **Network requests are limited to food lookup.** USDA receives search terms and selected record IDs. Open Food Facts receives a barcode when an online lookup is needed. Meal photos and weight history are stored locally with SwiftData. Mac and iPhone maintain separate diaries.

## Run locally

Open **DailyPlate.xcodeproj** in Xcode 15 or later. Select the **DailyPlate** scheme, choose **My Mac** (macOS 14+) or an iPhone simulator (iOS 17+), and press **⌘R**. To test the camera scanner, select a connected iPhone and your development team under **Signing & Capabilities**.

## Tests

| Command | What it exercises |
| --- | --- |
| `python3 Tools/test_lookup.py` on Mac | Starts a loopback barcode service on an unused port and runs the Swift package tests, including HTTP error cases and diary persistence. |
| `swift test` on Mac | Runs the package suite independently. The local HTTP integration test skips when the fixture service is absent. |
| **⌘U** in Xcode | Runs the [UI test](UITests/DiaryUITests.swift) that enters a meal, returns from barcode lookup, saves, and verifies the calorie total after relaunch. |

## Data sources and limits

Produce search uses the [USDA FoodData Central API](https://fdc.nal.usda.gov/api-guide/). This build uses USDA’s public demonstration key, which has a shared-IP request limit. A public release should use a registered key behind a caching service. The [FDA offline portions](https://www.fda.gov/food/nutrition-food-labeling-and-critical-foods/nutrition-information-raw-fruits-vegetables-and-fish) use rounded label values. Packaged-food data comes from [Open Food Facts](https://world.openfoodfacts.org/data) under the Open Database License.
