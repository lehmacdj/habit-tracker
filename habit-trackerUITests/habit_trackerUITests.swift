import XCTest

final class habit_trackerUITests: XCTestCase {

  var app: XCUIApplication!
  private let defaultTimeout: TimeInterval = 3
  private let pollInterval: TimeInterval = 0.03

  @MainActor
  override func setUpWithError() throws {
    continueAfterFailure = false
    app = XCUIApplication()
    app.launchArguments = ["--uitesting"]
    app.launch()
    openGrid()
  }

  @MainActor
  private func openGrid() {
    let grid = app.buttons["showGridButton"]
    XCTAssertTrue(grid.waitForExistence(timeout: 5))
    grid.tap()
  }

  // MARK: - Launch, Dates, and Intention Editing

  @MainActor
  func testLaunchDateHeaderAndIntentionEditing() throws {
    let goalsHeader = app.staticTexts["Goals"]
    XCTAssertTrue(
      goalsHeader.waitForExistence(timeout: defaultTimeout),
      "Goals header should appear on launch"
    )

    let todayStr = DayBoundaryKey.todayDisplay()
    #if os(macOS)
    let todayHeader = app.buttons[
      "dateHeader-\(DayBoundaryKey.today())"
    ]
    XCTAssertTrue(
      todayHeader.waitForExistence(timeout: defaultTimeout),
      "Today's date \(todayStr) should appear in header"
    )
    todayHeader.click()
    #else
    let todayLabel = app.staticTexts[todayStr]
    XCTAssertTrue(
      todayLabel.exists,
      "Today's date \(todayStr) should appear in header"
    )
    todayLabel.tap()
    #endif
    XCTAssertTrue(app.staticTexts["Today I will..."].exists)

    let field = try XCTUnwrap(
      findIntentionField(),
      "Intention input field should exist"
    )
    tap(field)
    field.typeText("ship the habit tracker")

    let value = field.value as? String ?? ""
    XCTAssertTrue(
      value.contains("ship the habit tracker"),
      "Intention text should contain typed text, "
        + "got: \(value)"
    )
  }

  @MainActor
  func testIntentionRowShowsStatusAndSelectsDay() throws {
    let intentionLabel = app.staticTexts["Intention"]
    let goalsHeader = app.staticTexts["Goals"]
    XCTAssertTrue(intentionLabel.waitForExistence(timeout: defaultTimeout))
    XCTAssertTrue(goalsHeader.waitForExistence(timeout: defaultTimeout))
    XCTAssertLessThan(
      intentionLabel.frame.minY, goalsHeader.frame.minY,
      "Intention row should appear above Goals"
    )

    let todayKey = DayBoundaryKey.today()
    let yesterdayKey = DayBoundaryKey.yesterday()
    let todayCell = app.buttons["intentionCell-\(todayKey)"]
    let yesterdayCell = app.buttons["intentionCell-\(yesterdayKey)"]
    XCTAssertTrue(todayCell.waitForExistence(timeout: defaultTimeout))
    XCTAssertTrue(yesterdayCell.waitForExistence(timeout: defaultTimeout))
    XCTAssertEqual(todayCell.value as? String, "unset")
    XCTAssertEqual(yesterdayCell.value as? String, "unset")

    let field = try XCTUnwrap(findIntentionField())
    tap(field)
    field.typeText("Focus deeply")

    // Tapping yesterday's intention cell saves today's intention and selects yesterday.
    tap(yesterdayCell)
    XCTAssertTrue(
      app.staticTexts["That day I wanted to..."]
        .waitForExistence(timeout: defaultTimeout)
    )
    XCTAssertNotNil(
      waitUntil { (todayCell.value as? String) == "set" ? todayCell : nil },
      "Today's intention cell should be marked set"
    )
    XCTAssertEqual(yesterdayCell.value as? String, "unset")

    let yesterdayField = try XCTUnwrap(findIntentionField())
    tap(yesterdayField)
    yesterdayField.typeText("Go for a run")

    // Tapping today's intention cell switches back to today's intention.
    tap(todayCell)
    XCTAssertTrue(
      app.staticTexts["Today I will..."]
        .waitForExistence(timeout: defaultTimeout)
    )
    XCTAssertNotNil(
      waitUntil {
        (yesterdayCell.value as? String) == "set" ? yesterdayCell : nil
      },
      "Yesterday's intention cell should be marked set"
    )
    let restoredField = try XCTUnwrap(findIntentionField())
    XCTAssertEqual(restoredField.value as? String, "Focus deeply")

    // Intention cells should not expose goal completion context menus.
    #if os(macOS)
    todayCell.rightClick()
    #else
    todayCell.press(forDuration: 1.2)
    #endif
    XCTAssertFalse(menuItem(named: "Complete").exists)
    XCTAssertFalse(menuItem(named: "Skip").exists)
    XCTAssertFalse(menuItem(named: "Fail").exists)
    XCTAssertFalse(menuItem(named: "Add Note").exists)

    let screenshot = XCTAttachment(screenshot: app.screenshot())
    screenshot.name = "Grid with intention row"
    screenshot.lifetime = .keepAlways
    add(screenshot)
  }

