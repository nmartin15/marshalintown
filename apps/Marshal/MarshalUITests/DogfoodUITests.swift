import XCTest

/// End-to-end dogfood without a human or real PHI: bundled fake bill + EOB through Vision.
final class DogfoodUITests: XCTestCase {
  func testBundledPhotosThroughFindingsLettersAndCaseHome() throws {
    let app = XCUIApplication()
    app.launchArguments = ["-MarshalSkipOnboarding"]
    app.launch()

    XCTAssertTrue(app.buttons["Use sample photos"].waitForExistence(timeout: 8))
    app.buttons["Use sample photos"].tap()

    let readBill = app.buttons["That's the whole bill"]
    let readPhone = app.buttons["Read on this phone"]
    let readReady = readBill.waitForExistence(timeout: 8) || readPhone.waitForExistence(timeout: 1)
    XCTAssertTrue(readReady, "Expected the saved-pages screen after loading sample photos.")
    if readBill.exists {
      readBill.tap()
    } else {
      readPhone.tap()
    }

    confirmBillKindIfNeeded(app)
    let continueButton = app.buttons["Continue"]
    XCTAssertTrue(
      continueButton.waitForExistence(timeout: 90),
      "Vision should group charge lines from the bundled fake bill."
    )
    continueButton.tap()

    XCTAssertTrue(app.staticTexts["might be a billing mistake."].waitForExistence(timeout: 30))
    XCTAssertTrue(app.buttons["Add a later envelope"].waitForExistence(timeout: 5))
    app.buttons["Add a later envelope"].tap()

    XCTAssertTrue(app.buttons["Use sample EOB photo"].waitForExistence(timeout: 5))
    app.buttons["Use sample EOB photo"].tap()

    let readEobBill = app.buttons["That's the whole bill"]
    let readEobPhone = app.buttons["Read on this phone"]
    let eobReady = readEobBill.waitForExistence(timeout: 8) || readEobPhone.waitForExistence(timeout: 1)
    XCTAssertTrue(eobReady, "Expected the saved-pages screen after loading the sample EOB.")
    if readEobBill.exists {
      readEobBill.tap()
    } else {
      readEobPhone.tap()
    }

    confirmBillKindIfNeeded(app)
    let continueEob = app.buttons["Continue"]
    if continueEob.waitForExistence(timeout: 90) {
      continueEob.tap()
    } else {
      XCTAssertTrue(
        app.staticTexts["might be a billing mistake."].waitForExistence(timeout: 30),
        "After EOB read, expected review Continue or results."
      )
    }

    XCTAssertTrue(app.staticTexts["might be a billing mistake."].waitForExistence(timeout: 30))

    let match = app.buttons["Match EOB lines"]
    if match.waitForExistence(timeout: 5) {
      match.tap()
      XCTAssertTrue(app.staticTexts["Match lines"].waitForExistence(timeout: 8))
      if app.buttons["Accept clear matches"].waitForExistence(timeout: 3) {
        app.buttons["Accept clear matches"].tap()
      }
      app.buttons["Back"].tap()
      XCTAssertTrue(app.staticTexts["might be a billing mistake."].waitForExistence(timeout: 8))
    }

    let letters = app.buttons["See the letters"]
    let letter = app.buttons["See the letter"]
    XCTAssertTrue(
      letters.waitForExistence(timeout: 8) || letter.waitForExistence(timeout: 1),
      "Expected letter CTA after dogfood analysis."
    )
    if letters.exists {
      letters.tap()
    } else {
      letter.tap()
    }
    XCTAssertTrue(app.buttons["Share letter"].waitForExistence(timeout: 5))
    app.buttons["Back"].tap()

    app.buttons["Back"].tap()
    XCTAssertTrue(app.staticTexts["Your case"].waitForExistence(timeout: 8))
    XCTAssertTrue(app.staticTexts["Explanation of benefits"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["See findings"].exists)

    app.buttons["Home"].tap()
    XCTAssertTrue(app.buttons["Open your case"].waitForExistence(timeout: 5))
    app.buttons["Open your case"].tap()
    XCTAssertTrue(app.staticTexts["Your case"].waitForExistence(timeout: 8))
    app.buttons["See findings"].tap()
    XCTAssertTrue(app.staticTexts["might be a billing mistake."].waitForExistence(timeout: 15))
  }

  func testOnboardingSkipReachesHome() throws {
    let app = XCUIApplication()
    app.launch()

    if app.buttons["Skip for now"].waitForExistence(timeout: 5) {
      app.buttons["Skip for now"].tap()
    }
    XCTAssertTrue(app.buttons["See a sample"].waitForExistence(timeout: 8))
    XCTAssertTrue(app.buttons["Use sample photos"].exists)
    XCTAssertTrue(app.buttons["Use sample summary"].exists)
  }
}

private func confirmBillKindIfNeeded(_ app: XCUIApplication) {
  if app.staticTexts["What kind of bill is this?"].waitForExistence(timeout: 90) {
    if app.buttons["Itemized bill"].exists {
      app.buttons["Itemized bill"].tap()
    }
    app.buttons["Continue"].tap()
  }
}
