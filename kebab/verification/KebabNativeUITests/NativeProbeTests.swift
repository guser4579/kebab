import XCTest

final class NativeProbeTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(as name: String, gateway: Int = 55540) throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-kebab.appearance", "dark"]
        app.launchEnvironment = ["KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:\(gateway)"]
        // The loopback gateway accepts the public anon role when there is no session.
        app.launchEnvironment["KEBAB_MULTIPLAYER_SUPABASE_KEY"] = "local-simulator"
        app.launch()
        let next = app.buttons["Continue with email"]
        if next.waitForExistence(timeout: 6) {
            let email = try XCTUnwrap(mail().flatMap { $0["To"] as? [[String: String]] ?? [] }
                .compactMap { $0["Address"] }.first { $0.hasPrefix("\(name)-visual-") })
            next.tap()
            let field = app.textFields.firstMatch
            field.tap()
            field.typeText(email)
            app.buttons["Next"].tap()
            XCTAssertTrue(app.staticTexts["Enter your code"].waitForExistence(timeout: 10))
            let messages = try mail()
            let row = try XCTUnwrap(messages.first { row in
                (row["To"] as? [[String: String]])?.contains(where: { $0["Address"] == email }) == true
            })
            let id = try XCTUnwrap(row["ID"] as? String)
            let message = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(string: "http://127.0.0.1:55543/api/v1/message/\(id)")!)) as? [String: Any]
            let body = (message?["Text"] as? String ?? "") + (message?["HTML"] as? String ?? "")
            let range = try XCTUnwrap(body.range(of: #"\d{6}"#, options: .regularExpression))
            app.typeText(String(body[range]))
        }
        XCTAssertTrue(app.buttons["notifications-bell"].waitForExistence(timeout: 15))
    }

    private func mail() throws -> [[String: Any]] {
        let url = URL(string: "http://127.0.0.1:55543/api/v1/messages")!
        let inbox = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try XCTUnwrap(inbox?["messages"] as? [[String: Any]])
    }

    private func tap(_ element: XCUIElement) {
        if element.isHittable { element.tap() }
        else {
            let frame = element.frame
            XCTAssertFalse(frame.isEmpty)
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func checkMenu(_ name: String) {
        let toggle = app.buttons["composer-options-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), app.debugDescription)
        tap(toggle)
        XCTAssertEqual(toggle.value as? String, "Expanded")
        let rich = app.buttons["composer-option-richText"]
        let files = app.buttons["composer-option-files"]
        let photos = app.buttons["composer-option-photos"]
        let camera = app.buttons["composer-option-camera"]
        let buttons = [rich, files, photos, camera]
        for (button, label) in zip(buttons, ["Rich text", "Files", "Photos", "Camera"]) {
            XCTAssertTrue(button.exists)
            XCTAssertTrue(button.isHittable)
            XCTAssertEqual(button.label, label)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        for (above, below) in zip(buttons, buttons.dropFirst()) {
            XCTAssertLessThan(above.frame.midY, below.frame.midY)
            XCTAssertEqual(above.frame.minX, below.frame.minX, accuracy: 1)
            XCTAssertEqual(above.frame.width, below.frame.width, accuracy: 1)
        }

        let composer = app.descendants(matching: .any)["composer-capsule"].firstMatch
        let panel = app.descendants(matching: .any)["composer-options-panel"].firstMatch
        XCTAssertTrue(composer.exists)
        XCTAssertTrue(panel.exists)
        XCTAssertEqual(composer.frame.minY - panel.frame.maxY, 12, accuracy: 2)
        XCTAssertEqual(panel.frame.minX, app.frame.minX + 16, accuracy: 1)
        XCTAssertEqual(panel.frame.maxX, app.frame.maxX - 16, accuracy: 1)
        capture(name)

        // Tap outside the options while keeping the composer context.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.12)).tap()
        XCTAssertFalse(rich.exists)
        XCTAssertEqual(toggle.value as? String, "Collapsed")
    }

    func testAuthorControlsAndComposer() throws {
        try launch(as: "avery")
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(share.frame.width, 44)
        tap(share)
        let copy = app.buttons["Copy Link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        capture("share-sheet")
        copy.tap()
        XCTAssertTrue(app.staticTexts["Link copied. People without access can request it in Kebab."].waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        XCTAssertFalse(copy.exists)

        let ellipsis = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "more")).firstMatch
        if ellipsis.exists {
            tap(ellipsis)
        } else {
            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "ellipsis")).firstMatch)
        }
        let remind = app.buttons["Remind me"]
        XCTAssertTrue(remind.waitForExistence(timeout: 5))
        remind.tap()
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch.waitForExistence(timeout: 5))
        capture("reminder-sheet")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()

        XCTAssertFalse(app.keyboards.firstMatch.exists)
        checkMenu("composer-no-keyboard")
        let text = app.textViews.firstMatch
        XCTAssertTrue(text.exists)
        text.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        checkMenu("composer-keyboard")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }

    func testRecipientAttributionAndReadState() throws {
        try launch(as: "blake")
        let root = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Weekend picnic")).firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["By Avery · Shared by Avery"].waitForExistence(timeout: 5))
        let bell = app.buttons["notifications-bell"]
        XCTAssertEqual(bell.label, "Notifications, unread")
        capture("recipient-unread")
        let resurface = app.buttons["Resurface entry"].firstMatch
        XCTAssertGreaterThanOrEqual(resurface.frame.width, 44)
        let count = try XCTUnwrap(Int(resurface.value as? String ?? ""))
        tap(resurface)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", String(count + 1)), object: resurface)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        bell.tap()
        let unread = app.buttons.matching(NSPredicate(format: "value == %@", "Unread")).firstMatch
        XCTAssertTrue(unread.waitForExistence(timeout: 5))
        for _ in 0..<5 {
            guard unread.exists else { break }
            tap(unread)
            let back = app.buttons["Back"].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            tap(back)
            if !app.staticTexts["Activity Center"].exists {
                XCTAssertTrue(bell.waitForExistence(timeout: 5))
                tap(bell)
            }
            XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 5))
        }
        XCTAssertFalse(unread.exists)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(bell.waitForExistence(timeout: 5))
        XCTAssertEqual(bell.label, "Notifications")
        capture("recipient-read")
        tap(root)
        XCTAssertTrue(app.staticTexts["By Avery · Shared by Avery"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["By Blake"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Comment deleted by Blake"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["By Deleted account"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Kebab reference"].exists)
        XCTAssertTrue(app.buttons["Request access"].exists)
        capture("recipient-thread")
        let reply = app.staticTexts["1 comment"].firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        tap(reply)
        XCTAssertTrue(app.staticTexts["Avery replies"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.matching(identifier: "By Avery").firstMatch.exists)
        capture("recipient-nested-reply")
    }

    func testReplyRecoversAfterOfflineRelaunch() throws {
        func setNetwork(_ state: String) throws {
            let url = URL(string: "http://127.0.0.1:55551/__test/network/\(state)?\(UUID())")!
            _ = try Data(contentsOf: url)
        }
        try setNetwork("up")
        defer { try? setNetwork("up") }
        try launch(as: "blake", gateway: 55551)
        let root = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Weekend picnic")).firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        tap(root)
        let send = app.buttons["Send comment"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        try setNetwork("down")
        let editor = app.textViews.firstMatch
        tap(editor)
        let body = "Offline retry " + UUID().uuidString.prefix(6)
        editor.typeText(String(body))
        tap(send)
        let sent = app.staticTexts[String(body)]
        XCTAssertTrue(sent.waitForExistence(timeout: 5))
        capture("offline-reply")
        app.terminate()
        try setNetwork("up")
        app.launch()
        XCTAssertTrue(root.waitForExistence(timeout: 15))
        tap(root)
        XCTAssertTrue(sent.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(identifier: "By Blake").firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts.matching(identifier: String(body)).count, 1)
        capture("recovered-reply")
    }

}