  // MARK: - Goal Grid Workflow

  @MainActor
  func testGoalGridWorkflow() throws {
    addGoalWithName("Exercise")
    XCTAssertTrue(
      goalFieldExists(withName: "Exercise"),
      "Goal name 'Exercise' should appear after submission"
    )

    addGoalWithName("Meditate")
    tapTodayCell(forGoalNamed: "Meditate")
    tapTodayCell(forGoalNamed: "Meditate")

    addGoalWithName("OldName")
    let goalField = try XCTUnwrap(
      findGoalField(withName: "OldName")
    )

    // Double-tap to enter edit mode
    #if os(macOS)
    goalField.coordinate(
      withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
    ).doubleClick()
    #else
    // The editable field is disabled until its interaction overlay gets
    // the gesture. Tap the overlay's location, not the disabled AX field.
    goalField.coordinate(
      withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
    ).doubleTap()
    #endif

    // The field should now be enabled/focused
    let editField = try XCTUnwrap(
      findEditingGoalField(),
      "Edit field should be active on double-tap"
    )

    // Clear existing text and type new name
    #if os(macOS)
    editField.typeKey("a", modifierFlags: .command)
    #else
    editField.tap(withNumberOfTaps: 3, numberOfTouches: 1)
    #endif
    editField.typeText("NewName\n")

    // New name should appear
    XCTAssertTrue(
      goalFieldExists(withName: "NewName"),
      "Renamed goal 'NewName' should appear"
    )

    addGoalWithName("Alpha")
    addGoalWithName("Beta")
    addGoalWithName("Gamma")

    let alpha = try XCTUnwrap(findGoalField(withName: "Alpha"))
    let beta = try XCTUnwrap(findGoalField(withName: "Beta"))
    let gamma = try XCTUnwrap(findGoalField(withName: "Gamma"))

    XCTAssertLessThan(
      alpha.frame.minY, beta.frame.minY,
      "Alpha should appear above Beta"
    )
    XCTAssertLessThan(
      beta.frame.minY, gamma.frame.minY,
      "Beta should appear above Gamma"
    )

    for i in 1...8 {
      addGoalWithName("Goal \(i)")
    }
    let goalsHeader = app.staticTexts["Goals"]
    XCTAssertTrue(
      goalsHeader.waitForExistence(timeout: defaultTimeout)
    )

    scrollGridUp()

    XCTAssertNotNil(
      waitUntil { goalsHeader.isHittable ? goalsHeader : nil },
      "Goals header should remain visible (pinned) "
        + "after scrolling"
    )
  }

  // MARK: - Cell Context Menu

  @MainActor
  func testCellContextMenuCompletesAndSkips() throws {
    addGoalWithName("Stretch")

    longPressTodayCell(forGoalNamed: "Stretch")
    let completeItem = menuItem(named: "Complete")
    XCTAssertTrue(
      completeItem.waitForExistence(timeout: defaultTimeout),
      "Long pressing a cell should offer Complete"
    )
    XCTAssertTrue(
      menuItem(named: "Skip").exists,
      "Long pressing a cell should offer Skip"
    )
    tap(menuItem(named: "Skip"))

    // Reopening the menu reflects the skip and offers to
    // undo it, which is how skips and completions are
    // cleared now that long press no longer toggles.
    longPressTodayCell(forGoalNamed: "Stretch")
    let clearSkip = menuItem(named: "Clear Skip")
    XCTAssertTrue(
      clearSkip.waitForExistence(timeout: defaultTimeout),
      "A skipped cell should offer to clear the skip"
    )
    tap(clearSkip)

    longPressTodayCell(forGoalNamed: "Stretch")
    let completeAgain = menuItem(named: "Complete")
    XCTAssertTrue(
      completeAgain.waitForExistence(timeout: defaultTimeout),
      "Clearing a skip should return the cell to unmarked"
    )
    tap(completeAgain)

    longPressTodayCell(forGoalNamed: "Stretch")
    XCTAssertTrue(
      menuItem(named: "Clear Complete")
        .waitForExistence(timeout: defaultTimeout),
      "A completed cell should offer to clear the completion"
    )
    tap(menuItem(named: "Clear Complete"))
  }

