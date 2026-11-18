import XCTest

final class SampleFlowUITests: XCTestCase {
  func testSeeASampleShowsResults() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-MarshalSkipOnboarding"]
    app.launch()

    XCTAssertTrue(app.buttons["Export archive"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Import archive"].exists)
    XCTAssertTrue(app.buttons["Use sample photos"].exists)

    let sample = app.buttons["See a sample"]
    XCTAssertTrue(sample.waitForExistence(timeout: 5))
    sample.tap()

    let continueButton = app.buttons["Continue"]
    XCTAssertTrue(continueButton.waitForExistence(timeout: 10), "Expected the line-check screen for the sample bill.")
    continueButton.tap()

    let letters = app.buttons["See the letters"]
    let letter = app.buttons["See the letter"]
    let found = letters.waitForExistence(timeout: 10) || letter.waitForExistence(timeout: 1)
    XCTAssertTrue(found, "Expected a letter CTA after the sample bill ran.")

    XCTAssertTrue(app.staticTexts["might be a billing mistake."].exists)
    XCTAssertTrue(app.staticTexts["Price check"].waitForExistence(timeout: 2))
    XCTAssertTrue(app.staticTexts["ZIP 98101"].exists)
    XCTAssertTrue(
      app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "typical local estimate")).firstMatch
        .waitForExistence(timeout: 2),
      "Expected a typical local estimate on the sample CT line."
    )
    XCTAssertTrue(app.staticTexts["Next steps"].waitForExistence(timeout: 2))
    XCTAssertTrue(app.buttons["Add facts"].exists)
    XCTAssertTrue(app.buttons["Add a later envelope"].exists)

    app.buttons["Back"].tap()
    XCTAssertTrue(app.staticTexts["Your case"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["See findings"].exists)
  }
}
