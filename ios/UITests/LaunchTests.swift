import XCTest

final class LaunchTests: XCTestCase {
    func testLibraryIsVisibleOnLaunch() {
        let app = XCUIApplication()
        app.launch()
        let backToLibrary = app.navigationBars.buttons["Mediathek"]
        let importButton = app.navigationBars.buttons["library-import"]
        let libraryIsReady = NSPredicate { _, _ in importButton.exists || backToLibrary.exists }
        wait(for: [XCTNSPredicateExpectation(predicate: libraryIsReady, object: nil)], timeout: 8)
        let restoredMeet = backToLibrary.exists
        if restoredMeet { backToLibrary.tap() }
        XCTAssertTrue(importButton.waitForExistence(timeout: 5), "The library should offer file import")
        XCTAssertTrue(app.tables.descendants(matching: .any)["library-live"].firstMatch.exists)
        if !restoredMeet { XCTAssertTrue(app.staticTexts["Noch kein Wettkampf"].exists) }
    }

    func testMyStartsExpandsAndOpensProfile() throws {
        let app = XCUIApplication()
        app.launch()
        let share = app.buttons["Starts teilen"]
        guard share.waitForExistence(timeout: 8) else {
            throw XCTSkip("Import a sample meet and mark a swimmer with starts as your own first.")
        }
        let start = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "my-start-")).firstMatch
        XCTAssertTrue(start.exists)
        XCTAssertTrue(start.isHittable)
        if start.value as? String == "Ausgeklappt" { start.tap() }
        XCTAssertEqual(start.value as? String, "Eingeklappt")
        start.tap()
        XCTAssertEqual(start.value as? String, "Ausgeklappt")
        XCTAssertTrue(app.staticTexts["ABSCHNITT"].firstMatch.exists)
        start.tap()
        XCTAssertFalse(app.staticTexts["ABSCHNITT"].firstMatch.exists)

        let avatar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Profil:")).firstMatch
        avatar.tap()
        XCTAssertTrue(app.staticTexts["Eigenes Profil entfernen"].waitForExistence(timeout: 5))
    }

    func testFollowedResultsCanBeFilteredAndExpanded() throws {
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["Gefolgt"]
        guard tab.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with results first.") }
        tab.tap()
        let all = app.buttons["followed-filter-all"].firstMatch
        guard all.waitForExistence(timeout: 5) else {
            throw XCTSkip("Follow at least two swimmers with results in the imported meet.")
        }
        let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "followed-recent-"))
        let first = results.firstMatch
        XCTAssertTrue(first.exists)
        first.tap()
        XCTAssertEqual(first.value as? String, "Ausgeklappt")
        XCTAssertTrue(app.buttons["Startdetails →"].firstMatch.exists)
        first.tap()
        XCTAssertEqual(first.value as? String, "Eingeklappt")

        let filters = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@",
                                                        "followed-filter-", "followed-filter-all"))
        let swimmer = filters.firstMatch
        swimmer.tap()
        XCTAssertTrue(swimmer.isSelected)
        XCTAssertFalse(all.isSelected)
        XCTAssertTrue(results.firstMatch.exists)
        all.tap()
        XCTAssertTrue(all.isSelected)
    }

    func testHeatNavigationAndLaneSorting() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with heats first.") }
        schedule.tap()
        let event = app.tables.cells.firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        event.tap()
        let allHeats = app.buttons["Alle Läufe"].firstMatch
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))
        allHeats.tap()
        XCTAssertTrue(app.staticTexts["heats-title"].firstMatch.waitForExistence(timeout: 5))
        let first = app.tables.cells["heat-overview-1"].firstMatch
        guard first.waitForExistence(timeout: 5) else { throw XCTSkip("The first event must have heats.") }
        XCTAssertTrue(first.label.contains("Lauf 1 /"))
        XCTAssertTrue(first.label.contains("Bahn"))
        first.tap()
        let heading = app.staticTexts["heat-title"].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        XCTAssertTrue(heading.label.contains("Lauf 1 /"))
        XCTAssertFalse(app.buttons["heat-previous"].isEnabled)
        let timeSort = app.buttons.matching(NSPredicate(format: "label IN %@", ["Ergebnis", "Meldezeit"])).firstMatch
        XCTAssertTrue(timeSort.exists)
        timeSort.tap()
        XCTAssertTrue(timeSort.isSelected)
        let next = app.buttons["heat-next"]
        if next.isEnabled {
            next.tap()
            XCTAssertTrue(heading.label.contains("Lauf 2 /"))
            app.buttons["heat-previous"].tap()
            XCTAssertTrue(heading.label.contains("Lauf 1 /"))
        }
        app.buttons["Alle Läufe"].tap()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
    }

    func testSwimDetailOpensMeasuredComparison() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a completed meet first.") }
        schedule.tap()
        let event = app.tables.cells.firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 5))
        event.tap()
        let allHeats = app.buttons["Alle Läufe"].firstMatch
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))
        allHeats.tap()
        let heat = app.tables.cells["heat-overview-1"].firstMatch
        guard heat.waitForExistence(timeout: 5) else { throw XCTSkip("The first event needs heats.") }
        heat.tap()
        let lane = app.tables.cells.matching(NSPredicate(format:
            "identifier BEGINSWITH %@ AND label MATCHES %@", "heat-lane-", ".*Ergebnis [0-9]+:[0-9]+,[0-9]+.*")).firstMatch
        guard lane.waitForExistence(timeout: 5) else { throw XCTSkip("The first heat needs a valid result.") }
        lane.tap()
        XCTAssertTrue(app.staticTexts["swim-detail-event"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["swim-detail-result"].exists)
        XCTAssertTrue(app.buttons["Lauf öffnen"].exists)
        XCTAssertTrue(app.buttons["Schwimmerprofil"].exists)
        let compare = app.buttons["Mit anderem Lauf vergleichen"]
        let detail = app.scrollViews.firstMatch
        for _ in 0..<8 where !compare.isHittable { detail.swipeUp() }
        XCTAssertTrue(compare.isHittable)
        compare.tap()
        let partner = app.tables.cells.firstMatch
        guard partner.waitForExistence(timeout: 5) else { throw XCTSkip("The meet needs another timed swim of the same distance and stroke.") }
        partner.tap()
        XCTAssertTrue(app.navigationBars["Laufvergleich"].waitForExistence(timeout: 5))
        let point = app.descendants(matching: .any).matching(NSPredicate(format:
            "identifier BEGINSWITH %@", "comparison-split-")).firstMatch
        XCTAssertTrue(point.exists)
        XCTAssertTrue(point.label.contains("Differenz"))
    }

    func testZeitplanSectionFilterCanBeReset() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet first.") }
        schedule.tap()
        let count = app.staticTexts["schedule-count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        let total = count.label
        let sessions = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-session-"))
        let first = sessions.firstMatch
        guard first.exists else { throw XCTSkip("Import a meet with multiple sections.") }
        first.tap()
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(count.label.hasSuffix(" / \(total)"))
        let reset = app.buttons["schedule-reset"].firstMatch
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))
        XCTAssertEqual(count.label, total)
        XCTAssertFalse(first.isSelected)
    }

    func testSearchOffersProfileSetup() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-me", "ui-test-no-matching-swimmer"]
        app.launch()
        let search = app.tabBars.buttons["Suche"]
        guard search.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with swimmers first.") }
        search.tap()

        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.exists)
        let setup = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Mein Profil festlegen")).firstMatch
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        setup.tap()
        field.typeText("zzzznomatchzzzz")
        let swimmerScope = app.segmentedControls.buttons["Schwimmer"]
        XCTAssertTrue(swimmerScope.isSelected)
        let emptyResult = app.tables.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Keine Ergebnisse")).firstMatch
        XCTAssertTrue(emptyResult.waitForExistence(timeout: 5))
        XCTAssertFalse(setup.exists)
    }

    func testMeetTabsKeepTheirNavigation() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.tabBars.firstMatch
        let myStarts = tabs.buttons["Meine Starts"]
        guard myStarts.waitForExistence(timeout: 8) else {
            throw XCTSkip("Import a sample meet with events before running this smoke test.")
        }
        XCTAssertTrue(myStarts.isSelected)
        let following = tabs.buttons["Gefolgt"]
        let schedule = tabs.buttons["Zeitplan"]
        let search = tabs.buttons["Suche"]
        XCTAssertTrue(following.exists)
        XCTAssertTrue(schedule.exists)
        XCTAssertTrue(search.exists)

        schedule.tap()
        XCTAssertTrue(schedule.isSelected)
        let firstEvent = app.tables.cells.firstMatch
        XCTAssertTrue(firstEvent.waitForExistence(timeout: 5))
        firstEvent.tap()
        let allHeats = app.buttons["Alle Läufe"].firstMatch
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))
        allHeats.tap()
        let library = app.navigationBars.buttons["Mediathek"]
        XCTAssertTrue(library.waitForNonExistence(timeout: 5), "Opening an event should push a detail in the schedule tab")
        following.tap()
        XCTAssertTrue(library.waitForExistence(timeout: 5))
        schedule.tap()
        XCTAssertTrue(library.waitForNonExistence(timeout: 5), "Returning to the schedule tab should preserve its detail")

        search.tap()
        XCTAssertTrue(app.searchFields.firstMatch.exists)
        library.tap()
        XCTAssertTrue(app.navigationBars.buttons["library-import"].waitForExistence(timeout: 5))
        let savedMeet = app.tables.descendants(matching: .any)["library-meet"].firstMatch
        XCTAssertTrue(savedMeet.exists)
        savedMeet.swipeLeft()
        XCTAssertTrue(app.buttons["Teilen"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Löschen"].exists)
    }

    func testZeitplanExpansionAndTotalResultsFlow() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a completed meet first.") }
        schedule.tap()
        XCTAssertTrue(app.staticTexts["schedule-count"].firstMatch.waitForExistence(timeout: 5))

        let shot1 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot1.name = "01-schedule-collapsed.png"
        shot1.lifetime = .keepAlways
        add(shot1)

        let firstEvent = app.tables.cells.firstMatch
        XCTAssertTrue(firstEvent.waitForExistence(timeout: 5))
        firstEvent.tap()

        let totalResults = app.buttons["Gesamtergebnis"].firstMatch
        let allHeats = app.buttons["Alle Läufe"].firstMatch
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))

        let shot2 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot2.name = "02-schedule-expanded.png"
        shot2.lifetime = .keepAlways
        add(shot2)

        guard totalResults.exists else { throw XCTSkip("First event needs results.") }
        totalResults.tap()
        XCTAssertTrue(app.navigationBars["Gesamtergebnis"].waitForExistence(timeout: 5))

        let shot3 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot3.name = "03-total-results-open.png"
        shot3.lifetime = .keepAlways
        add(shot3)

        let secondChip = app.scrollViews.buttons.element(boundBy: 1)
        if secondChip.exists && secondChip.isHittable {
            secondChip.tap()
            sleep(1)
            let shot4 = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot4.name = "04-total-results-filtered.png"
            shot4.lifetime = .keepAlways
            add(shot4)
        }
    }
}