  @MainActor
  func testCellContextMenuFails() throws {
    addGoalWithName("Floss")

    longPressTodayCell(forGoalNamed: "Floss")
    let failItem = menuItem(named: "Fail")
    XCTAssertTrue(
      failItem.waitForExistence(timeout: defaultTimeout),
      "Long pressing a cell should offer Fail"
    )
    tap(failItem)

    longPressTodayCell(forGoalNamed: "Floss")
    let clearFail = menuItem(named: "Clear Fail")
    XCTAssertTrue(
      clearFail.waitForExistence(timeout: defaultTimeout),
      "A failed cell should offer to clear the failure"
    )
    tap(clearFail)
  }

  @MainActor
  func testCellContextMenuAddsAndEditsNote() throws {
    addGoalWithName("Journal")

    let indicator = app.descendants(matching: .any)
      .matching(NSPredicate(format: "value CONTAINS[c] 'has note'"))
      .firstMatch
    XCTAssertFalse(
      indicator.exists,
      "A cell without a note should not show the indicator"
    )

    longPressTodayCell(forGoalNamed: "Journal")
    let addNote = menuItem(named: "Add Note")
    XCTAssertTrue(
      addNote.waitForExistence(timeout: defaultTimeout),
      "Long pressing a cell should offer Add Note"
    )
    tap(addNote)

    let editor = app.textViews["completionNoteEditor"]
    XCTAssertTrue(
      editor.waitForExistence(timeout: defaultTimeout),
      "Add Note should open the note editor"
    )
    editor.typeText("Wrote before bed")
    tap(app.buttons["saveCompletionNoteButton"])

    XCTAssertTrue(
      indicator.waitForExistence(timeout: defaultTimeout),
      "A cell with a note should show the indicator"
    )

    longPressTodayCell(forGoalNamed: "Journal")
    let editNote = menuItem(named: "Edit Note")
    XCTAssertTrue(
      editNote.waitForExistence(timeout: defaultTimeout),
      "A cell with a note should offer Edit Note"
    )
    tap(editNote)

    XCTAssertTrue(
      editor.waitForExistence(timeout: defaultTimeout),
      "Edit Note should open the note editor"
    )
    let value = editor.value as? String ?? ""
    XCTAssertTrue(
      value.contains("Wrote before bed"),
      "The editor should show the saved note, got: \(value)"
    )

    tap(app.buttons["Cancel"])
    XCTAssertTrue(
      editor.waitForNonExistence(timeout: defaultTimeout),
      "Cancel should dismiss the note editor"
    )
    XCTAssertTrue(
      indicator.exists,
      "Cancelling an edit should keep the existing note"
    )
  }

  @MainActor
  func testExportSheetOpens() throws {
    let exportButton = app.buttons["exportHabitDataButton"]
    XCTAssertTrue(
      exportButton.waitForExistence(timeout: defaultTimeout)
    )
    #if os(macOS)
    exportButton.click()
    #else
    exportButton.tap()
    #endif

    XCTAssertTrue(
      app.navigationBars["Export Habit Data"]
        .waitForExistence(timeout: defaultTimeout)
        || app.staticTexts["Export Habit Data"]
          .waitForExistence(timeout: defaultTimeout)
    )
    XCTAssertTrue(
      app.buttons["saveJSONExportButton"].exists
    )
    XCTAssertTrue(
      app.staticTexts["Automatic Weekly Backups"].exists
    )
  }

