import XCTest

final class NativeProbeTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(as name: String, gateway: Int = 55540, fixture: String = "visual", appearance: String = "dark") throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-kebab.appearance", appearance]
        app.launchEnvironment = ["KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:\(gateway)"]
        // The loopback gateway accepts the public anon role when there is no session.
        app.launchEnvironment["KEBAB_MULTIPLAYER_SUPABASE_KEY"] = "local-simulator"
        app.launch()
        let next = app.buttons["Continue with email"]
        if next.waitForExistence(timeout: 6) {
            let email = try XCTUnwrap(mail().flatMap { $0["To"] as? [[String: String]] ?? [] }
                .compactMap { $0["Address"] }.first { $0.hasPrefix("\(name)-\(fixture)-") })
            next.tap()
            let field = app.textFields.firstMatch
            field.tap()
            field.typeText(email)
            app.buttons["Next"].tap()
            XCTAssertTrue(app.staticTexts["Enter your code"].waitForExistence(timeout: 10))
            let messages = try mail()
            let row = try XCTUnwrap(messages.first { row in
                (row["Subject"] as? String)?.contains("shared with you") != true &&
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

    private func identity(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "entry-identity")
            .matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func waitFor(_ element: XCUIElement, value: String, timeout: TimeInterval = 8) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed)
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
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 5))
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
        XCTAssertTrue(identity("By Avery, shared by Avery").waitForExistence(timeout: 5))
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
        XCTAssertTrue(identity("By Avery, shared by Avery").waitForExistence(timeout: 6))
        XCTAssertTrue(identity("By Blake").waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Comment deleted by Blake"].waitForExistence(timeout: 6))
        XCTAssertTrue(identity("By Deleted account").waitForExistence(timeout: 6))
        XCTAssertTrue(app.staticTexts["Kebab reference"].exists)
        XCTAssertTrue(app.buttons["Request access"].exists)
        capture("recipient-thread")
        let reply = app.staticTexts["1 comment"].firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        tap(reply)
        XCTAssertTrue(app.staticTexts["Avery replies"].waitForExistence(timeout: 5))
        XCTAssertTrue(identity("By Avery").exists)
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
        XCTAssertTrue(identity("By Blake").waitForExistence(timeout: 20))
        XCTAssertEqual(app.staticTexts.matching(identifier: String(body)).count, 1)
        capture("recovered-reply")
    }

    func testClient100AuthorChecklistShareAndMotion() throws {
        try launch(as: "avery", fixture: "visual-100")
        XCTAssertTrue(identity("By Avery").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Build 100 personal post"].waitForExistence(timeout: 8))
        capture("100-author-feed")

        tap(app.buttons["Share entry"].firstMatch)
        let copy = app.buttons["Copy Link"]
        let revoke = app.buttons["Revoke link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertFalse(revoke.exists)
        capture("100-share-no-active-link")
        tap(copy)
        XCTAssertTrue(revoke.waitForExistence(timeout: 5))
        let toast = app.staticTexts["Link copied"]
        XCTAssertTrue(toast.waitForExistence(timeout: 5))
        XCTAssertLessThan(toast.frame.maxY, app.staticTexts["Share entry"].frame.minY - 32)
        capture("100-copy-toast")
        XCTAssertTrue(toast.waitForNonExistence(timeout: 6))
        XCTAssertTrue(revoke.exists)
        capture("100-share-active-link")
        tap(revoke)
        XCTAssertTrue(revoke.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Link revoked"].waitForExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))

        tap(app.buttons["ellipsis"].firstMatch)
        tap(app.buttons["Remind me"].firstMatch)
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch.waitForExistence(timeout: 5))
        capture("100-reminder-sheet")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()

        let water = app.buttons["Water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        waitFor(water, value: "Unchecked")
        tap(water)
        waitFor(water, value: "Checked")
        capture("100-owner-checklist")

        checkMenu("100-composer-no-keyboard")
        tap(app.textViews.firstMatch)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        checkMenu("100-composer-keyboard")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }

    func testClient101PhotoRailShareToastAndPagination() throws {
        try configure101("avatars/delay")
        defer { try? configure101("avatars/normal") }
        try launch(as: "avery", gateway: 55552, fixture: "visual-101", appearance: "light")
        let post = app.staticTexts["Build 101 personal post"]
        let author = identity("By Avery Fox")
        XCTAssertTrue(post.waitForExistence(timeout: 8))
        XCTAssertTrue(author.waitForExistence(timeout: 5))
        let leading = post.frame.minX
        XCTAssertGreaterThanOrEqual(leading, 58)
        XCTAssertEqual(leading, author.frame.minX, accuracy: 2)
        capture("101-author-light")

        tap(app.buttons["Share entry"].firstMatch)
        let copy = app.buttons["Copy Link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Revoke link"].exists)
        capture("101-share-list")
        tap(app.buttons["Share by email"])
        let address = app.textFields["Recipient’s email"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        let email = "unregistered-\(UUID().uuidString.prefix(8).lowercased())@kebab.example"
        tap(address)
        address.typeText(email)
        tap(app.buttons["Share"])
        let sent = app.staticTexts["Entry shared"]
        XCTAssertTrue(sent.waitForExistence(timeout: 7))
        capture("101-email-success")
        XCTAssertTrue(sent.waitForNonExistence(timeout: 6))
        XCTAssertTrue(copy.exists)
        XCTAssertFalse(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "sign up")).firstMatch.exists)
        let messages = try mail().filter { row in
            (row["To"] as? [[String: String]])?.contains(where: { $0["Address"] == email }) == true
        }
        XCTAssertEqual(messages.count, 1)
        XCTAssertEqual(messages.first?["Subject"] as? String, "An entry was shared with you in Kebab")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24)).tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))

        let privateMenu = app.buttons.matching(identifier: "ellipsis").element(boundBy: 2)
        XCTAssertTrue(privateMenu.waitForExistence(timeout: 5))
        tap(privateMenu)
        XCTAssertTrue(app.buttons["Remind me"].waitForExistence(timeout: 5))
        capture("101-entry-actions")
        tap(app.buttons["Remind me"])
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch.waitForExistence(timeout: 5))
        capture("101-reminder-options")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24)).tap()

        let requests = try stats101()["historyPages"] ?? 0
        for _ in 0..<24 {
            if try (stats101()["historyPages"] ?? 0) > requests { break }
            app.swipeUp(velocity: .fast)
        }
        XCTAssertGreaterThan(try stats101()["historyPages"] ?? 0, requests)
        XCTAssertEqual(try stats101()["rowIdentityRequests"], 0)
        XCTAssertGreaterThan(try stats101()["avatarSignatures"] ?? 0, 0)
        capture("101-feed-history")
    }

    func testClient101ProfilePhotoActions() throws {
        try launch(as: "avery", gateway: 55552, fixture: "visual-101", appearance: "light")
        tap(app.buttons["Settings"])
        let profile = app.buttons["Edit profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        tap(profile)
        let photo = app.buttons["Edit photo"]
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        tap(photo)
        let replace = app.buttons["Replace photo"]
        let remove = app.buttons["Remove photo"]
        XCTAssertTrue(replace.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(replace.frame.height, 44)
        XCTAssertGreaterThanOrEqual(remove.frame.height, 44)
        capture("101-profile-photo-actions")
        tap(app.buttons["Cancel"])
        XCTAssertTrue(replace.waitForNonExistence(timeout: 5))
        XCTAssertTrue(photo.exists)
    }

    func testClient101CopyRevokeAndComposerKeyboard() throws {
        try launch(as: "avery", gateway: 55552, fixture: "visual-101", appearance: "light")
        tap(app.buttons["Share entry"].firstMatch)
        let copy = app.buttons["Copy Link"]
        let revoke = app.buttons["Revoke link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        XCTAssertFalse(revoke.exists)
        tap(copy)
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 5))
        XCTAssertTrue(revoke.exists)
        tap(revoke)
        XCTAssertTrue(app.staticTexts["Link revoked"].waitForExistence(timeout: 5))
        XCTAssertTrue(revoke.waitForNonExistence(timeout: 5))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.24)).tap()
        XCTAssertTrue(copy.waitForNonExistence(timeout: 5))

        checkMenu("101-composer-keyboard-hidden")
        tap(app.textViews.firstMatch)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        checkMenu("101-composer-keyboard-visible")
        XCTAssertTrue(app.keyboards.firstMatch.exists)
    }

    func testClient101InitialsSharedEntryAndOfflineRelaunch() throws {
        try configure101("network/up")
        try configure101("avatars/fail")
        defer {
            try? configure101("network/up")
            try? configure101("avatars/normal")
        }
        try launch(as: "blake", gateway: 55552, fixture: "visual-101")
        let personal = app.staticTexts["Build 101 initials post"]
        let shared = app.staticTexts["Weekend checklist"]
        XCTAssertTrue(personal.waitForExistence(timeout: 8))
        XCTAssertTrue(shared.waitForExistence(timeout: 8))
        XCTAssertTrue(identity("By Blake Woods").exists)
        XCTAssertTrue(identity("By Avery Fox, shared by Avery Fox").exists)
        XCTAssertEqual(personal.frame.minX, shared.frame.minX, accuracy: 2)
        capture("101-shared-dark-avatar-fallback")

        let map = app.buttons["Map"].firstMatch
        waitFor(map, value: "Checked")
        try configure101("network/down")
        tap(map)
        waitFor(map, value: "Unchecked")
        app.terminate()
        app.launch()
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        XCTAssertTrue(identity("By Blake Woods").exists)
        XCTAssertFalse(shared.exists)
        capture("101-offline-relaunch")
        try configure101("network/up")
        try configure101("avatars/normal")
        XCTAssertTrue(shared.waitForExistence(timeout: 25))
        waitFor(map, value: "Unchecked", timeout: 15)
        capture("101-recovered-shared-photo")

        tap(shared)
        XCTAssertTrue(app.staticTexts["Blake’s comment"].waitForExistence(timeout: 10))
        XCTAssertTrue(identity("By Blake Woods").exists)
        capture("101-thread-dark")
        tap(app.staticTexts["1 comment"].firstMatch)
        XCTAssertTrue(app.staticTexts["Avery’s nested reply"].waitForExistence(timeout: 8))
        XCTAssertTrue(identity("By Avery Fox").exists)
        capture("101-nested-dark")
    }

    func testClient101AccessibilitySize() throws {
        try launch(as: "blake", gateway: 55552, fixture: "visual-101", appearance: "light")
        XCTAssertTrue(identity("By Blake Woods").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Build 101 initials post"].exists)
        let bell = app.buttons["notifications-bell"]
        XCTAssertTrue(bell.exists)
        capture("101-accessibility-size")
        tap(bell)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["An entry was shared with you"].waitForExistence(timeout: 8))
        capture("101-activity-accessibility-size")
    }

    func testClient102ChecklistResurfaceAndPagination() throws {
        defer {
            try? configure102("network/up")
            try? configure102("checklists/normal")
        }
        try launch(as: "avery", gateway: 55554, fixture: "visual-102", appearance: "light")
        let shared = app.staticTexts["Build 102 shared checklist"].firstMatch
        let water = app.buttons["Water"].firstMatch
        let count = app.staticTexts["2 comments"].firstMatch
        XCTAssertTrue(shared.waitForExistence(timeout: 8))
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        let reminder = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        let author = identity("By Avery Calderón Montgomery Rivera")
        XCTAssertTrue(author.exists)
        XCTAssertGreaterThan(reminder.frame.midY, author.frame.midY)
        capture("102-author-light-reminder")

        let before = try stats102()
        let originalFrame = count.frame
        let originalEntryFrame = shared.frame
        let desired = (water.value as? String) == "Checked" ? "Unchecked" : "Checked"
        waitFor(water, value: desired == "Checked" ? "Unchecked" : "Checked")
        try configure102("checklists/delay")
        tap(water)
        XCTAssertEqual(water.value as? String, desired)
        XCTAssertEqual(try stats102()["checklistReceipts"], before["checklistReceipts"])
        XCTAssertTrue(count.exists)
        XCTAssertEqual(count.frame.midY, originalFrame.midY, accuracy: 1)
        XCTAssertEqual(shared.frame.minY, originalEntryFrame.minY, accuracy: 1)
        capture("102-checklist-optimistic")
        let acknowledged = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? self.stats102()["checklistReceipts"]) != before["checklistReceipts"]
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [acknowledged], timeout: 9), .completed)
        waitFor(water, value: desired)
        XCTAssertEqual(try stats102()["entryReads"], before["entryReads"])
        XCTAssertEqual(count.frame.midY, originalFrame.midY, accuracy: 1)
        capture("102-checklist-confirmed")
        try configure102("checklists/normal")

        let resurface = app.buttons["Resurface entry"].firstMatch
        let next = (Int(resurface.value as? String ?? "") ?? 0) + 1
        try configure102("network/down")
        tap(resurface)
        waitFor(resurface, value: String(next))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Build 102 personal post"].waitForExistence(timeout: 12))
        waitFor(resurface, value: String(next))
        capture("102-offline-resurface")
        try configure102("network/up")
        XCTAssertTrue(shared.waitForExistence(timeout: 25))
        waitFor(resurface, value: String(next))
        capture("102-resurface-confirmed")

        let historyPages = try stats102()["historyPages"] ?? 0
        for _ in 0..<25 {
            if try (stats102()["historyPages"] ?? 0) > historyPages { break }
            app.swipeUp(velocity: .fast)
        }
        XCTAssertGreaterThan(try stats102()["historyPages"] ?? 0, historyPages)
        XCTAssertEqual(try stats102()["rowIdentityRequests"], 0)
        XCTAssertGreaterThan(try stats102()["avatarSignatures"] ?? 0, 0)
        capture("102-rapid-history")
    }

    func testClient102RecipientOfflineAvatarAndNestedThread() throws {
        try configure102("avatars/fail")
        defer {
            try? configure102("network/up")
            try? configure102("avatars/normal")
        }
        try launch(as: "blake", gateway: 55554, fixture: "visual-102")
        let personal = app.staticTexts["Build 102 initials post"]
        let shared = app.staticTexts["Build 102 shared checklist"].firstMatch
        XCTAssertTrue(personal.waitForExistence(timeout: 8))
        XCTAssertTrue(shared.waitForExistence(timeout: 8))
        XCTAssertTrue(identity("By Blake Woods").exists)
        XCTAssertTrue(identity("By Avery Calderón Montgomery Rivera, shared by").exists)
        XCTAssertEqual(personal.frame.minX, shared.frame.minX, accuracy: 2)
        waitFor(app.buttons.matching(identifier: "Resurface entry").element(boundBy: 1), value: "0")
        capture("102-recipient-dark-avatar-failure")

        let map = app.buttons["Map"].firstMatch
        XCTAssertTrue(map.exists)
        let desired = (map.value as? String) == "Checked" ? "Unchecked" : "Checked"
        try configure102("network/down")
        tap(map)
        waitFor(map, value: desired)
        XCTAssertTrue(app.staticTexts["2 comments"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        XCTAssertFalse(shared.exists)
        try configure102("avatars/normal")
        try configure102("network/up")
        XCTAssertTrue(shared.waitForExistence(timeout: 25))
        waitFor(map, value: desired, timeout: 15)
        capture("102-recipient-dark-recovered")

        tap(shared)
        let comment = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Blake’s long comment")).firstMatch
        XCTAssertTrue(comment.waitForExistence(timeout: 10))
        XCTAssertTrue(identity("By Blake Woods").exists)
        capture("102-root-thread-dark")
        tap(app.staticTexts["1 comment"].firstMatch)
        XCTAssertTrue(app.staticTexts["Avery’s nested reply"].waitForExistence(timeout: 8))
        XCTAssertTrue(identity("By Avery Calderón Montgomery Rivera").exists)
        capture("102-nested-thread-dark")
    }

    func testClient102LargeTypeMediaAndReminder() throws {
        try launch(as: "avery", gateway: 55554, fixture: "visual-102", appearance: "light")
        XCTAssertTrue(identity("By Avery Calderón Montgomery Rivera").waitForExistence(timeout: 8))
        let reminder = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        capture("102-accessibility-reminder-light")
        let media = app.staticTexts["Build 102 media context"].firstMatch
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.49))
        func scrollToBody(_ element: XCUIElement) {
            // Feed body text delegates taps to the enclosing row. Use its
            // frame to find the visible body even when it isn't a hit target.
            let window = app.frame
            let visibleArea = CGRect(x: window.minX, y: window.minY + 140,
                                     width: window.width, height: window.height - 215)
            for _ in 0..<8 {
                if element.exists {
                    let frame = element.frame
                    if visibleArea.contains(CGPoint(x: frame.midX, y: frame.midY)) { return }
                }
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            }
            XCTFail("Body is outside the visible feed or thread: \(element)")
        }
        scrollToBody(media)
        tap(media)
        let child = app.staticTexts["A reply to the private photo"]
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        capture("102-accessibility-media-context")
        scrollToBody(child)
        capture("102-accessibility-media-reply")
    }

    func testClient102ScheduledReminderTime() throws {
        try launch(as: "avery", gateway: 55554, fixture: "visual-102", appearance: "light")
        let author = identity("By Avery Calderón Montgomery Rivera")
        let reminder = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        if reminder.label.contains("Reminders off") {
            tap(reminder)
            let next = app.buttons["Next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            tap(next)
            let set = app.buttons["Set reminder"]
            XCTAssertTrue(set.waitForExistence(timeout: 5))
            tap(set)
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
            XCTAssertTrue(set.waitForNonExistence(timeout: 10))
        }
        XCTAssertGreaterThan(reminder.frame.midY, author.frame.midY)
        XCTAssertTrue(reminder.label.contains("Tomorrow"))
        capture("102-scheduled-reminder-date-light")
    }

    func testClient102ActivityPhoto() throws {
        try launch(as: "blake", gateway: 55554, fixture: "visual-102")
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["An entry was shared with you"].waitForExistence(timeout: 8))
        capture("102-activity-avatar-dark")
    }

    private func configure102(_ action: String) throws {
        let url = URL(string: "http://127.0.0.1:55554/__test/\(action)")!
        XCTAssertEqual(String(decoding: try Data(contentsOf: url), as: UTF8.self), "OK")
    }

    private func stats102() throws -> [String: Int] {
        let data = try Data(contentsOf: URL(string: "http://127.0.0.1:55554/__test/stats")!)
        return try JSONDecoder().decode([String: Int].self, from: data)
    }

    private func configure101(_ action: String) throws {
        let url = URL(string: "http://127.0.0.1:55552/__test/\(action)")!
        XCTAssertEqual(String(decoding: try Data(contentsOf: url), as: UTF8.self), "OK")
    }

    private func stats101() throws -> [String: Int] {
        let data = try Data(contentsOf: URL(string: "http://127.0.0.1:55552/__test/stats")!)
        return try JSONDecoder().decode([String: Int].self, from: data)
    }

    func testClient100RecipientChecklistOfflineAndReplies() throws {
        func setNetwork(_ state: String) throws {
            let url = URL(string: "http://127.0.0.1:55551/__test/network/\(state)?\(UUID())")!
            _ = try Data(contentsOf: url)
        }
        try setNetwork("up")
        defer { try? setNetwork("up") }
        try launch(as: "blake", gateway: 55551, fixture: "visual-100")
        XCTAssertTrue(identity("By Avery, shared by Avery").waitForExistence(timeout: 10))
        let bell = app.buttons["notifications-bell"]
        XCTAssertEqual(bell.label, "Notifications, unread")
        capture("100-recipient-unread")

        let water = app.buttons["Water"].firstMatch
        let map = app.buttons["Map"].firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 8))
        waitFor(water, value: "Checked", timeout: 22)
        waitFor(map, value: "Checked")
        try setNetwork("down")
        tap(map)
        waitFor(map, value: "Unchecked")
        capture("100-recipient-offline")
        app.terminate()
        try setNetwork("up")
        app.launch()
        XCTAssertTrue(map.waitForExistence(timeout: 15))
        waitFor(map, value: "Unchecked")
        capture("100-recipient-recovered")

        tap(bell)
        let unread = app.buttons.matching(NSPredicate(format: "value == %@", "Unread")).firstMatch
        for _ in 0..<5 {
            guard unread.waitForExistence(timeout: 3) else { break }
            tap(unread)
            let back = app.buttons["Back"].firstMatch
            XCTAssertTrue(back.waitForExistence(timeout: 10))
            tap(back)
            if !app.staticTexts["Activity Center"].exists {
                XCTAssertTrue(bell.waitForExistence(timeout: 5))
                tap(bell)
            }
        }
        XCTAssertFalse(unread.exists)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(bell.waitForExistence(timeout: 5))
        XCTAssertEqual(bell.label, "Notifications")
        capture("100-recipient-read")

        tap(app.staticTexts["Weekend checklist"].firstMatch)
        XCTAssertTrue(identity("By Blake").waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Request access"].waitForExistence(timeout: 5))
        capture("100-comment-identity")
        tap(app.staticTexts["1 comment"].firstMatch)
        XCTAssertTrue(app.staticTexts["Avery’s nested reply"].waitForExistence(timeout: 8))
        XCTAssertTrue(identity("By Avery").waitForExistence(timeout: 5))
        capture("100-nested-identity")
    }

    func testClient100ComposerWithReduceMotion() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let accessibility = settings.staticTexts["Accessibility"].firstMatch
        for _ in 0..<4 where !accessibility.isHittable { settings.swipeUp() }
        XCTAssertTrue(accessibility.waitForExistence(timeout: 5))
        accessibility.tap()
        let motion = settings.staticTexts["Motion"].firstMatch
        XCTAssertTrue(motion.waitForExistence(timeout: 5))
        motion.tap()
        let reduce = settings.switches["Reduce Motion"]
        XCTAssertTrue(reduce.waitForExistence(timeout: 5))
        let original = reduce.value as? String
        let control = reduce.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        if original != "1" { control.tap() }
        defer {
            if original != "1" {
                settings.activate()
                if reduce.value as? String == "1" { control.tap() }
            }
        }
        waitFor(reduce, value: "1", timeout: 5)
        try launch(as: "avery", fixture: "visual-100")
        checkMenu("100-composer-reduce-motion")
    }

}
