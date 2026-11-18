import XCTest

final class SummaryBillUITests: XCTestCase {
  func testSampleSummaryAsksForItemizedBill() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-MarshalSkipOnboarding"]
    app.launch()

    XCTAssertTrue(app.buttons["Use sample summary"].waitForExistence(timeout: 8))
    app.buttons["Use sample summary"].tap()

    let readBill = app.buttons["That's the whole bill"]
    let readPhone = app.buttons["Read on this phone"]
    XCTAssertTrue(
      readBill.waitForExistence(timeout: 8) || readPhone.waitForExistence(timeout: 1),
      "Expected the saved-pages screen after loading the sample summary."
    )
    if readBill.exists {
      readBill.tap()
    } else {
      readPhone.tap()
    }

    XCTAssertTrue(
      app.staticTexts["What kind of bill is this?"].waitForExistence(timeout: 90),
      "Expected bill-type confirmation after reading the summary photo."
    )
    if app.buttons["Summary statement"].exists {
      app.buttons["Summary statement"].tap()
    }
    app.buttons["Continue"].tap()

    // Summary pages often have no charge lines — land on results — or go through review first.
    let results = app.staticTexts["might be a billing mistake."]
    let reviewContinue = app.buttons["Continue"]
    if reviewContinue.waitForExistence(timeout: 8), !results.exists {
      // ZIP / line check
      reviewContinue.tap()
    }
    XCTAssertTrue(results.waitForExistence(timeout: 30))
    XCTAssertTrue(app.staticTexts["This is a summary bill."].waitForExistence(timeout: 5))

    let letters = app.buttons["See the letters"]
    let letter = app.buttons["See the letter"]
    XCTAssertTrue(
      letters.waitForExistence(timeout: 8) || letter.waitForExistence(timeout: 1),
      "Expected an itemized-request letter CTA."
    )
    if letters.exists {
      letters.tap()
    } else {
      letter.tap()
    }
    XCTAssertTrue(app.staticTexts["Itemized bill"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Share letter"].waitForExistence(timeout: 5))
  }
}