  @MainActor
  func testCloudSyncStatusSheetOpens() throws {
    let syncButton = app.buttons["cloudSyncStatusButton"]
    XCTAssertTrue(
      syncButton.waitForExistence(timeout: defaultTimeout)
    )
    #if os(macOS)
    syncButton.click()
    #else
    syncButton.tap()
    #endif

    XCTAssertTrue(
      app.navigationBars["Cloud Sync"]
        .waitForExistence(timeout: defaultTimeout)
        || app.staticTexts["Cloud Sync"]
          .waitForExistence(timeout: defaultTimeout)
    )
    XCTAssertTrue(
      app.staticTexts["Recent CloudKit Activity"].exists
    )
    let checkAccount = app.buttons["Check iCloud Account Again"]
    // Persisted diagnostic events can put the Actions section off screen.
    for _ in 0..<12 {
      if checkAccount.exists && checkAccount.isHittable { break }
      app.swipeUp()
    }
    XCTAssertTrue(checkAccount.exists && checkAccount.isHittable)
  }

  @MainActor
  func testArchivedGoalCanBeRestored() throws {
    addGoalWithName("Retired")
    addGoalWithName("Kept")

    archiveGoal(named: "Retired")
    XCTAssertNotNil(
      waitUntil {
        findGoalField(withName: "Retired") == nil ? app : nil
      },
      "Archived goal should leave the grid"
    )

    let goalFieldCount = goalNameFieldCount()
    longPressAddGoalButton()

    XCTAssertTrue(
      app.navigationBars["Archived Goals"]
        .waitForExistence(timeout: defaultTimeout)
        || app.staticTexts["Archived Goals"]
          .waitForExistence(timeout: defaultTimeout)
    )
    XCTAssertTrue(app.staticTexts["Retired"].exists)

    let restoreButton = app.buttons["restoreGoalButton"]
      .firstMatch
    XCTAssertTrue(
      restoreButton.waitForExistence(timeout: defaultTimeout)
    )
    tap(restoreButton)

    let doneButton = app.buttons["Done"].firstMatch
    if doneButton.waitForExistence(timeout: defaultTimeout) {
      tap(doneButton)
    }

    let restored = waitForGoalField(withName: "Retired")
    XCTAssertNotNil(
      restored,
      "Restored goal should return to the grid"
    )
    let kept = try XCTUnwrap(findGoalField(withName: "Kept"))
    XCTAssertLessThan(
      kept.frame.minY, try XCTUnwrap(restored).frame.minY,
      "Restored goal should land below the active goals"
    )
    XCTAssertEqual(
      goalNameFieldCount(), goalFieldCount + 1,
      "Long pressing the plus should unarchive without "
        + "also adding an empty goal"
    )
  }

  // MARK: - Helpers

  #if os(iOS)
  @MainActor
  func testHistoryWindowScrollsBackAndRetainsEdits() throws {
    app.terminate()
    app.launchArguments = ["--uitesting", "--uitesting-history"]
    app.launch()
    openGrid()
    let grid = app.scrollViews["habitGrid"]
    XCTAssertTrue(grid.waitForExistence(timeout: 5))
    let goalID = "00000000-0000-0000-0000-000000000001"
    let todayKey = DayBoundaryKey.today()
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd"
    formatter.locale = Locale(identifier: "en_US_POSIX")
    let today = try XCTUnwrap(formatter.date(from: todayKey))
    let oldestKey = formatter.string(from: try XCTUnwrap(
      Calendar.current.date(byAdding: .day, value: -59, to: today)
    ))

    let todayCell = app.buttons["completion-\(goalID)-\(todayKey)"]
    XCTAssertTrue(todayCell.waitForExistence(timeout: 5))
    tap(todayCell)
    todayCell.press(forDuration: 1.2)
    XCTAssertTrue(menuItem(named: "Clear Complete")
      .waitForExistence(timeout: defaultTimeout))
    tap(menuItem(named: "Clear Complete"))

    func reach(_ key: String, backwards: Bool) {
      let header = app.buttons["dateHeader-\(key)"]
      for _ in 0..<22 {
        if header.exists && header.isHittable { break }
        if backwards { grid.swipeRight() } else { grid.swipeLeft() }
      }
      XCTAssertTrue(header.exists && header.isHittable)
      let headers = app.buttons.matching(NSPredicate(
        format: "identifier BEGINSWITH 'dateHeader-'"
      ))
      XCTAssertLessThan(headers.count, 30,
        "Scrolling must retire offscreen headers")
    }

    reach(oldestKey, backwards: true)
    let oldCell = app.descendants(matching: .any)
      .matching(identifier: "completion-\(goalID)-\(oldestKey)").firstMatch
    XCTAssertTrue(oldCell.exists)
    oldCell.press(forDuration: 1.2)
    tap(menuItem(named: "Edit Note"))
    let editor = app.textViews["completionNoteEditor"]
    XCTAssertTrue(editor.waitForExistence(timeout: defaultTimeout))
    XCTAssertTrue((editor.value as? String ?? "").contains("Oldest note"))
    editor.typeText(" updated")
    tap(app.buttons["saveCompletionNoteButton"])
    XCTAssertTrue(editor.waitForNonExistence(timeout: defaultTimeout))

    reach(todayKey, backwards: false)
    reach(oldestKey, backwards: true)
    oldCell.press(forDuration: 1.2)
    tap(menuItem(named: "Edit Note"))
    XCTAssertTrue(editor.waitForExistence(timeout: defaultTimeout))
    XCTAssertTrue((editor.value as? String ?? "").contains("updated"))
    tap(app.buttons["Cancel"])
  }
  #endif

