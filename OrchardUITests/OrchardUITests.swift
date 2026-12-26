import XCTest

final class OrchardUITests: XCTestCase {
    private var dataDirectory: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        dataDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrchardUITests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        // Tests work in memory. A file here would have replaced the saved tags of an Orchard
        // that's installed on this Mac.
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dataDirectory.path), [])
        try FileManager.default.removeItem(at: dataDirectory)
    }

    @MainActor
    private func launchApp(windows: String = "standard") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing"]
        app.launchEnvironment = [
            "ORCHARD_DATA_DIRECTORY": dataDirectory.path,
            "ORCHARD_SAMPLE_WINDOWS": windows,
        ]
        app.launch()
        addTeardownBlock { app.terminate() }
        return app
    }

    @MainActor
    private func waitForDisappearance(of element: XCUIElement) -> Bool {
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: element
        )
        return XCTWaiter.wait(for: [gone], timeout: 5) == .completed
    }

    @MainActor
    func testWindowsAreFoundFromTheKeyboard() throws {
        let menu = launchApp().windows["Orchard UI Tests"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))

        let activeRow = menu.buttons["window-row-ui-active"]
        let finderRow = menu.buttons["window-row-ui-finder"]
        XCTAssertEqual(activeRow.label, "Hello, Orchard, green tag, GitHub Copilot, active window")
        XCTAssertEqual(finderRow.label, "Documents, Finder")
        XCTAssertLessThan(activeRow.frame.minY, finderRow.frame.minY)

        let search = menu.textFields["window-search"]
        XCTAssertEqual(search.placeholderValue, "Find a window")
        search.click()
        search.typeText("zzz")
        XCTAssertTrue(menu.staticTexts["No windows match “zzz”"].waitForExistence(timeout: 5))
        search.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(activeRow.waitForExistence(timeout: 5))

        search.typeText("find")
        XCTAssertTrue(waitForDisappearance(of: activeRow))
        XCTAssertTrue(finderRow.isSelected)

        // Focusing a window closes the menu.
        search.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(waitForDisappearance(of: menu))
    }

    @MainActor
    func testTagIsAddedColoredAndRemoved() throws {
        let menu = launchApp().windows["Orchard UI Tests"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let row = menu.buttons["window-row-ui-finder"]
        let search = menu.textFields["window-search"]
        let title = menu.textFields["tag-title"]

        search.click()
        search.typeText("documents")
        search.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Receipts")
        menu.buttons["Purple"].click()
        // Longer than the refresh interval, which must not disturb the title being typed.
        Thread.sleep(forTimeInterval: 2.5)
        title.typeText(" 2026\r")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "Receipts 2026, purple tag, Finder · Documents")

        search.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        menu.buttons["Remove Tag"].click()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(row.label, "Documents, Finder")
    }

    @MainActor
    func testEditingAnotherTagSavesTheFirst() throws {
        let menu = launchApp().windows["Orchard UI Tests"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        let search = menu.textFields["window-search"]
        let title = menu.textFields["tag-title"]
        let finderRow = menu.buttons["window-row-ui-finder"]

        search.click()
        search.typeKey(.downArrow, modifierFlags: [])
        search.typeKey(.downArrow, modifierFlags: [])
        search.typeKey("e", modifierFlags: .command)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("First")
        menu.buttons["edit-tag-ui-active"].click()
        XCTAssertTrue(finderRow.waitForExistence(timeout: 5))
        XCTAssertEqual(finderRow.label, "First, green tag, Finder · Documents")

        title.typeText("Second\r")
        let activeRow = menu.buttons["window-row-ui-active"]
        XCTAssertTrue(activeRow.waitForExistence(timeout: 5))
        XCTAssertEqual(activeRow.label, "Second, green tag, GitHub Copilot, active window")
    }

    /// The other tests show the menu in a window. This one opens it from the menu bar, where the
    /// system decides what has the keyboard and how the menu closes.
    @MainActor
    func testMenuBarMenuClosesAfterChoosingAWindow() throws {
        let app = launchApp()
        let testWindow = app.windows["Orchard UI Tests"]
        XCTAssertTrue(testWindow.waitForExistence(timeout: 5))
        testWindow.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(waitForDisappearance(of: testWindow))

        let menuBarItem = app.statusItems.firstMatch
        let search = app.textFields["window-search"]
        menuBarItem.click()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        // Typing fails unless the field already has the keyboard.
        search.typeText("documents\r")
        XCTAssertTrue(waitForDisappearance(of: search))

        menuBarItem.click()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "")
        XCTAssertEqual(
            app.buttons["window-row-ui-finder"].label,
            "Documents, Finder, active window"
        )
        search.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitForDisappearance(of: search))
    }

    @MainActor
    func testAccessibilityAccessComesBeforeWindows() throws {
        let menu = launchApp(windows: "denied").windows["Orchard UI Tests"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertFalse(menu.textFields["window-search"].exists)
        menu.buttons["Open Accessibility Settings"].click()
        XCTAssertTrue(menu.buttons["window-row-ui-active"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testIdentityInspectorShowsActiveWindow() throws {
        let app = launchApp()
        let menu = app.windows["Orchard UI Tests"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.descendants(matching: .any)["more"].click()
        app.menuItems["Inspect Window Identity"].click()

        let inspector = app.windows["Window Identity"]
        XCTAssertTrue(inspector.waitForExistence(timeout: 5))
        XCTAssertTrue(inspector.staticTexts["Live window only"].exists)
        XCTAssertTrue(inspector.staticTexts["Hello, Orchard"].exists)
        XCTAssertTrue(inspector.staticTexts["ui-active"].exists)
        XCTAssertTrue(inspector.staticTexts["Recent identity decisions"].exists)
    }

    @MainActor
    func testLaunchPerformance() throws {
        let environment = ["ORCHARD_DATA_DIRECTORY": dataDirectory.path]
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launchArguments = ["--ui-testing"]
            app.launchEnvironment = environment
            app.launch()
        }
    }
}
