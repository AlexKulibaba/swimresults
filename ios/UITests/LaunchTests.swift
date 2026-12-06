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

    func testLibraryImportMenuOpensShareSnapshot() {
        let app = XCUIApplication()
        app.launch()
        let backToLibrary = app.navigationBars.buttons["Mediathek"]
        let importButton = app.navigationBars.buttons["library-import"]
        let libraryIsReady = NSPredicate { _, _ in importButton.exists || backToLibrary.exists }
        wait(for: [XCTNSPredicateExpectation(predicate: libraryIsReady, object: nil)], timeout: 8)
        if backToLibrary.exists { backToLibrary.tap() }
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        importButton.tap()
        XCTAssertTrue(app.buttons["Datei wählen (.lxf, .lef, .json)"].waitForExistence(timeout: 5))
        app.buttons["Link / Webseite importieren …"].tap()
        let alert = app.alerts["Link / Webseite importieren"]
        let field = alert.textFields["library-import-url"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let json = #"{"v":1,"m":"Snapshot Probe Meet","s":"Zoë Müller","k":"ui-test-snapshot","e":[{"d":"2026-11-12","t":"08:05","n":"200m Schmetterling"}]}"#
        let encoded = Data(json.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        field.typeText("swimresults://s#u1.\(encoded)")
        alert.buttons["Importieren"].tap()
        XCTAssertTrue(app.staticTexts["Geteilte Starts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Zoë Müller"].exists)
        XCTAssertTrue(app.staticTexts["200m Schmetterling"].exists)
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
        let entry = app.staticTexts["swim-progression-entry"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.label.hasPrefix("Meldung"))
        XCTAssertFalse(app.staticTexts["swim-drawer-section"].exists)
        XCTAssertFalse(start.label.contains("·"))
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Meine Starts – expanded drawer"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        let scope = app.buttons["swim-progression-scope"].firstMatch
        if scope.exists {
            let openEntry = entry.label
            XCTAssertEqual(scope.value as? String, "Offen")
            scope.tap()
            let ageGroup = scope.value as? String
            XCTAssertNotNil(ageGroup)
            XCTAssertNotEqual(ageGroup, "Offen")
            if openEntry.hasSuffix(", Offen") {
                XCTAssertTrue(entry.label.hasSuffix(", \(ageGroup ?? "")"))
            }
            start.tap()
            XCTAssertFalse(entry.exists)
            start.tap()
            XCTAssertEqual(scope.value as? String, ageGroup)
            scope.tap()
            XCTAssertEqual(scope.value as? String, "Offen")
            XCTAssertEqual(entry.label, openEntry)
        }
        start.tap()
        XCTAssertFalse(entry.exists)

        let avatar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Profil:")).firstMatch
        avatar.tap()
        let options = app.navigationBars.buttons["Weitere Optionen"].firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Eigenes Profil entfernen"].firstMatch.waitForExistence(timeout: 5))
    }

    func testFollowedResultsCanBeFilteredAndExpanded() throws {
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["Gefolgt"]
        guard tab.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with results first.") }
        tab.tap()
        let filters = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@ AND label MATCHES %@",
                                                        "followed-filter-", "followed-filter-all", ".* [1-9][0-9]*"))
        guard filters.firstMatch.waitForExistence(timeout: 5), filters.count >= 2 else {
            throw XCTSkip("Follow at least two swimmers or clubs with results in the imported meet.")
        }
        XCTAssertFalse(app.buttons["followed-filter-all"].exists)
        let firstScope = app.buttons[filters.element(boundBy: 0).identifier]
        let secondScope = app.buttons[filters.element(boundBy: 1).identifier]
        let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "followed-recent-"))
        let first = results.firstMatch
        XCTAssertTrue(first.exists)
        first.tap()
        XCTAssertEqual(first.value as? String, "Ausgeklappt")
        XCTAssertTrue(app.buttons["swim-drawer-swim"].firstMatch.exists)
        first.tap()
        XCTAssertEqual(first.value as? String, "Eingeklappt")

        firstScope.tap()
        XCTAssertTrue(firstScope.isSelected)
        secondScope.tap()
        XCTAssertTrue(firstScope.isSelected)
        XCTAssertTrue(secondScope.isSelected)
        firstScope.tap()
        XCTAssertFalse(firstScope.isSelected)
        XCTAssertTrue(secondScope.isSelected)
        firstScope.tap()
        let filteredStart = results.firstMatch
        XCTAssertTrue(filteredStart.exists)
        if filteredStart.value as? String != "Ausgeklappt" { filteredStart.tap() }
        XCTAssertEqual(filteredStart.value as? String, "Ausgeklappt")
        let profile = app.buttons["swim-drawer-profile"].firstMatch
        XCTAssertTrue(profile.exists)
        XCTAssertGreaterThanOrEqual(profile.frame.height + 0.001, 44)
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "Gefolgt – expanded filtered drawer"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let reset = app.buttons["followed-reset"]
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))
        XCTAssertFalse(firstScope.isSelected)
        XCTAssertFalse(secondScope.isSelected)
    }

    func testExpandedFollowedSwimShowsProgressionAndOpensTotalResults() throws {
        let app = XCUIApplication()
        app.launch()
        let tab = app.tabBars.buttons["Gefolgt"]
        guard tab.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with results first.") }
        tab.tap()
        let start = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "followed-recent-")).firstMatch
        guard start.waitForExistence(timeout: 5) else { throw XCTSkip("Follow a swimmer with a completed start first.") }
        if start.value as? String != "Ausgeklappt" { start.tap() }
        let entry = app.staticTexts["swim-progression-entry"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.label.hasPrefix("Meldung"))
        let round = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "swim-progression-round-")).firstMatch
        XCTAssertTrue(round.exists)
        let placement = app.buttons["swim-drawer-total-results"].firstMatch
        XCTAssertTrue(placement.exists)
        placement.tap()
        XCTAssertTrue(app.navigationBars["Gesamtergebnis"].waitForExistence(timeout: 5))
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
        let allHeats = scheduleHeatAction(app)
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))
        guard allHeats.identifier == "schedule-all-heats" else { throw XCTSkip("The first event needs multiple heats.") }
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
        let allHeats = scheduleHeatAction(app)
        XCTAssertTrue(allHeats.waitForExistence(timeout: 5))
        let opensOverview = allHeats.identifier == "schedule-all-heats"
        allHeats.tap()
        if opensOverview {
            let heat = app.tables.cells["heat-overview-1"].firstMatch
            guard heat.waitForExistence(timeout: 5) else { throw XCTSkip("The first event needs heats.") }
            heat.tap()
        }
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

    func testZeitplanDayFiltersCanBeCombinedAndReset() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet first.") }
        schedule.tap()
        let count = app.staticTexts["schedule-count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5))
        let total = count.label
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-day-"))
        guard days.count >= 2 else { throw XCTSkip("Import a meet spanning multiple days.") }
        let first = days.element(boundBy: 0)
        let second = days.element(boundBy: 1)
        XCTAssertFalse(first.label.hasPrefix("Abschn."))
        XCTAssertFalse(first.isSelected)
        first.tap()
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(count.label.hasSuffix(" / \(total)"))
        let firstDayCount = Int(count.label.components(separatedBy: " / ")[0]) ?? 0
        second.tap()
        XCTAssertTrue(first.isSelected)
        XCTAssertTrue(second.isSelected)
        XCTAssertGreaterThan(Int(count.label.components(separatedBy: " / ")[0]) ?? 0, firstDayCount)
        first.tap()
        XCTAssertFalse(first.isSelected)
        XCTAssertTrue(second.isSelected)
        let reset = app.buttons["schedule-reset"].firstMatch
        reset.tap()
        XCTAssertTrue(reset.waitForNonExistence(timeout: 5))
        XCTAssertEqual(count.label, total)
        XCTAssertFalse(first.isSelected)
        XCTAssertFalse(second.isSelected)
    }

    func testSingleHeatFinalOpensDirectlyFromScheduleAndSearch() throws {
        let app = XCUIApplication()
        app.launch()
        let schedule = app.tabBars.buttons["Zeitplan"]
        guard schedule.waitForExistence(timeout: 8) else { throw XCTSkip("Import a meet with single-heat finals.") }
        schedule.tap()
        let finals = app.buttons["schedule-round-FIN"]
        guard finals.waitForExistence(timeout: 5) else { throw XCTSkip("Import a meet with finals.") }
        finals.tap()
        let events = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "schedule-event-"))
        let direct = app.buttons["schedule-single-heat"]
        var eventNumber: String?
        for event in events.allElementsBoundByIndex where event.isHittable {
            event.tap()
            if direct.exists {
                eventNumber = event.label.components(separatedBy: ", ").first
                break
            }
        }
        guard let eventNumber else { throw XCTSkip("A single-heat final must be visible among the first finals.") }
        XCTAssertFalse(app.buttons["schedule-all-heats"].exists)
        direct.tap()
        assertSingleHeatDetail(app)

        app.tabBars.buttons["Suche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(eventNumber)
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(eventNumber) ·")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.tap()
        assertSingleHeatDetail(app)
    }

    private func assertSingleHeatDetail(_ app: XCUIApplication) {
        let title = app.staticTexts["heat-title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.label.hasSuffix("/ 1"))
        XCTAssertFalse(app.staticTexts["heats-title"].exists)
        XCTAssertFalse(app.buttons["Alle Läufe"].exists)
        XCTAssertFalse(app.buttons["heat-previous"].exists)
        XCTAssertFalse(app.buttons["heat-next"].exists)
    }

    private func scheduleHeatAction(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier IN %@", ["schedule-all-heats", "schedule-single-heat"])).firstMatch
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
        XCTAssertFalse(swimmerScope.exists)
        let emptyResult = app.tables.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Keine Ergebnisse")).firstMatch
        XCTAssertTrue(emptyResult.waitForExistence(timeout: 5))
        XCTAssertFalse(setup.exists)
    }

    func testMeetOptionsAndReplaySheet() throws {
        let app = XCUIApplication()
        app.launch()
        let options = app.navigationBars.buttons["Optionen"]
        guard options.waitForExistence(timeout: 8) else { throw XCTSkip("Import a sample meet first.") }
        XCTAssertTrue(app.navigationBars.buttons["Mediathek"].exists)
        XCTAssertTrue(app.tabBars.buttons["Suche"].exists)
        let pill = app.navigationBars.buttons["meet-replay-pill"]
        XCTAssertFalse(pill.exists)
        attachScreenshot("42-01-meet-header")

        let simulate = app.buttons["Uhrzeit simulieren…"]
        options.tap()
        XCTAssertTrue(simulate.waitForExistence(timeout: 5))
        for mode in ["System", "Hell", "Dunkel"] { XCTAssertTrue(app.buttons[mode].exists) }
        attachScreenshot("42-02-meet-options")
        simulate.tap()

        let time = app.staticTexts["replay-sheet-time"]
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        let initialTime = time.label
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        attachScreenshot("42-03-replay-sheet")
        app.buttons["+15 min"].tap()
        XCTAssertNotEqual(time.label, initialTime)
        let adjustedTime = time.label
        app.buttons["Fertig"].tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        XCTAssertEqual(pill.value as? String, adjustedTime)
        attachScreenshot("42-04-replay-pill")

        app.tabBars.buttons["Zeitplan"].tap()
        XCTAssertEqual(pill.value as? String, adjustedTime)
        pill.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        XCTAssertEqual(time.label, adjustedTime)
        app.buttons["Fertig"].tap()
        options.tap()
        XCTAssertTrue(app.buttons["Replay anpassen…"].exists)
        app.buttons["Zurück zu Live"].tap()
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
        options.tap()
        simulate.tap()
        XCTAssertTrue(time.waitForExistence(timeout: 5))
        app.buttons["Zurück zu Live"].tap()
        XCTAssertTrue(time.waitForNonExistence(timeout: 5))
        XCTAssertFalse(pill.exists)
        options.tap()
        simulate.tap()
        app.buttons["Fertig"].tap()
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        pill.press(forDuration: 0.8)
        app.buttons["Zurück zu Live"].tap()
        XCTAssertTrue(pill.waitForNonExistence(timeout: 5))
    }

    func testMeetTabSwipeLeavesFilterRailsAndPushedNavigationAlone() throws {
        let app = XCUIApplication()
        app.launch()
        let tabs = app.tabBars.firstMatch
        let myStarts = tabs.buttons["Meine Starts"]
        let following = tabs.buttons["Gefolgt"]
        let schedule = tabs.buttons["Zeitplan"]
        guard myStarts.waitForExistence(timeout: 8) else { throw XCTSkip("Import a sample meet first.") }
        XCTAssertTrue(myStarts.isSelected)
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.62))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.62))
        right.press(forDuration: 0.05, thenDragTo: left)
        XCTAssertTrue(following.isSelected)
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.62))
        edge.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(following.isSelected, "The left edge should not switch tabs")
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(myStarts.isSelected)

        schedule.tap()
        let rail = app.scrollViews["Status, Runde, Personen und Geschlecht"]
        XCTAssertTrue(rail.waitForExistence(timeout: 5))
        rail.swipeLeft()
        rail.swipeRight()
        XCTAssertTrue(schedule.isSelected)
        let first = app.tables.cells.firstMatch
        first.tap()
        scheduleHeatAction(app).tap()
        let library = app.navigationBars.buttons["Mediathek"]
        XCTAssertTrue(library.waitForNonExistence(timeout: 5))
        left.press(forDuration: 0.05, thenDragTo: right)
        XCTAssertTrue(schedule.isSelected, "A swipe on a pushed screen must not switch tabs")
        // Liquid Glass can pop from content; older navigation bars require an edge swipe.
        if !library.exists { edge.press(forDuration: 0.05, thenDragTo: right) }
        XCTAssertTrue(library.waitForExistence(timeout: 5), "Native back navigation should still work")
    }

    private func attachScreenshot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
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
        let allHeats = scheduleHeatAction(app)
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

    func testScheduleExpandableRowsAndTotalResults() throws {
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
        let allHeats = scheduleHeatAction(app)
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