  /// Long presses the plus button and picks the unarchive
  /// item from the context menu it opens.
  @MainActor
  private func longPressAddGoalButton() {
    let btn = app.buttons["addGoalButton"]
    XCTAssertTrue(
      btn.waitForExistence(timeout: defaultTimeout),
      "Add goal button should exist"
    )
    #if os(macOS)
    btn.rightClick()
    let restoreItem = app.menuItems["Restore Archived Goal"]
    XCTAssertTrue(
      restoreItem.waitForExistence(timeout: defaultTimeout),
      "Restore menu item should appear on the plus button"
    )
    restoreItem.click()
    #else
    btn.press(forDuration: 1.2)
    let restoreItem = app.buttons["Restore Archived Goal"]
    XCTAssertTrue(
      restoreItem.waitForExistence(timeout: defaultTimeout),
      "Restore menu item should appear on the plus button"
    )
    restoreItem.tap()
    #endif
  }

  /// Number of goal rows currently in the grid.
  @MainActor
  private func goalNameFieldCount() -> Int {
    [app.textFields, app.textViews]
      .map { $0.matching(identifier: "goalNameField").count }
      .reduce(0, +)
  }

  @MainActor
  private func tap(_ element: XCUIElement) {
    #if os(macOS)
    element.click()
    #else
    element.tap()
    #endif
  }

