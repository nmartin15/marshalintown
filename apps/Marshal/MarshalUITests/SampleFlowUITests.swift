import XCTest

final class SampleFlowUITests: XCTestCase {
  func testSeeASampleShowsResults() throws {
    let app = XCUIApplication()
    app.launch()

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
    XCTAssertTrue(app.buttons["Add a later envelope"].exists)
  }
}