  @MainActor
  private func archiveGoal(named name: String) {
    guard let goalField = waitForGoalField(withName: name)
    else {
      XCTFail("Goal name '\(name)' should exist")
      return
    }

    let center = goalField.coordinate(
      withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)
    )
    #if os(macOS)
    center.rightClick()
    let archiveItem = app.menuItems["Archive Goal"]
    XCTAssertTrue(
      archiveItem.waitForExistence(timeout: defaultTimeout),
      "Archive Goal menu item should appear"
    )
    archiveItem.click()
    #else
    center.press(forDuration: 1.2)
    let archiveItem = app.buttons["Archive Goal"]
    XCTAssertTrue(
      archiveItem.waitForExistence(timeout: defaultTimeout),
      "Archive Goal menu item should appear"
    )
    archiveItem.tap()
    #endif
  }

  @MainActor
  private func tapAddGoalButton() {
    let btn = app.buttons["addGoalButton"]
    XCTAssertTrue(
      btn.waitForExistence(timeout: defaultTimeout),
      "Add goal button should exist"
    )
    #if os(macOS)
    scrollGridUp()
    XCTAssertNotNil(
      waitUntil { btn.isHittable ? btn : nil },
      "Add goal button should be hittable"
    )
    btn.click()
    #else
    btn.tap()
    #endif
  }

  @MainActor
  private func scrollGridUp() {
    let scrollView = app.scrollViews.firstMatch
    XCTAssertTrue(
      scrollView.waitForExistence(timeout: defaultTimeout),
      "Habit grid should be scrollable"
    )
    scrollView.swipeUp()
  }

  /// Finds the currently editing (enabled/focused) goal
  /// name field, polling until one becomes enabled.
  @MainActor
  private func findEditingGoalField() -> XCUIElement? {
    waitUntil {
      for query in [
        app.textFields, app.textViews
      ] {
        let fields = query.matching(
          identifier: "goalNameField"
        )
        for i in 0..<fields.count {
          let f = fields.element(boundBy: i)
          if f.exists && f.isEnabled { return f }
        }
      }
      return nil
    }
  }

  /// Finds a goal name field displaying the given name.
  @MainActor
  private func findGoalField(
    withName name: String
  ) -> XCUIElement? {
    // Goal names are in disabled TextFields with the
    // name as the value
    for query in [
      app.textFields, app.textViews
    ] {
      let fields = query.matching(
        identifier: "goalNameField"
      )
      for i in 0..<fields.count {
        let f = fields.element(boundBy: i)
        if f.exists,
          let val = f.value as? String, val == name
        {
          return f
        }
      }
    }
    return nil
  }

  @MainActor
  private func findIntentionField() -> XCUIElement? {
    waitUntil {
      let textField = app.textFields["intentionField"]
      if textField.exists { return textField }

      let textView = app.textViews["intentionField"]
      if textView.exists { return textView }

      return nil
    }
  }

  @MainActor
  private func tapTodayCell(forGoalNamed name: String) {
    guard let goalField = waitForGoalField(withName: name)
    else {
      XCTFail("Goal name '\(name)' should exist")
      return
    }

    let cellCenter = goalField.coordinate(
      withNormalizedOffset: CGVector(dx: 1, dy: 0.5)
    )
    let completionCell = cellCenter.withOffset(
      CGVector(dx: 40, dy: 0)
    )
    #if os(macOS)
    completionCell.click()
    #else
    completionCell.tap()
    #endif
  }

  /// Today's cell sits just to the right of the goal name.
  @MainActor
  private func todayCellCoordinate(
    forGoalNamed name: String
  ) -> XCUICoordinate? {
    guard let goalField = waitForGoalField(withName: name)
    else {
      XCTFail("Goal name '\(name)' should exist")
      return nil
    }

    return goalField.coordinate(
      withNormalizedOffset: CGVector(dx: 1, dy: 0.5)
    ).withOffset(CGVector(dx: 40, dy: 0))
  }

  /// Opens the context menu on today's cell for a goal.
  @MainActor
  private func longPressTodayCell(forGoalNamed name: String) {
    guard let cell = todayCellCoordinate(forGoalNamed: name)
    else { return }

    #if os(macOS)
    cell.rightClick()
    #else
    cell.press(forDuration: 1.2)
    #endif
  }

  /// Context menu items are menu items on macOS but plain
  /// buttons on iOS.
  @MainActor
  private func menuItem(named name: String) -> XCUIElement {
    #if os(macOS)
    app.menuItems[name]
    #else
    app.buttons[name]
    #endif
  }

  @MainActor
  private func waitForGoalField(
    withName name: String
  ) -> XCUIElement? {
    waitUntil {
      findGoalField(withName: name)
    }
  }

  /// Checks if a goal field with the given name exists.
  @MainActor
  private func goalFieldExists(
    withName name: String
  ) -> Bool {
    waitForGoalField(withName: name) != nil
  }

  @MainActor
  private func addGoalWithName(_ name: String) {
    tapAddGoalButton()

    guard let field = findEditingGoalField() else {
      XCTFail("New goal field should enter edit mode")
      return
    }
    field.typeText("\(name)\n")

    XCTAssertNotNil(
      waitForGoalField(withName: name),
      "Goal name '\(name)' should appear after submission"
    )
  }

  @MainActor
  private func waitUntil(
    timeout: TimeInterval? = nil,
    _ query: () -> XCUIElement?
  ) -> XCUIElement? {
    let deadline = Date().addingTimeInterval(
      timeout ?? defaultTimeout
    )
    while Date() < deadline {
      if let element = query() { return element }
      RunLoop.current.run(
        until: Date().addingTimeInterval(pollInterval)
      )
    }
    return query()
  }
}

private enum DayBoundaryKey {
  static func today() -> String {
    formatted(as: "yyyy-MM-dd")
  }

  static func yesterday() -> String {
    formatted(as: "yyyy-MM-dd", dayOffset: -1)
  }

  /// The logical day as the date header renders it, e.g. "8/10".
  static func todayDisplay() -> String {
    formatted(as: "M/d")
  }

  /// Applies the app's 4:00 AM logical-day boundary, so tests
  /// run between midnight and 4:00 AM expect yesterday's date.
  private static func formatted(
    as format: String,
    dayOffset: Int = 0
  ) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = format
    let adjustedDate = Date().addingTimeInterval(-4 * 60 * 60)
    let shifted = Calendar.current.date(
      byAdding: .day, value: dayOffset, to: adjustedDate
    )!
    return formatter.string(from: shifted)
  }
}
