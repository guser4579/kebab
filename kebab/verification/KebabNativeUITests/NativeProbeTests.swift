import XCTest
import UIKit

final class NativeProbeTests: XCTestCase {
    private var app: XCUIApplication!

    private func launch(as name: String, gateway: Int = 55540, fixture: String = "visual", appearance: String = "dark", newAddress: String? = nil) throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-kebab.appearance", appearance]
        app.launchEnvironment = ["KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:\(gateway)"]
        // The loopback gateway accepts the public anon role when there is no session.
        app.launchEnvironment["KEBAB_MULTIPLAYER_SUPABASE_KEY"] = "local-simulator"
        app.launch()
        let next = app.buttons["Continue with email"]
        if next.waitForExistence(timeout: 6) {
            if newAddress != nil { capture("fe-welcome") }
            let email = try newAddress ?? XCTUnwrap(mail().flatMap { $0["To"] as? [[String: String]] ?? [] }
                .compactMap { $0["Address"] }.first { $0.hasPrefix("\(name)-\(fixture)-") })
            next.tap()
            let field = app.textFields.firstMatch
            field.tap()
            if newAddress != nil { capture("ref-email") }
            field.typeText(email)
            let existingMailIDs = Set(try mail().compactMap { $0["ID"] as? String })
            app.buttons["Next"].tap()
            XCTAssertTrue(app.staticTexts["Enter your code"].waitForExistence(timeout: 10))
            var newCodeID: String?
            let newCode = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                newCodeID = (try? self.mail())?.first { row in
                    guard let id = row["ID"] as? String else { return false }
                    return !existingMailIDs.contains(id) &&
                        (row["Subject"] as? String)?.contains("shared with you") != true &&
                        (row["To"] as? [[String: String]])?.contains(where: { $0["Address"] == email }) == true
                }?["ID"] as? String
                return newCodeID != nil
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [newCode], timeout: 10), .completed)
            let id = try XCTUnwrap(newCodeID)
            let message = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(string: "http://127.0.0.1:55543/api/v1/message/\(id)")!)) as? [String: Any]
            let body = (message?["Text"] as? String ?? "") + (message?["HTML"] as? String ?? "")
            let range = try XCTUnwrap(body.range(of: #"\d{6}"#, options: .regularExpression))
            let code = app.textFields.firstMatch
            XCTAssertTrue(code.waitForExistence(timeout: 6))
            if newAddress != nil { capture("ref-code") }
            tap(code)
            code.typeText(String(body[range]))
        }
        XCTAssertTrue(app.buttons["notifications-bell"].waitForExistence(timeout: 15))
    }

    func testRefinementDeck() throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-kebab.appearance", "light"]
        app.launchEnvironment = ["KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:55566",
                                 "KEBAB_MULTIPLAYER_SUPABASE_KEY": "local-simulator"]
        app.launch()
        let next = app.buttons["Continue with email"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        let start = next.frame
        XCTAssertTrue(next.isHittable)
        for index in 0...20 {
            XCTAssertEqual(next.frame, start)
            XCTAssertFalse(app.buttons["Share entry"].exists)
            if index % 3 == 0 { capture("ref-deck-\(index)") }
            Thread.sleep(forTimeInterval: 2.55)
        }
        next.tap()
        XCTAssertTrue(app.staticTexts["Enter your email"].waitForExistence(timeout: 6))
        capture("ref-deck-email")
    }

    func testRefinementReducedMotionAndLegal() throws {
        continueAfterFailure = false
        try withReduceMotion {
            app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
            app.launchArguments = ["-kebab.appearance", "dark"]
            app.launchEnvironment = ["KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:55566",
                                     "KEBAB_MULTIPLAYER_SUPABASE_KEY": "local-simulator"]
            app.launch()
            let next = app.buttons["Continue with email"]
            XCTAssertTrue(next.waitForExistence(timeout: 10))
            let frame = next.frame
            capture("ref-reduced-a")
            Thread.sleep(forTimeInterval: 7.5)
            XCTAssertEqual(next.frame, frame)
            capture("ref-reduced-b")
            for title in ["Terms of Service", "Privacy Policy"] {
                let link = app.buttons[title]
                XCTAssertTrue(link.waitForExistence(timeout: 5))
                if !link.isHittable { app.swipeUp() }
                tap(link)
                let back = app.buttons["Back"].firstMatch
                XCTAssertTrue(back.waitForExistence(timeout: 6))
                capture(title == "Privacy Policy" ? "ref-privacy" : "ref-terms")
                tap(back)
                XCTAssertTrue(next.waitForExistence(timeout: 6))
            }
            tap(next)
            XCTAssertTrue(app.staticTexts["Enter your email"].waitForExistence(timeout: 6))
        }
    }

    func testRefinementEmptyQuery() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "dark", newAddress: address)
        XCTAssertTrue(app.staticTexts["No entries here"].waitForExistence(timeout: 10))
        let field = openSearch141()
        XCTAssertFalse(app.staticTexts["Entries you save will appear here."].exists)
        search141("observatory", field: field)
        XCTAssertTrue(app.staticTexts["No entries to search yet."].waitForExistence(timeout: 12))
        capture("ref-empty-query")
        tap(app.buttons["Clear search"])
        XCTAssertTrue(app.buttons["search-random"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["No entries to search yet."].exists)
        XCTAssertFalse(app.staticTexts["Entries you save will appear here."].exists)
        capture("ref-query-cleared")
    }

    func testRefinementSearchHistory() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let field = openSearch141()
        search141("Foxen", field: field)
        let entry = match141("Foxen workflow")
        XCTAssertTrue(entry.waitForExistence(timeout: 12))
        tap(entry)
        let back = app.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 6))
        tap(back)
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        tap(app.buttons["Clear search"])
        XCTAssertTrue(app.buttons["Clear recent searches"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Entries you save will appear here."].exists)
        capture("ref-real-history")
    }

    func testRefinementTypingReflow() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "light", newAddress: address)
        let draft = app.textViews["composer-editor"].firstMatch
        let empty = app.staticTexts["No entries here"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        tap(draft)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        let sentence = "Blue door by the ferry? "
        let sample = String(repeating: sentence, count: 7)
        for index in 0..<3 {
            draft.typeText(sample)
            XCTAssertTrue((draft.value as? String)?.hasPrefix(sentence) == true)
            XCTAssertFalse(empty.exists)
            if index == 0 { capture("ref-wrapped-draft") }
            if index < 2 {
                draft.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: sample.count))
                XCTAssertFalse(app.buttons["Send entry"].exists)
                XCTAssertFalse(empty.exists)
            }
        }
        app.terminate()
        try launch(as: "arrival", gateway: 55566, appearance: "light")
        XCTAssertTrue(draft.waitForExistence(timeout: 8))
        XCTAssertTrue((draft.value as? String)?.hasPrefix(sentence) == true)
        XCTAssertFalse(empty.exists)
        capture("ref-wrapped-restored")
        tap(app.buttons["Send entry"])
        let row = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", sentence)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertFalse(empty.exists)
        capture("ref-wrapped-posted")
    }

    func testRefinementMenu() throws {
        let address = "arrival-rf-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "light", newAddress: address)
        tap(app.buttons["Settings"])
        let close = app.buttons["Close settings"]
        XCTAssertTrue(close.waitForExistence(timeout: 6))
        capture("ref-menu")
        for (title, tag) in [("Appearance", "appearance"), ("Manage account", "manage"),
                             ("Edit profile", "profile"), ("send feedback", "feedback")] {
            let action = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", title)).firstMatch
            XCTAssertTrue(action.waitForExistence(timeout: 6))
            if !action.isHittable { app.swipeUp() }
            tap(action)
            XCTAssertTrue(app.buttons["Back"].firstMatch.waitForExistence(timeout: 6))
            let back = try XCTUnwrap(app.buttons.matching(identifier: "Back").allElementsBoundByIndex.first { $0.isHittable })
            capture("ref-" + tag)
            back.tap()
            XCTAssertTrue(close.waitForExistence(timeout: 6))
        }
        capture("ref-menu-returned")
        tap(close)
        XCTAssertTrue(app.textViews["composer-editor"].waitForExistence(timeout: 5))
    }

    func testFirstExperienceCapture() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", appearance: "light", newAddress: address)
        let editor = app.textViews["composer-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        let empty = app.staticTexts["No entries here"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        capture("fe-new-all")
        tap(editor)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(empty.waitForNonExistence(timeout: 3))
        capture("fe-focused")
        editor.typeText("Blue door by the ferry?")
        capture("fe-draft")
        tap(app.buttons["Send entry"])
        let row = app.staticTexts["Blue door by the ferry?"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        capture("fe-first-row")
        app.terminate()
        try launch(as: "arrival", appearance: "light")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        tap(share)
        XCTAssertTrue(app.buttons["Share by email"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Send to AI"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Anyone with the link' OR label CONTAINS 'Markdown copy'")).firstMatch.exists)
        capture("fe-share")
        tap(app.buttons["Share by email"])
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 8))
        capture("fe-identity")
        tap(app.buttons["Skip"])
        let recipient = app.textFields.firstMatch
        XCTAssertTrue(recipient.waitForExistence(timeout: 5))
        tap(recipient)
        recipient.typeText("fixture@kebab.example")
        capture("fe-email")
        XCTAssertTrue(app.buttons["Share"].exists)
    }

    private func startFirstShare(_ method: String) throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "dark", newAddress: address)
        try setVisual103("profile/normal", port: 55566)
        let editor = app.textViews["composer-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        tap(editor)
        editor.typeText("The last ferry")
        tap(app.buttons["Send entry"])
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        tap(share)
        XCTAssertTrue(app.buttons[method].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Skip"].exists)
        tap(app.buttons[method])
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 8))
    }

    private func invitationAttempts() throws -> [String: Int] {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:55566/__test/attempts"))
        return try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: url))
    }

    func testFirstExperienceCopyRetry() throws {
        let before = try invitationAttempts()
        try startFirstShare("Copy Link")
        defer { try? setVisual103("profile/normal", port: 55566) }
        let sentinel = "Kebab synthetic marker"
        UIPasteboard.general.string = sentinel
        let name = app.textFields["Name or nickname"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        tap(name)
        name.typeText("Ferry Reader")
        capture("fe-name-keyboard-dark")
        try setVisual103("profile/reject", port: 55566)
        let save = app.buttons["Save and continue"]
        tap(save)
        let error = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn’t save your profile'")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 12))
        XCTAssertEqual(name.value as? String, "Ferry Reader")
        XCTAssertEqual(try invitationAttempts(), before)
        capture("fe-name-retry")
        try setVisual103("profile/normal", port: 55566)
        tap(save)
        let copy = app.buttons["Copy Link"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Share by email"].exists)
        XCTAssertEqual(UIPasteboard.general.string, sentinel)
        XCTAssertEqual(try invitationAttempts(), before)
        capture("fe-copy-confirm")
        tap(copy)
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 10))
        let after = try invitationAttempts()
        XCTAssertEqual(after["create"], (before["create"] ?? 0) + 1)
        XCTAssertEqual(after["deliver"], before["deliver"])
        XCTAssertTrue(UIPasteboard.general.hasURLs)
        capture("fe-link-created")
        tap(app.buttons["Share by email"])
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, "Ferry Reader")
        XCTAssertFalse(save.isEnabled)
        capture("ref-missing-photo")
        tap(app.buttons["Skip"])
        let email = app.textFields["Recipient’s email"]
        XCTAssertTrue(email.waitForExistence(timeout: 6))
        tap(email)
        email.typeText("next@example.invalid")
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Share by email"])
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 8))
        tap(app.buttons["Skip"])
        XCTAssertTrue(email.waitForExistence(timeout: 6))
        XCTAssertEqual(email.value as? String, "next@example.invalid")
        XCTAssertEqual(try invitationAttempts(), after)
    }

    func testFirstExperienceSkipLinkAndCancel() throws {
        let before = try invitationAttempts()
        try startFirstShare("Copy Link")
        let skip = app.buttons["Skip"]
        tap(skip)
        XCTAssertTrue(app.buttons["Copy Link"].waitForExistence(timeout: 6))
        capture("fe-skipped-link")
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Share by email"])
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        capture("ref-new-attempt")
        tap(skip)
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForExistence(timeout: 8))
        dragSheet(distance: 215)
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForNonExistence(timeout: 5))
        app.terminate()
        try launch(as: "arrival", gateway: 55566)
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        tap(share)
        XCTAssertTrue(app.buttons["Share by email"].waitForExistence(timeout: 5))
        tap(app.buttons["Share by email"])
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        XCTAssertEqual(try invitationAttempts(), before)
        capture("ref-relaunch-offer")
    }

    func testFirstExperiencePhotoCancel() throws {
        let before = try invitationAttempts()
        try startFirstShare("Share by email")
        let name = app.textFields["Name or nickname"]
        tap(name)
        name.typeText("Ferry Reader")
        let photo = app.buttons["Add photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 5))
        tap(photo)
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 8))
        capture("fe-picker-open")
        tap(cancel)
        XCTAssertTrue(photo.waitForExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, "Ferry Reader")
        XCTAssertEqual(try invitationAttempts(), before)
        capture("fe-picker-cancel")
        tap(app.buttons["Skip"])
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForExistence(timeout: 8))
        XCTAssertEqual(try invitationAttempts(), before)
        capture("fe-picker-resumed")
    }

    private func pickProfileImage() throws {
        let add = app.buttons["Add photo"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 6))
        tap(add)
        let grid = app.scrollViews["photosView_content_scroll_view"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 10))
        let pickerImages = grid.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] 'Photo,' OR label BEGINSWITH[c] 'Image,'"))
        XCTAssertTrue(pickerImages.firstMatch.waitForExistence(timeout: 6))
        // The system picker marks its thumbnail descendants non-hittable.
        // Use a visible thumbnail center, as in the composer picker probe.
        let viewport = grid.frame.intersection(app.frame)
        let photo = try XCTUnwrap(pickerImages.allElementsBoundByIndex.map(\.frame).first {
            !$0.isEmpty && viewport.contains(CGPoint(x: $0.midX, y: $0.midY))
        })
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: photo.midX, dy: photo.midY)).tap()
        if grid.exists, app.buttons["Choose"].firstMatch.waitForExistence(timeout: 1) {
            tap(app.buttons["Choose"].firstMatch)
        }
        XCTAssertTrue(app.buttons["Remove selected photo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Save and continue"].isEnabled)
    }

    private func avatarStats() throws -> [String: Int] {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:55566/__test/avatars"))
        return try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: url))
    }

    private func newMethod(_ method: String) {
        tap(app.buttons["Back"].firstMatch)
        let row = app.buttons[method]
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        tap(row)
    }

    func testRefinementPhotoOnlyAndRemoval() throws {
        let before = try invitationAttempts()
        let stats = try avatarStats()
        try startFirstShare("Share by email")
        let save = app.buttons["Save and continue"]
        let skip = app.buttons["Skip"]
        let recipient = app.textFields["Recipient’s email"]
        XCTAssertFalse(save.isEnabled)
        capture("ref-neither-dark")
        try pickProfileImage()
        capture("ref-photo-only")
        tap(save)
        XCTAssertTrue(recipient.waitForExistence(timeout: 12))
        XCTAssertEqual(try avatarStats()["uploads"], (stats["uploads"] ?? 0) + 1)
        XCTAssertEqual(try invitationAttempts(), before)
        newMethod("Copy Link")
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Change photo"].exists)
        XCTAssertFalse(save.isEnabled)
        capture("ref-missing-name")
        let name = app.textFields["Name or nickname"]
        tap(name)
        name.typeText("Taylor")
        tap(save)
        let copy = app.buttons["Copy Link"].firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        XCTAssertFalse(skip.exists)
        XCTAssertEqual(try invitationAttempts(), before)
        XCTAssertEqual(try avatarStats()["uploads"], (stats["uploads"] ?? 0) + 1)
        capture("ref-both-confirm")
        newMethod("Share by email")
        XCTAssertTrue(recipient.waitForExistence(timeout: 8))
        XCTAssertFalse(skip.exists)
        capture("ref-complete-bypass")
        UIPasteboard.general.string = "Direct copy sentinel"
        newMethod("Copy Link")
        // The toast can expire before XCTest samples the tree. Check the
        // actual destination and RPC counter instead of relying on the toast.
        let copied = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            UIPasteboard.general.hasURLs
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [copied], timeout: 10), .completed)
        XCTAssertFalse(skip.exists)
        capture("ref-direct-copy")
        let after = try invitationAttempts()
        XCTAssertEqual(after["create"], (before["create"] ?? 0) + 1)
        XCTAssertEqual(after["deliver"], before["deliver"])
        dragSheet(distance: 310)
        XCTAssertTrue(copy.waitForNonExistence(timeout: 6))
        tap(app.buttons["Settings"])
        let edit = app.buttons["Edit profile"]
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(edit)
        let change = app.buttons["Edit photo"]
        XCTAssertTrue(change.waitForExistence(timeout: 6))
        tap(change)
        let remove = app.buttons["Remove photo"]
        XCTAssertTrue(remove.waitForExistence(timeout: 6))
        tap(remove)
        XCTAssertTrue(remove.waitForNonExistence(timeout: 6))
        tap(app.buttons["Save"])
        XCTAssertTrue(app.staticTexts["Account updated"].waitForExistence(timeout: 8))
        capture("ref-photo-removed")
        let back = try XCTUnwrap(app.buttons.matching(identifier: "Back").allElementsBoundByIndex.first { $0.isHittable })
        back.tap()
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(app.buttons["Close settings"])
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 6))
        tap(share)
        XCTAssertTrue(copy.waitForExistence(timeout: 6))
        tap(copy)
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        XCTAssertEqual(name.value as? String, "Taylor")
        XCTAssertTrue(app.buttons["Add photo"].exists)
        XCTAssertEqual(try invitationAttempts(), after)
        capture("ref-reoffer-after-removal")
        try pickProfileImage()
        tap(save)
        XCTAssertTrue(copy.waitForExistence(timeout: 12))
        newMethod("Share by email")
        XCTAssertTrue(recipient.waitForExistence(timeout: 10))
        XCTAssertFalse(skip.exists)
        XCTAssertEqual(try invitationAttempts(), after)
        capture("ref-preserved-name")
    }

    func testRefinementCombinedSaveRetry() throws {
        let before = try invitationAttempts()
        let stats = try avatarStats()
        try startFirstShare("Share by email")
        defer { try? setVisual103("profile/normal", port: 55566) }
        let name = app.textFields["Name or nickname"]
        tap(name)
        name.typeText("Rae")
        try pickProfileImage()
        let save = app.buttons["Save and continue"]
        try setVisual103("profile/reject", port: 55566)
        tap(save)
        let error = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn’t save your profile'")).firstMatch
        XCTAssertTrue(error.waitForExistence(timeout: 15))
        XCTAssertEqual(name.value as? String, "Rae")
        XCTAssertTrue(app.buttons["Remove selected photo"].exists)
        XCTAssertTrue(app.buttons["Skip"].isEnabled)
        XCTAssertEqual(try avatarStats()["active"], stats["active"])
        XCTAssertEqual(try invitationAttempts(), before)
        capture("ref-combined-retry")
        try setVisual103("profile/normal", port: 55566)
        tap(save)
        let recipient = app.textFields["Recipient’s email"]
        XCTAssertTrue(recipient.waitForExistence(timeout: 12))
        XCTAssertEqual(try invitationAttempts(), before)
        XCTAssertEqual(try avatarStats()["active"], (stats["active"] ?? 0) + 1)
        capture("ref-combined-saved")
        newMethod("Share by email")
        XCTAssertTrue(recipient.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Skip"].exists)
        XCTAssertEqual(try invitationAttempts(), before)
    }

    func testFirstExperienceSaveEmail() throws {
        let before = try invitationAttempts()
        try startFirstShare("Share by email")
        let name = app.textFields["Name or nickname"]
        tap(name)
        name.typeText("Avery")
        tap(app.buttons["Save and continue"])
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForExistence(timeout: 10))
        XCTAssertEqual(try invitationAttempts(), before)
        capture("fe-saved-name-email")
    }

    func testFirstExperienceExitAndEmpty() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "light", newAddress: address)
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["No activity yet"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Replies, reactions and reminders will appear here."].exists)
        capture("fe-empty-activity")
        tap(app.buttons["Back"].firstMatch)
        _ = openSearch141()
        let landing = app.staticTexts["Entries you save will appear here."]
        XCTAssertTrue(app.buttons["search-collections"].waitForExistence(timeout: 10))
        XCTAssertFalse(landing.exists)
        capture("fe-empty-search")
        tap(app.buttons["search-random"])
        XCTAssertTrue(app.staticTexts["No entries to revisit yet."].waitForExistence(timeout: 10))
        capture("fe-zero-random")
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Back"].firstMatch)
        let draft = app.textViews["composer-editor"].firstMatch
        tap(draft)
        draft.typeText("Unfinished ferry note")
        tap(app.buttons["Settings"])
        tap(app.buttons["Manage account"])
        tap(app.buttons["Sign out"])
        let stay = app.buttons["Stay signed in"]
        XCTAssertTrue(stay.waitForExistence(timeout: 5))
        capture("fe-stay-signed-in")
        tap(stay)
        app.terminate()
        try launch(as: "arrival", gateway: 55566)
        XCTAssertTrue(draft.waitForExistence(timeout: 10))
        XCTAssertEqual(draft.value as? String, "Unfinished ferry note")
        capture("fe-restored-draft")
    }

    func testFirstExperienceEmptyAgain() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55540, newAddress: address)
        let editor = app.textViews["composer-editor"].firstMatch
        tap(editor)
        editor.typeText("Temporary note")
        tap(app.buttons["Send entry"])
        let action = app.buttons.matching(identifier: "ellipsis").firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 10))
        tap(action)
        let remove = app.buttons["Delete entry"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        let filing = app.buttons["Add to collection"].firstMatch
        print("Delete control \(remove.frame), neighboring filing action \(filing.frame)")
        XCTAssertGreaterThanOrEqual(remove.frame.height, 44)
        XCTAssertFalse(remove.frame.intersects(filing.frame))
        capture("fe-before-delete")
        remove.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let empty = app.staticTexts["No entries here"]
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        capture("fe-empty-again")
        app.terminate()
        try launch(as: "arrival", gateway: 55540)
        XCTAssertTrue(empty.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'normally text'")).firstMatch.exists)
        capture("fe-returning-empty")
    }

    func testFirstExperienceLookupFailureAndDismissal() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, newAddress: address)
        defer { try? setVisual103("profile/normal", port: 55566) }
        let editor = app.textViews["composer-editor"].firstMatch
        tap(editor)
        editor.typeText("The waiting room")
        tap(app.buttons["Send entry"])
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10))
        tap(share)
        let email = app.buttons["Share by email"]
        try setVisual103("profile/unavailable", port: 55566)
        XCTAssertTrue(email.waitForExistence(timeout: 6))
        tap(email)
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForExistence(timeout: 10))
        capture("fe-no-offer-unknown")
        tap(app.buttons["Back"].firstMatch)
        try setVisual103("profile/slow", port: 55566)
        tap(email)
        dragSheet(distance: 240)
        XCTAssertTrue(email.waitForNonExistence(timeout: 6))
        try setVisual103("profile/normal", port: 55566)
        tap(share)
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        tap(email)
        let skip = app.buttons["Skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        capture("fe-fresh-after-failure")
        dragSheet(distance: 240)
        XCTAssertTrue(skip.waitForNonExistence(timeout: 5))
        tap(share)
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        tap(email)
        XCTAssertTrue(skip.waitForExistence(timeout: 8))
        XCTAssertFalse(app.textFields["Recipient’s email"].exists)
        capture("ref-dismiss-reoffer")
    }

    func testFirstExperienceCollectionDraft() throws {
        let address = "arrival-fe-\(UUID().uuidString.lowercased())@kebab.example"
        try launch(as: "arrival", gateway: 55566, appearance: "light", newAddress: address)
        let editor = app.textViews["composer-editor"].firstMatch
        let tabs = app.scrollViews["collection-navigation"]
        let save = app.buttons["collection-name-submit"]
        tap(app.buttons["New collection"])
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        tap(field)
        field.typeText("Coast")
        tap(save)
        XCTAssertTrue(tabs.buttons["Coast"].waitForExistence(timeout: 8))
        let guidance = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'No entries here'")).firstMatch
        XCTAssertTrue(guidance.waitForExistence(timeout: 8))
        capture("fe-empty-parent")
        tap(app.buttons["Collection actions"])
        let sub = app.buttons["New sub-collection"]
        XCTAssertTrue(sub.waitForExistence(timeout: 6))
        tap(sub)
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        tap(field)
        field.typeText("Ferries")
        tap(save)
        let child = tabs.buttons["Coast, Ferries"]
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        XCTAssertTrue(guidance.waitForExistence(timeout: 8))
        capture("fe-empty-child")
        tap(editor)
        editor.typeText("Tide at dawn")
        app.terminate()
        try launch(as: "arrival", gateway: 55566, appearance: "light")
        XCTAssertTrue(child.waitForExistence(timeout: 10))
        XCTAssertTrue(child.isSelected)
        XCTAssertEqual(editor.value as? String, "Tide at dawn")
        capture("fe-child-draft")
        tap(app.buttons["Send entry"])
        let row = app.staticTexts["Tide at dawn"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        capture("fe-child-captured")
        let clue = openSearch141()
        search141("Tide", field: clue)
        let result = match141("Tide at dawn")
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        capture("fe-child-found")
        tap(result)
        XCTAssertTrue(app.staticTexts["Tide at dawn"].firstMatch.waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(clue.waitForExistence(timeout: 6))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        XCTAssertTrue(child.isSelected)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label == 'Tide at dawn'")).count, 1)
    }

    private func openInvitationFixture(_ fixture: String) {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "http://127.0.0.1:55566/open-invitation/\(fixture)")!)
        let link = safari.links["Open invitation fixture"]
        XCTAssertTrue(link.waitForExistence(timeout: 12))
        link.tap()
        let open = safari.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 4) { open.tap() }
        // On a blank simulator Safari can drop the first tap while closing
        // the start-page overlay. Only retry on the original fixture page.
        if !app.wait(for: .runningForeground, timeout: 3), safari.state == .runningForeground, link.isHittable {
            link.tap()
            if open.waitForExistence(timeout: 4) { open.tap() }
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12))
    }

    func testClient114InvitationReplacementAndActivityBack() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let accept = app.buttons["invitation-accept"]
        let notNow = app.buttons["invitation-not-now"]
        let teaser = app.staticTexts["invitation-teaser"]
        XCTAssertFalse(app.staticTexts["Invitation 114 second conversation"].exists)
        openInvitationFixture("recipient")
        XCTAssertTrue(accept.waitForExistence(timeout: 10))
        XCTAssertTrue(teaser.label.hasPrefix("First invitation teaser."))
        XCTAssertLessThanOrEqual(teaser.label.count, 281)
        XCTAssertLessThanOrEqual(teaser.frame.height, 90)
        capture("114-first-invitation-dark")
        tap(notNow)
        XCTAssertTrue(accept.waitForNonExistence(timeout: 6))
        XCTAssertFalse(app.buttons["shared-entry-people"].exists)
        openInvitationFixture("recipient")
        XCTAssertTrue(accept.waitForExistence(timeout: 10))
        openInvitationFixture("second")
        waitFor(teaser, label: "Invitation 114 second conversation")
        XCTAssertEqual(app.buttons.matching(identifier: "invitation-accept").count, 1)
        capture("114-replacement-invitation-dark")
        tap(accept)
        XCTAssertTrue(app.buttons["shared-entry-people"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Invitation 114 second conversation"].exists)
        XCTAssertFalse(accept.exists)
        XCTAssertFalse(app.buttons["Try Again"].exists)
        capture("114-canonical-entry-after-acceptance")

        tap(app.buttons["Back"].firstMatch)
        let activity = app.buttons["notifications-bell"]
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        tap(activity)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        let row = app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        XCTAssertFalse(row.images["chevron.right"].exists)
        XCTAssertFalse(app.buttons["Paste invitation link"].exists)
        capture("114-activity-center-dark")
        tap(row)
        XCTAssertTrue(app.buttons["shared-entry-people"].waitForExistence(timeout: 10))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 10))
    }

    func testClient114OfflineAcceptanceRelaunch() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let accept = app.buttons["invitation-accept"]
        openInvitationFixture("offline")
        XCTAssertTrue(accept.waitForExistence(timeout: 10))
        try setVisual103("network/down", port: 55566)
        defer { try? setVisual103("network/up", port: 55566) }
        tap(accept)
        XCTAssertTrue(app.buttons["Try Again"].waitForExistence(timeout: 20))
        capture("114-offline-queued-acceptance")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["Try Again"].waitForExistence(timeout: 20))
        try setVisual103("network/up", port: 55566)
        XCTAssertTrue(app.staticTexts["Invitation 114 offline conversation"].waitForExistence(timeout: 25))
        XCTAssertTrue(app.buttons["shared-entry-people"].exists)
        capture("134-offline-invitation-recovered")
    }

    func testClient114RetainsInvitationThroughSignup() throws {
        continueAfterFailure = false
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-kebab.appearance", "light"]
        app.launchEnvironment = [
            "KEBAB_MULTIPLAYER_SUPABASE_URL": "http://127.0.0.1:55566",
            "KEBAB_MULTIPLAYER_SUPABASE_KEY": "local-simulator"
        ]
        app.launch()
        let welcome = app.buttons["Continue with email"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 12))
        openInvitationFixture("new-account")
        XCTAssertTrue(welcome.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Sign in to see your invitation"].exists)
        XCTAssertFalse(app.buttons["Paste invitation link"].exists)
        capture("114-auth-unchanged")
        app.terminate()
        app.launch()
        XCTAssertTrue(welcome.waitForExistence(timeout: 12))
        let response = try Data(contentsOf: URL(string: "http://127.0.0.1:55566/__test/invitation/new-email")!)
        let email = try XCTUnwrap(String(data: response, encoding: .utf8))
        tap(welcome)
        let field = app.textFields.firstMatch
        tap(field)
        field.typeText(email)
        tap(app.buttons["Next"])
        XCTAssertTrue(app.staticTexts["Enter your code"].waitForExistence(timeout: 10))
        let mailRow = try XCTUnwrap(mail().first { row in
            (row["To"] as? [[String: String]])?.contains { $0["Address"] == email } == true
        })
        let id = try XCTUnwrap(mailRow["ID"] as? String)
        let url = URL(string: "http://127.0.0.1:55543/api/v1/message/\(id)")!
        let message = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let body = (message["Text"] as? String ?? "") + (message["HTML"] as? String ?? "")
        let range = try XCTUnwrap(body.range(of: #"\d{6}"#, options: .regularExpression))
        app.typeText(String(body[range]))
        let accept = app.buttons["invitation-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["invitation-inviter"].exists)
        let notNow = app.buttons["invitation-not-now"]
        XCTAssertEqual(accept.label, "Accept")
        XCTAssertEqual(notNow.label, "Not Now")
        XCTAssertGreaterThanOrEqual(accept.frame.height, 44)
        XCTAssertGreaterThanOrEqual(notNow.frame.height, 44)
        XCTAssertTrue(notNow.isHittable)
        let readingOrder = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@", ["invitation-inviter", "invitation-accept", "invitation-not-now"]
        )).allElementsBoundByIndex.map(\.identifier)
        XCTAssertEqual(readingOrder, ["invitation-inviter", "invitation-accept", "invitation-not-now"])
        capture("114-invitation-after-signup-large")
        tap(accept)
        XCTAssertTrue(app.buttons["shared-entry-people"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Invitation 114 welcome conversation"].exists)
        capture("fe-arrived-after-signup")
    }

    // Run separately after Apple's CDN has published the production association.
    func testClient114CanonicalUniversalLink() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(URL(string: "http://127.0.0.1:55566/open-universal")!)
        let link = safari.links["Open universal-link fixture"]
        XCTAssertTrue(link.waitForExistence(timeout: 12))
        link.tap()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12))
        let accept = app.buttons["invitation-accept"]
        let entry = app.staticTexts["Invitation 114 HTTPS conversation"]
        let openedOrPreview = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            accept.exists || entry.exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [openedOrPreview], timeout: 12), .completed)
        if accept.exists {
            XCTAssertFalse(app.staticTexts["Entry"].exists)
            XCTAssertEqual(app.staticTexts["invitation-teaser"].label, "Invitation 114 HTTPS conversation")
            capture("114-canonical-universal-link")
            tap(accept)
        }
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 12))
        XCTAssertTrue(entry.exists)
        capture("114-canonical-universal-link-entry")
    }

    func testHostedClient114InvitationAcceptance() throws {
        continueAfterFailure = false
        let fixture = URL(string: "http://127.0.0.1:55565")!
        let session = try JSONDecoder().decode(FocusSession.self, from: Data(contentsOf: fixture.appendingPathComponent("session")))
        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-multiplayer_production_qa", "YES",
                               "-multiplayer_realtime_v1", "YES", "-kebab.appearance", "light"]
        app.launchEnvironment = [
            "KEBAB_MULTIPLAYER_SUPABASE_URL": session.origin,
            "KEBAB_MULTIPLAYER_SUPABASE_KEY": session.publishable,
            "KEBAB_MULTIPLAYER_QA_EMAIL": session.email,
            "KEBAB_MULTIPLAYER_QA_OTP": session.otp
        ]
        app.launch()
        XCTAssertTrue(app.buttons["notifications-bell"].waitForExistence(timeout: 30))
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        safari.open(fixture.appendingPathComponent("invitation"))
        let link = safari.links["Open hosted invitation"]
        XCTAssertTrue(link.waitForExistence(timeout: 12))
        link.tap()
        if !app.wait(for: .runningForeground, timeout: 4) {
            let handoff = safari.links["Open in Kebab"]
            if handoff.waitForExistence(timeout: 4) {
                handoff.tap()
                let open = safari.buttons["Open"].firstMatch
                if open.waitForExistence(timeout: 4) { open.tap() }
            } else {
                // A freshly booted simulator can drop Safari's first tap.
                // Dispatch the same HTTPS URL for the installed-app assertion.
                let page = try String(contentsOf: fixture.appendingPathComponent("invitation"), encoding: .utf8)
                let range = try XCTUnwrap(page.range(of: #"https://guser4579.github.io/kebab/#[A-Za-z0-9_-]{43}"#,
                                                       options: .regularExpression))
                app.open(try XCTUnwrap(URL(string: String(page[range]))))
            }
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12))

        let accept = app.buttons["invitation-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts["invitation-teaser"].label, "Hosted Build 114 invitation fixture")
        XCTAssertFalse(app.staticTexts["Entry"].exists)
        capture("114-hosted-native-preview")
        tap(accept)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Hosted Build 114 invitation fixture"].exists)
        XCTAssertFalse(accept.exists)
        capture("114-hosted-native-entry")

        let done = expectation(description: "Verify and retire hosted invitation fixtures")
        Task {
            var finish = URLRequest(url: fixture.appendingPathComponent("finish"), timeoutInterval: 12)
            finish.httpMethod = "POST"
            do {
                let (_, result) = try await URLSession.shared.data(for: finish)
                XCTAssertEqual((result as? HTTPURLResponse)?.statusCode, 200)
            } catch { XCTFail("Fixture verification signal failed") }
            done.fulfill()
        }
        wait(for: [done], timeout: 15)
    }

    func testClient114InvitationWithReduceMotion() throws {
        continueAfterFailure = false
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let accessibility = settings.staticTexts["Accessibility"].firstMatch
        for _ in 0..<4 where !accessibility.isHittable { settings.swipeUp() }
        XCTAssertTrue(accessibility.waitForExistence(timeout: 5))
        accessibility.tap()
        let motion = settings.staticTexts["Motion"].firstMatch
        XCTAssertTrue(motion.waitForExistence(timeout: 5))
        motion.tap()
        let reduceMotion = settings.switches["Reduce Motion"]
        XCTAssertTrue(reduceMotion.waitForExistence(timeout: 5))
        let enabled = reduceMotion.value as? String == "1"
        let toggle = reduceMotion.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        if !enabled { toggle.tap() }
        defer {
            if !enabled {
                settings.activate()
                if reduceMotion.value as? String == "1" { toggle.tap() }
            }
        }
        waitFor(reduceMotion, value: "1", timeout: 5)
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        openInvitationFixture("expiry")
        XCTAssertTrue(app.staticTexts["This invitation has expired."].waitForExistence(timeout: 10))
        capture("114-invitation-reduce-motion")
        tap(app.buttons["Done"])
        XCTAssertTrue(app.staticTexts["This invitation has expired."].waitForNonExistence(timeout: 6))
    }

    func testClient114SenderEmailAndCopy() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        let title = "New invitation fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let entry = app.staticTexts[String(title)]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        let share = app.buttons["Share entry"].firstMatch
        tap(share)
        let emailAction = app.buttons["Share by email"]
        XCTAssertTrue(emailAction.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Manage invitations"].exists)
        capture("114-author-share-sheet")
        tap(emailAction)
        if app.buttons["Skip"].waitForExistence(timeout: 2) {
            tap(app.buttons["Skip"])
        }
        let email = app.textFields["Recipient’s email"]
        XCTAssertTrue(email.waitForExistence(timeout: 6))
        tap(email)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        capture("114-share-sheet-keyboard")
        email.typeText("inbox@example.invalid")
        tap(app.buttons["Share"].firstMatch)
        XCTAssertTrue(app.staticTexts["Invitation sent"].waitForExistence(timeout: 10))
        capture("114-author-invitation-sent")
        let copy = app.buttons["Copy Link"]
        tap(copy)
        XCTAssertTrue(app.buttons["Skip"].waitForExistence(timeout: 8))
        capture("ref-after-delivery")
        tap(app.buttons["Skip"])
        XCTAssertTrue(copy.waitForExistence(timeout: 5))
        tap(copy)
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Manage invitations"].exists)
        XCTAssertFalse(app.buttons["Revoke older link"].exists)
        XCTAssertFalse(app.staticTexts["One person can accept the link."].exists)
        capture("114-author-link-copied")
    }

    private func waitFor(_ element: XCUIElement, label: String, timeout: TimeInterval = 10) {
        let match = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: timeout), .completed)
    }

    func testClient115ActivityNavigationPreservesScrolledOrigin() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let activity = app.buttons["notifications-bell"]
        tap(activity)
        let center = app.staticTexts["Activity Center"]
        XCTAssertTrue(center.waitForExistence(timeout: 8))
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 12))
        app.scrollViews.firstMatch.swipeUp(velocity: .slow)
        let choices = rows.allElementsBoundByIndex
        let middle = app.frame.midY
        let row = try XCTUnwrap(choices.first { $0.isHittable && abs($0.frame.midY - middle) < 95 })
        let y = row.frame.midY
        capture("115-activity-before-push")

        for round in 0..<3 {
            tap(row)
            let detail = app.staticTexts["Entry"]
            XCTAssertTrue(detail.waitForExistence(timeout: 10))
            XCTAssertFalse(center.isHittable)
            if round == 1 {
                let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.006, dy: 0.47))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.81, dy: 0.47))
                edge.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
            } else {
                tap(app.buttons["Back"].firstMatch)
            }
            XCTAssertTrue(center.waitForExistence(timeout: 10))
            XCTAssertTrue(row.isHittable)
            XCTAssertEqual(row.frame.midY, y, accuracy: 3)
        }
        capture("115-activity-after-pop")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        let feedEntry = app.staticTexts["Activity navigation fixture 27"]
        XCTAssertTrue(feedEntry.waitForExistence(timeout: 10))
        tap(feedEntry)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        XCTAssertTrue(feedEntry.isHittable)
    }

    func testClient123ActivityAlignmentLight() throws {
        try verifyActivityHeader123(appearance: "light", includeComment: true)
    }

    func testClient123ActivityAlignmentDark() throws {
        try verifyActivityHeader123(appearance: "dark")
    }

    private func verifyActivityHeader123(appearance: String, includeComment: Bool = false) throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: appearance)
        tap(app.buttons["notifications-bell"])
        let activity = app.staticTexts["Activity Center"]
        let back = app.buttons["Back"].firstMatch
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 12))
        let activityTitle = activity.frame
        let activityBack = back.frame
        capture("123-activity-initial")
        app.scrollViews.firstMatch.swipeUp(velocity: .slow)
        let row = try XCTUnwrap(rows.allElementsBoundByIndex.first {
            $0.isHittable && abs($0.frame.midY - app.frame.midY) < 95
        })
        let rowY = row.frame.midY
        XCTAssertEqual(activity.frame, activityTitle)
        XCTAssertEqual(back.frame, activityBack)
        capture("123-activity-scrolled")

        tap(row)
        let entry = app.staticTexts["Entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        let entryTitle = entry.frame
        let entryBack = back.frame
        capture("123-entry-header")
        tap(back)
        XCTAssertTrue(activity.waitForExistence(timeout: 8))
        XCTAssertTrue(row.isHittable)
        XCTAssertEqual(row.frame.midY, rowY, accuracy: 3)
        XCTAssertEqual(activity.frame, activityTitle)
        XCTAssertEqual(back.frame, activityBack)
        capture("123-activity-return")

        if includeComment {
            tap(row)
            XCTAssertTrue(entry.waitForExistence(timeout: 10))
            let reply = app.textViews["composer-editor"].firstMatch
            clearComposerFixtureIfNeededInPlace(reply)
            let sample = "Header comparison " + UUID().uuidString.prefix(5)
            tap(reply)
            reply.typeText(String(sample))
            tap(app.buttons["Send comment"])
            let body = app.staticTexts[String(sample)].firstMatch
            XCTAssertTrue(body.waitForExistence(timeout: 12))
            XCTAssertTrue(commentAction("Open comment").waitForExistence(timeout: 10))
            scrollToBody(body)
            tap(body)
            let comment = app.staticTexts["Comment"]
            XCTAssertTrue(comment.waitForExistence(timeout: 10))
            capture("123-comment-header")
            XCTAssertEqual(comment.frame.midY, entryTitle.midY, accuracy: 0.5)
            XCTAssertEqual(back.frame, entryBack)
        }

        print("header activityTitle=\(activityTitle) activityBack=\(activityBack) entryTitle=\(entryTitle) entryBack=\(entryBack)")
        XCTAssertEqual(activityTitle.midX, entryTitle.midX, accuracy: 0.5)
        XCTAssertEqual(activityTitle.midY, entryTitle.midY, accuracy: 0.5)
        XCTAssertEqual(activityTitle.height, entryTitle.height, accuracy: 0.5)
        XCTAssertEqual(activityBack, entryBack)
    }

    func testClient123CompactComposerLight() throws {
        try verifyComposer123(appearance: "light")
    }

    func testClient123CompactComposerDark() throws {
        try verifyComposer123(appearance: "dark")
    }

    func testClient123CompactComposerAccessibilityLarge() throws {
        try verifyComposer123(appearance: "dark", oneLine: "A note")
    }

    func testClient123CompactComposerReduceMotion() throws {
        try withReduceMotion { try verifyComposer123(appearance: "light") }
    }

    func testActivityAccessibility136ComposerLargeLight() throws {
        try verifyComposer123(appearance: "light", oneLine: "A note", checksControlAlignment: true, viewer: "blake")
    }

    func testActivityAccessibility136ComposerLargerDark() throws {
        try verifyComposer123(appearance: "dark", oneLine: "A note", checksControlAlignment: true)
    }

    func testActivityAccessibility136ComposerDefault() throws {
        try verifyComposer123(appearance: "light", oneLine: "A note", checksControlAlignment: true, preservesDefaultHeight: true)
    }

    private func verifyComposer123(appearance: String, oneLine: String = "Make an entry",
                                   checksControlAlignment: Bool = false, preservesDefaultHeight: Bool = false,
                                   viewer: String = "avery") throws {
        try launch(as: viewer, gateway: 55566, fixture: "invitation-114", appearance: appearance)
        let editor = app.textViews["composer-editor"].firstMatch
        let capsule = app.descendants(matching: .any)["composer-capsule"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let mic = app.buttons["Start dictation"]
        let send = app.buttons["Send entry"].firstMatch
        let extra = " and keep writing until it wraps into two or more lines."
        let removeLink = app.buttons["Remove link"].firstMatch
        if removeLink.exists {
            tap(removeLink)
            XCTAssertTrue(removeLink.waitForNonExistence(timeout: 5))
        }
        // A previous interrupted run can leave this synthetic fixture open.
        if editor.value as? String == oneLine + extra {
            tap(send)
            XCTAssertTrue(send.waitForNonExistence(timeout: 6))
        }
        func snapshot(_ state: String) {
            print("composer \(state) capsule=\(capsule.frame) editor=\(editor.frame) plus=\(plus.frame) mic=\(mic.frame)")
            capture("123-composer-\(state)")
        }

        XCTAssertEqual(editor.label, "Make an entry")
        XCTAssertTrue(send.waitForNonExistence(timeout: 5))
        let idleHeight = capsule.frame.height
        if preservesDefaultHeight { XCTAssertEqual(idleHeight, 48, accuracy: 1) }
        if checksControlAlignment {
            for control in [plus, mic] {
                XCTAssertGreaterThanOrEqual(control.frame.width, 43.5)
                XCTAssertGreaterThanOrEqual(control.frame.height, 43.5)
                XCTAssertEqual(control.frame.midY, capsule.frame.midY, accuracy: 1.5)
            }
        }
        snapshot("empty")
        tap(editor)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            keyboard.frame.height > 150 && capsule.frame.maxY <= keyboard.frame.minY + 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 8), .completed)
        XCTAssertFalse(send.exists)
        snapshot("focused")
        editor.typeText(oneLine)
        XCTAssertEqual(editor.value as? String, oneLine)
        XCTAssertTrue(send.waitForExistence(timeout: 5))
        XCTAssertTrue(send.isEnabled)
        XCTAssertEqual(capsule.frame.height, idleHeight, accuracy: 1)
        if checksControlAlignment {
            XCTAssertGreaterThanOrEqual(send.frame.width, 43.5)
            XCTAssertGreaterThanOrEqual(send.frame.height, 43.5)
            XCTAssertEqual(send.frame.midY, plus.frame.midY, accuracy: 1)
        }
        snapshot("one-line")

        let bottom = capsule.frame.maxY
        let plusY = plus.frame.midY
        let micY = mic.frame.midY
        let sendY = send.frame.midY
        editor.typeText(extra)
        XCTAssertGreaterThan(capsule.frame.height, idleHeight + 8)
        XCTAssertEqual(capsule.frame.maxY, bottom, accuracy: 1)
        XCTAssertEqual(plus.frame.midY, plusY, accuracy: 1)
        XCTAssertEqual(mic.frame.midY, micY, accuracy: 1)
        XCTAssertEqual(send.frame.midY, sendY, accuracy: 1)
        snapshot("wrapped")

        tap(plus)
        selectComposerPhoto()
        assertPhotoPreviews(1)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: send)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        snapshot("attachment")
        openRichComposer121()
        XCTAssertTrue(app.textViews["full-screen-text-editor"].firstMatch.waitForExistence(timeout: 8))
        assertPhotoPreviews(1)
        if checksControlAlignment {
            let attachments = app.buttons["full-screen-attachments-toggle"].firstMatch
            let close = app.buttons["Close editor"]
            let submit = app.buttons["full-screen-editor-submit"].firstMatch
            for control in [attachments, close, submit] {
                XCTAssertTrue(control.exists)
                XCTAssertGreaterThanOrEqual(control.frame.width, 43.5)
                XCTAssertGreaterThanOrEqual(control.frame.height, 43.5)
            }
            XCTAssertEqual(close.frame.midY, submit.frame.midY, accuracy: 1)
        }
        capture("123-composer-rich-text")
        tap(app.buttons["Close editor"])
        XCTAssertTrue(app.textViews["full-screen-text-editor"].firstMatch.waitForNonExistence(timeout: 6))
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        XCTAssertTrue(attachmentPreviews.waitForNonExistence(timeout: 5))
        XCTAssertEqual(editor.value as? String, oneLine + extra)
        tap(send)
        XCTAssertTrue(send.waitForNonExistence(timeout: 6))
    }

    private func clearComposerFixtureIfNeededInPlace(_ editor: XCUIElement) {
        guard let existing = editor.value as? String, !existing.isEmpty else { return }
        tap(editor)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey(.delete, modifierFlags: [])
        let empty = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (editor.value as? String ?? "").isEmpty
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [empty], timeout: 6), .completed)
    }

    func testClient115UnifiedContextualSheets() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        tap(app.buttons["composer-options-toggle"].firstMatch)
        capture("119-composer-plus")
        tap(app.buttons["composer-options-toggle"].firstMatch)
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let title = "Sheet interaction fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts[String(title)]
        scrollToBody(body)
        XCTAssertFalse(app.buttons["Edit entry"].exists)
        XCTAssertFalse(app.buttons["Add to collection"].exists)
        tap(try XCTUnwrap(moreAction(above: body)))
        let actions = app.buttons["Edit entry"]
        XCTAssertTrue(actions.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Entry actions"].exists)
        capture("119-entry-actions-light")
        dragSheet(distance: 31)
        XCTAssertTrue(actions.exists)

        tap(app.buttons["Remind me"].firstMatch)
        let reminder = app.staticTexts["Remind me"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        XCTAssertFalse(actions.exists)
        capture("115-reminder-light")
        dragSheet(distance: 137)
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 8))

        let share = app.buttons["Share entry"].firstMatch
        tap(share)
        let sharing = app.buttons["Copy Link"]
        XCTAssertTrue(sharing.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["Share entry"].exists)
        capture("119-share-light")
        tap(app.buttons["Share by email"])
        if app.buttons["Skip"].waitForExistence(timeout: 2) {
            tap(app.buttons["Skip"])
        }
        XCTAssertTrue(app.textFields["Recipient’s email"].waitForExistence(timeout: 6))
        tap(app.textFields["Recipient’s email"])
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        capture("115-share-keyboard-light")
        dragSheet(distance: 138)
        XCTAssertTrue(app.staticTexts["Share by email"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))

        let collection = app.buttons["Sheet fixture"]
        XCTAssertTrue(collection.waitForExistence(timeout: 8))
        tap(collection)
        tap(app.buttons["Collection actions"])
        let collectionActions = app.buttons["Rename collection"]
        XCTAssertTrue(collectionActions.waitForExistence(timeout: 8))
        capture("115-collection-actions-light")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        XCTAssertTrue(collectionActions.waitForNonExistence(timeout: 8))
    }

    func testClient115UnsyncedEditUsesSharedConfirmation() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let title = "Unsynced edit fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"])
        let body = app.staticTexts[String(title)]
        scrollToBody(body)
        func openEditor() throws {
            tap(try XCTUnwrap(moreAction(above: body)))
            let edit = app.buttons["Edit entry"]
            XCTAssertTrue(edit.waitForExistence(timeout: 8))
            tap(edit)
        }
        try openEditor()
        let save = app.buttons["full-screen-editor-submit"]
        XCTAssertTrue(save.waitForExistence(timeout: 8))
        let editor = app.textViews.firstMatch
        tap(editor)
        editor.typeText(" Conflict fixture, Build 115")
        tap(save)
        XCTAssertTrue(save.waitForNonExistence(timeout: 8))
        try openEditor()

        let discard = app.buttons["Discard edit"].firstMatch
        XCTAssertTrue(discard.waitForExistence(timeout: 10))
        tap(discard)
        let confirmation = app.staticTexts["Discard this unsynced edit?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 8))
        capture("115-discard-edit-dark")
        dragSheet(distance: 135)
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Retry save"].exists)

        tap(discard)
        XCTAssertTrue(confirmation.waitForExistence(timeout: 8))
        tap(discard)
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Retry save"].waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Close editor"].exists)
    }

    func testClient116SheetPerimeterLight() throws {
        try exerciseSheetPerimeter(appearance: "light")
    }

    func testClient116SheetPerimeterDark() throws {
        try exerciseSheetPerimeter(appearance: "dark")
    }

    private func exerciseSheetPerimeter(appearance: String) throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: appearance)
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let title = "Sheet geometry fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts[String(title)]
        scrollToBody(body)

        func openActions() throws {
            tap(try XCTUnwrap(moreAction(above: body)))
            XCTAssertTrue(app.buttons["Edit entry"].waitForExistence(timeout: 8))
        }

        try openActions()
        let actions = app.buttons["Edit entry"]
        XCTAssertTrue(app.buttons["Delete entry"].isHittable)
        capture("116-entry-actions-\(appearance)")
        let restingY = actions.frame.minY
        dragSheet(distance: 28)
        XCTAssertTrue(actions.isHittable)
        // XCUI can report idleness before the compositor finishes the spring.
        let settled = expectation(description: "Canceled sheet drag finishes returning to rest")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { settled.fulfill() }
        wait(for: [settled], timeout: 3)
        XCTAssertEqual(actions.frame.minY, restingY, accuracy: 0.1)
        capture("116-canceled-drag-\(appearance)")

        tap(app.buttons["Remind me"].firstMatch)
        let reminder = app.staticTexts["Remind me"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        XCTAssertFalse(actions.exists)
        let tomorrow = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 8))
        tap(tomorrow)
        tap(app.buttons["Next"])
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "Add a note for later")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        let keyboard = app.keyboards.firstMatch
        capture("116-reminder-before-keyboard-\(appearance)")
        tap(note)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
        capture("116-reminder-keyboard-\(appearance)")
        dragSheet(distance: 145)
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 8))
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8))
        capture("116-after-dismissal-\(appearance)")

        tap(app.buttons["Share entry"].firstMatch)
        let share = app.buttons["Copy Link"]
        XCTAssertTrue(share.waitForExistence(timeout: 8))
        capture("116-share-\(appearance)")
        tap(app.buttons["Share by email"])
        tap(app.textFields["Recipient’s email"])
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
        capture("116-share-keyboard-\(appearance)")
        let shareBack = try XCTUnwrap(app.buttons.matching(identifier: "Back").allElementsBoundByIndex.first {
            $0.isEnabled && $0.frame.width > app.frame.width / 2
        })
        tap(shareBack)
        XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8))
        XCTAssertTrue(share.exists)
        capture("116-share-after-keyboard-\(appearance)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        XCTAssertTrue(share.waitForNonExistence(timeout: 8))

        try openActions()
        tap(app.buttons["Delete entry"])
        XCTAssertTrue(actions.waitForNonExistence(timeout: 8))
        XCTAssertTrue(body.waitForNonExistence(timeout: 8))
    }

    func testClient117ActivityFailureRecoversByPulling() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        try setVisual103("activity/slow-failure", port: 55566)
        defer { try? setVisual103("activity/normal", port: 55566) }
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["activity-load-failed"].waitForExistence(timeout: 12))
        assertQuietActivity()
        try setVisual103("activity/normal", port: 55566)
        pullActivity()
        let row = app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
    }

    func testClient117PostedPhotoFailureAndRecovery() throws {
        try setVisual103("media/fail", port: 55568)
        defer { try? setVisual103("media/normal", port: 55568) }
        try launch(as: "blake", gateway: 55568, fixture: "visual-104", appearance: "light")
        let body = app.staticTexts["Build 117 photo recovery fixture"].firstMatch
        scrollToBody(body)
        tap(body)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))

        let tile = app.buttons["posted-image-0"].firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 8))
        tap(tile)
        let retry = app.buttons["Retry photo"]
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(close.frame.height, 44)
        capture("117-photo-retry-light")

        try setVisual103("media/slow", port: 55568)
        tap(retry)
        let loading = app.descendants(matching: .any).matching(identifier: "photo-loading").firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 3))
        capture("117-photo-loading-light")
        XCTAssertTrue(loading.waitForNonExistence(timeout: 12))
        XCTAssertFalse(retry.exists)
        capture("117-photo-recovered-light")
        tap(close)

        let gallery = app.scrollViews["posted-image-gallery"].firstMatch
        gallery.swipeLeft()
        gallery.swipeLeft()
        let last = app.buttons["posted-image-2"].firstMatch
        XCTAssertTrue(last.isHittable)
        tap(last)
        let unavailable = app.staticTexts["Photo unavailable"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 10))
        XCTAssertFalse(retry.exists)
        capture("117-photo-unavailable-light")
        tap(close)
        XCTAssertTrue(app.staticTexts["Entry"].isHittable)
    }

    func testClient117SearchReturnsToTheQuery() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let term = "Retrieval" + UUID().uuidString.prefix(5)
        let title = "Keep this \(term) for later"
        tap(draft)
        draft.typeText(title)
        tap(app.buttons["Send entry"].firstMatch)
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10))
        tap(app.buttons["Search"].firstMatch)
        let search = app.textFields["search-thoughts-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        tap(search)
        search.typeText(String(term))
        let hit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", String(term))).firstMatch
        XCTAssertTrue(hit.waitForExistence(timeout: 15))
        capture("117-search-live-query")
        tap(hit)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertEqual(search.value as? String, String(term))
        let clear = app.buttons["Clear search"]
        XCTAssertGreaterThanOrEqual(clear.frame.height, 44)
        tap(clear)
        XCTAssertFalse(clear.exists)
    }

    func testClient117CollectionEditorDoesNotRefocusAfterClosing() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let create = app.buttons["New collection"].firstMatch
        let close = app.buttons["sheet-grabber"]
        let name = app.textFields["Collection name"]
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<2 {
            tap(create)
            XCTAssertTrue(close.waitForExistence(timeout: 8))
            dragSheet(distance: 174)
            XCTAssertTrue(name.waitForNonExistence(timeout: 8))
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 8))
            XCTAssertTrue(create.isHittable)
        }
        capture("117-collection-cancel-keeps-feed")
    }

    func testCollectionNaming148BeforeAndReminderReference() throws {
        try launch(as: "avery", gateway: 55593, fixture: "naming-148", appearance: "light")
        tap(app.buttons["New collection"].firstMatch)
        let close = app.buttons["Close collection editor"]
        XCTAssertTrue(close.waitForExistence(timeout: 6))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        capture("148-baseline-name-full-screen")
        tap(close)
        XCTAssertTrue(close.waitForNonExistence(timeout: 6))
        try captureCollectionNamingReminderReference148()
    }

    private func captureCollectionNamingReminderReference148() throws {
        let body = try openCollectionNamingFixtureEntry148()
        tap(try XCTUnwrap(moreAction(above: body)))
        tapVisible146(app.buttons["Remind me"].firstMatch)
        let tomorrow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
        tapVisible146(tomorrow)
        tapVisible146(app.buttons["Next"].firstMatch)
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == %@", "Add a note for later")).firstMatch
        tapVisible146(note)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        capture("148-reference-reminder-keyboard")
        dragSheet(distance: 175)
        XCTAssertTrue(note.waitForNonExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
    }

    private func openCollectionNamingFixtureEntry148() throws -> XCUIElement {
        let field = openSearch141()
        search141("141 Foxen workflow", field: field)
        let match = match141("Foxen workflow")
        XCTAssertTrue(match.waitForExistence(timeout: 10))
        tap(match)
        let body = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "141 Foxen workflow")).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 8))
        return body
    }

    func testCollectionNaming148FeedAndPersistence() throws {
        try launch(as: "avery", gateway: 55593, fixture: "naming-148", appearance: "light")
        let tabs = app.scrollViews["collection-navigation"]
        let field = app.textFields["collection-name-field"]
        let primary = app.buttons["collection-name-submit"]
        let suffix = String(UUID().uuidString.prefix(4))
        let name = "Field notes for the northern route and the long walk home " + suffix
        let childName = "Tide notebook " + suffix
        tap(app.buttons["New collection"].firstMatch)
        verifyCollectionNameKeyboard148(title: "Name collection", shot: "148-name-light-keyboard")
        XCTAssertEqual(field.placeholderValue, "Collection name")
        XCTAssertFalse(primary.isEnabled)
        field.typeText("   ")
        XCTAssertFalse(primary.isEnabled)
        field.typeText(name + "   ")
        XCTAssertTrue(primary.isEnabled)
        field.typeText("\n")
        XCTAssertTrue(field.waitForNonExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons[name].waitForExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons[name].isSelected)

        tap(app.buttons["Collection actions"].firstMatch)
        tapVisible146(app.buttons["Rename collection"].firstMatch)
        verifyCollectionNameKeyboard148(title: "Rename collection", shot: "148-name-light-long-prefill")
        XCTAssertEqual(field.value as? String, name)
        XCTAssertFalse(primary.isEnabled)
        field.typeText(" 2027")
        tapVisible146(primary)
        XCTAssertTrue(tabs.buttons[name + " 2027"].waitForExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons[name + " 2027"].isSelected)

        selectResearchCollection148(in: tabs)
        tap(app.buttons["Collection actions"].firstMatch)
        tapVisible146(app.buttons["New sub-collection"].firstMatch)
        verifyCollectionNameKeyboard148(title: "Name sub-collection", shot: "148-name-light-child")
        let duplicate = "tEAM Notes 141"
        field.typeText(duplicate)
        let error = app.staticTexts["A sub-collection with this name already exists."]
        XCTAssertTrue(error.waitForExistence(timeout: 6))
        XCTAssertFalse(primary.isEnabled)
        capture("148-name-light-duplicate")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: duplicate.count))
        field.typeText(childName)
        tapVisible146(primary)
        XCTAssertTrue(tabs.buttons["Research 141, " + childName].waitForExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons["Research 141, " + childName].isSelected)

        tap(app.buttons["Collection actions"].firstMatch)
        tapVisible146(app.buttons["Rename sub-collection"].firstMatch)
        verifyCollectionNameKeyboard148(title: "Rename sub-collection", shot: "148-name-light-rename-child")
        XCTAssertEqual(field.value as? String, childName)
        field.typeText(" updated\n")
        XCTAssertTrue(field.waitForNonExistence(timeout: 8))
        XCTAssertTrue(tabs.buttons["Research 141, " + childName + " updated"].waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        let restored = tabs.buttons["Research 141, " + childName + " updated"]
        if !restored.exists {
            let parent = tabs.buttons["Research 141"]
            XCTAssertTrue(parent.waitForExistence(timeout: 10))
            if !parent.isSelected { selectResearchCollection148(in: tabs) }
            tapVisible146(parent)
            tapVisible146(app.buttons[childName + " updated"].firstMatch)
        }
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        XCTAssertTrue(restored.isSelected)
        capture("148-child-hierarchy-after-relaunch")
    }

    private func selectResearchCollection148(in tabs: XCUIElement) {
        let parent = tabs.buttons["Research 141"]
        let visibleParent = { () -> Bool in
            parent.exists && tabs.frame.contains(CGPoint(x: parent.frame.midX, y: parent.frame.midY))
        }
        // Creating a collection can scroll older tabs out of the visible strip.
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        for _ in 0..<8 where !visibleParent() {
            if parent.frame.midX < tabs.frame.minX {
                tabs.swipeRight()
            } else {
                tabs.swipeLeft()
            }
        }
        XCTAssertTrue(visibleParent())
        tapVisible146(parent)
        XCTAssertTrue(parent.isSelected)
    }

    func testCollectionNaming148Picker() throws {
        try launch(as: "avery", gateway: 55593, fixture: "naming-148", appearance: "light")
        let body = try openCollectionNamingFixtureEntry148()
        tap(try XCTUnwrap(moreAction(above: body)))
        tapVisible146(app.buttons["Add to collection"].firstMatch)
        let picker = app.buttons["Close collection picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        capture("148-full-screen-picker-original")

        let newCollection = app.buttons["New collection"].firstMatch
        tapVisible146(newCollection)
        verifyCollectionNameKeyboard148(title: "Name collection", shot: "148-name-over-picker")
        let field = app.textFields["collection-name-field"]
        field.typeText("Discard this collection")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.17)).tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        XCTAssertTrue(picker.isHittable)
        XCTAssertFalse(app.staticTexts["Discard this collection"].exists)

        tapVisible146(newCollection)
        verifyCollectionNameKeyboard148(title: "Name collection", shot: "148-picker-fresh-draft")
        XCTAssertEqual(field.value as? String, "Collection name")
        let suffix = String(UUID().uuidString.prefix(4))
        let parentName = "Picker notebook " + suffix
        let childName = "Picker child " + suffix
        field.typeText(parentName + "\n")
        let created = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", parentName)).firstMatch
        XCTAssertTrue(created.waitForExistence(timeout: 8))
        let parent = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Research 141")).firstMatch
        tapVisible146(parent)
        let newChild = app.buttons["New sub-collection"].firstMatch
        for _ in 0..<6 where !newChild.isHittable {
            app.swipeUp()
        }
        tapVisible146(newChild)
        verifyCollectionNameKeyboard148(title: "Name sub-collection", shot: "148-child-over-picker")
        field.typeText(childName)
        tapVisible146(app.buttons["collection-name-submit"])
        let child = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", childName)).firstMatch
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        capture("148-picker-selects-created-child")
        tapVisible146(picker)
        XCTAssertTrue(picker.waitForNonExistence(timeout: 8))
        XCTAssertTrue(body.exists)
    }

    func testCollectionNaming148DarkAccessibleReduceMotion() throws {
        XCTAssertTrue(UIAccessibility.isReduceMotionEnabled)
        try launch(as: "blake", gateway: 55593, fixture: "naming-148", appearance: "dark")
        let create = app.buttons["New collection"].firstMatch
        let field = app.textFields["collection-name-field"]
        for index in 0..<2 {
            tapVisible146(create)
            verifyCollectionNameKeyboard148(title: "Name collection", shot: "148-name-dark-accessible-\(index)")
            XCTAssertFalse(app.buttons["collection-name-submit"].isEnabled)
            field.typeText("Dark mode test")
            dragSheet(distance: 172)
            XCTAssertTrue(field.waitForNonExistence(timeout: 8))
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
            XCTAssertTrue(create.isHittable)
        }
    }

    private func verifyCollectionNameKeyboard148(title: String, shot: String) {
        let input = app.textFields["collection-name-field"]
        let button = app.buttons["collection-name-submit"]
        let keyboard = app.keyboards.firstMatch
        let heading = app.staticTexts[title].firstMatch
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            heading.exists && input.exists && button.exists && keyboard.exists &&
                keyboard.frame.height > 100 && button.frame.maxY < keyboard.frame.minY + 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        capture(shot)
    }

    func testClient118PhotoShareFeedback() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let name = app.staticTexts["Build 118 share a photo"]
        scrollToBody(name)
        tap(name)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["posted-image-0"].firstMatch.exists)
        tap(app.buttons["Share entry"].firstMatch)
        let copy = app.buttons["Copy Link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 8))
        capture("119-glass-share")
        tap(copy)
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 8))
        tap(app.buttons["Share by email"])
        tap(app.textFields["Recipient’s email"])
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        capture("119-glass-keyboard")
    }

    func testClient119ShareFailureToast() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        // A new entry cannot reuse a previously created invitation from the vault.
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let title = "Share retry fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts[String(title)]
        scrollToBody(body)
        tap(body)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        tap(app.buttons["Share entry"].firstMatch)
        let copy = app.buttons["Copy Link"]
        XCTAssertTrue(copy.waitForExistence(timeout: 8))
        try setVisual103("invitation-failure/on", port: 55566)
        defer { try? setVisual103("invitation-failure/off", port: 55566) }
        tap(copy)
        let error = app.staticTexts["Couldn’t create a link. Try again."]
        XCTAssertTrue(error.waitForExistence(timeout: 8))
        XCTAssertTrue(copy.isHittable)
        let errorFrame = error.frame
        capture("119-error-toast")
        try setVisual103("invitation-failure/off", port: 55566)
        tap(copy)
        let success = app.staticTexts["Link copied"]
        XCTAssertTrue(success.waitForExistence(timeout: 8))
        XCTAssertEqual(errorFrame.midY, success.frame.midY, accuracy: 1)
        XCTAssertLessThan(success.frame.maxY, app.buttons["sheet-grabber"].frame.minY)
        capture("119-success-toast")
    }

    func testClient118AttachmentPreviewAndAcceptance() throws {
        try launch(as: "blake", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        openInvitationFixture("photo")
        let accept = app.buttons["invitation-accept"]
        let post = app.staticTexts["Build 118 shared attachment"]
        let openedOrPreview = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            accept.exists || post.exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [openedOrPreview], timeout: 12), .completed)
        if accept.exists {
            XCTAssertTrue(app.staticTexts["invitation-teaser"].exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "attachment")).firstMatch.exists)
            capture("119-attachment-preview")
            tap(accept)
        }
        XCTAssertTrue(post.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["posted-image-0"].firstMatch.waitForExistence(timeout: 8))
        tap(app.buttons["posted-image-0"].firstMatch)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "photo-loading").firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Photo unavailable"].exists)
        capture("118-accepted-photo")
    }

    func testClient118SearchOldEntriesAndOfflineRelaunch() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        func openSearch() -> XCUIElement {
            tap(app.buttons["Search"].firstMatch)
            let field = app.textFields["search-thoughts-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 8))
            return field
        }
        let field = openSearch()
        let random = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Random")).firstMatch
        XCTAssertTrue(random.waitForExistence(timeout: 15))
        capture("118-search-landing")
        tap(field)
        field.typeText("Basalt")
        let match = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "archival thought")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 12))
        capture("118-older-result")
        tap(match)
        XCTAssertTrue(app.staticTexts["Basalt archival thought"].waitForExistence(timeout: 10))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertEqual(field.value as? String, "Basalt")
        tap(app.buttons["Clear search"])
        field.typeText("zqvnoentry\u{8}\u{8}xx")
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 8))
        try setVisual103("network/down", port: 55566)
        defer { try? setVisual103("network/up", port: 55566) }
        app.terminate()
        app.launch()
        let offline = openSearch()
        tap(offline)
        offline.typeText("Basalt")
        XCTAssertTrue(match.waitForExistence(timeout: 12))
        capture("118-offline-older-result")
    }

    func testClient119SearchExplore() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        tap(app.buttons["Search"].firstMatch)
        let field = app.textFields["search-thoughts-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        capture("119-search-explore-dark")
        for (id, title) in [("lists", "Lists"), ("resurfaced", "Resurfaced"), ("photos", "Photos"), ("recentActivity", "Recent activity")] {
            let tile = app.buttons["search-tile-\(id)"]
            for _ in 0..<3 where !tile.isHittable { app.scrollViews["search-explore"].swipeLeft() }
            XCTAssertTrue(tile.isHittable, "\(title) Explore shortcut: \(app.debugDescription)")
            tap(tile)
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 8))
            tap(app.buttons["Back"].firstMatch)
            XCTAssertTrue(field.waitForExistence(timeout: 8))
        }
        let random = app.buttons["search-tile-random"]
        for _ in 0..<3 where !random.isHittable { app.scrollViews["search-explore"].swipeRight() }
        tap(random)
        let detail = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.app.staticTexts["Entry"].exists || self.app.buttons["shared-entry-people"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [detail], timeout: 8), .completed)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(field.waitForExistence(timeout: 8))
    }

    func testClient119ColdJump() throws {
        try setVisual103("feed-delay/on", port: 55566)
        defer { try? setVisual103("feed-delay/off", port: 55566) }
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let firstAction = app.buttons.matching(identifier: "ellipsis").firstMatch
        XCTAssertTrue(firstAction.waitForExistence(timeout: 15))
        let top = firstAction.frame.minY
        let jump = app.buttons["Jump to newest entry"]
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(jump.waitForExistence(timeout: 8))
        capture("119-cold-before-jump")
        tap(jump)
        XCTAssertTrue(jump.waitForNonExistence(timeout: 8))
        XCTAssertEqual(firstAction.frame.minY, top, accuracy: 1.0 / 3)
        capture("119-cold-after-jump")
    }

    func testClient122ScrollingBehindControlsInLightMode() throws {
        try verifyFeedViewport(appearance: "light", verifyInactivity: true)
    }

    func testClient122ScrollingBehindControlsInDarkMode() throws {
        try verifyFeedViewport(appearance: "dark")
    }

    func testClient122QuickTopRestoresExpandedNewestEntry() throws {
        try verifyFeedViewport(appearance: "light", returnViaQuickTop: true)
    }

    func testClient122LastEntryClearsBothControls() throws {
        // Use the populated collection from --extended-activity --client-122.
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let editor = app.textViews["composer-editor"].firstMatch
        let collection = app.buttons["Sheet fixture"]
        XCTAssertTrue(collection.waitForExistence(timeout: 8))
        tap(collection)
        let title = "End of feed clearance fixture"
        let body = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        let viewport = app.scrollViews.matching(identifier: "feed-viewport").firstMatch
        let buttons = app.buttons.matching(identifier: "Show more")
        let toggle = try XCTUnwrap(buttons.allElementsBoundByIndex.first { button in
            (body.frame.maxY...(body.frame.maxY + 64)).contains(button.frame.midY)
        })
        tap(toggle)
        let pill = app.buttons["collapse-expanded-entry"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.77))
        for _ in 0..<3 {
            edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 0, dy: -308)),
                       withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        let comment = app.buttons.matching(identifier: "entry-comment-action").firstMatch
        XCTAssertTrue(comment.isHittable)
        XCTAssertLessThanOrEqual(comment.frame.maxY, pill.frame.minY)
        capture("122-end-clearance")

        tap(editor)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(viewport.frame.maxY, app.frame.maxY, accuracy: 1)
        XCTAssertTrue(pill.exists)
        capture("122-keyboard-over-viewport")
    }

    func testClient121ComposerAtAccessibilityLarge() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let composer = app.descendants(matching: .any)["composer-capsule"].firstMatch
        let editor = app.textViews["composer-editor"].firstMatch
        XCTAssertTrue(composer.waitForExistence(timeout: 10))
        XCTAssertTrue(editor.isHittable)
        XCTAssertFalse(app.buttons["collapse-expanded-entry"].exists)
        capture("121-accessibility-large-composer")
        tap(editor)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(composer.isHittable)
        capture("121-accessibility-large-keyboard")
    }

    func testClient122PillVisibilityWithReduceMotion() throws {
        try withReduceMotion { try verifyFeedViewport(appearance: "dark") }
    }

    private func withReduceMotion(_ scenario: () throws -> Void) throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let accessibility = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Accessibility")).firstMatch
        let start = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.73))
        let end = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.39))
        if !settings.navigationBars["Accessibility"].exists {
            for _ in 0..<4 where !accessibility.isHittable { settings.swipeDown() }
            for _ in 0..<12 where !accessibility.isHittable {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
            }
            XCTAssertTrue(accessibility.isHittable)
            accessibility.tap()
        }
        let motion = settings.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Motion")).firstMatch
        for _ in 0..<10 where !motion.isHittable {
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(motion.isHittable)
        motion.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        let reduceMotion = settings.switches["Reduce Motion"].firstMatch
        if !reduceMotion.waitForExistence(timeout: 3), motion.isHittable {
            motion.tap()
        }
        XCTAssertTrue(reduceMotion.waitForExistence(timeout: 6))
        let originallyEnabled = reduceMotion.value as? String == "1"
        let toggle = reduceMotion.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5))
        if !originallyEnabled { toggle.tap() }
        defer {
            if !originallyEnabled {
                settings.activate()
                if reduceMotion.waitForExistence(timeout: 6), reduceMotion.value as? String == "1" {
                    toggle.tap()
                }
                waitFor(reduceMotion, value: "0", timeout: 6)
            }
        }
        waitFor(reduceMotion, value: "1", timeout: 6)
        try scenario()
    }

    // Run this evidence scenario only on Build 127. Build 128 has the paired
    // expectation below using the same loopback traffic and delays.
    func testActivity128BaselineStarvation() throws {
        guard ProcessInfo.processInfo.environment["KEBAB_TEST_SIGNED_BASELINE"] == "127" else {
            throw XCTSkip("Requires the separate Build 127 baseline installation")
        }
        try verifyActivity128ConcurrentRefresh(expectsStarvation: true)
    }

    func testActivity128ConcurrentRefreshStillRendersRows() throws {
        try verifyActivity128ConcurrentRefresh(expectsStarvation: false)
    }

    private func verifyActivity128ConcurrentRefresh(expectsStarvation: Bool) throws {
        try launch(as: "avery", gateway: 55579, fixture: "activity-128", appearance: "light")
        try setVisual103("inbox/slow", port: 55579)
        defer { try? setVisual103("inbox/normal", port: 55579) }
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        let item = app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch
        let initial = app.staticTexts["Loading activity…"]
        XCTAssertTrue(initial.waitForExistence(timeout: 5))
        let start = Date()
        app.scrollViews.firstMatch.swipeDown()
        for _ in 0..<4 {
            XCUIDevice.shared.press(.home)
            app.activate()
            Thread.sleep(forTimeInterval: 3)
        }
        XCTAssertGreaterThan(Date().timeIntervalSince(start), 17)
        if expectsStarvation {
            XCTAssertFalse(item.exists)
            XCTAssertTrue(initial.exists)
            capture("128-before-foreground-starvation")
        } else if !item.exists {
            let failure = app.staticTexts["activity-load-failed"]
            XCTAssertTrue(failure.waitForExistence(timeout: 10))
            XCTAssertFalse(initial.exists)
            capture("128-after-interrupted-request-retry")
            try setVisual103("inbox/normal", port: 55579)
            pullActivity()
        }
        try setVisual103("inbox/normal", port: 55579)
        let rendered = item.waitForExistence(timeout: 25)
        if !expectsStarvation { capture(rendered ? "128-after-concurrent-refresh-rows" : "128-after-render-failure") }
        XCTAssertTrue(rendered)
    }

    private func pullActivity() {
        let scroll = app.scrollViews["activity-inbox-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 8))
        let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.17))
        let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.81))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.12)
    }

    private func assertQuietActivity() {
        for label in ["Refresh", "Retry", "Retry loading activity", "Snooze", "Snoozed", "Dismiss", "Dismissed", "Activity actions"] {
            XCTAssertFalse(app.buttons[label].exists, "Unexpected Activity button: \(label)")
        }
        for label in ["Showing last synced activity", "Refreshing activity…", "Activity changes will sync when connected."] {
            XCTAssertFalse(app.staticTexts[label].exists, "Unexpected refresh status: \(label)")
        }
        let menus = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
            "activity-group-actions-", "activity-item-actions-"
        ))
        XCTAssertEqual(menus.count, 0)
    }

    func testSharedActivity131ChronologyAndExactRead() throws {
        try launchSharedActivity(as: "avery", fixture: .receipts, appearance: "light")
        let viewport = app.scrollViews["feed-viewport"]
        let newer = app.staticTexts["130 Newer personal entry"]
        let shared = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        let overline = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "New activity"))
        XCTAssertTrue(newer.waitForExistence(timeout: 15))
        XCTAssertTrue(shared.waitForExistence(timeout: 8))
        XCTAssertLessThan(newer.frame.minY, shared.frame.minY)
        XCTAssertEqual(overline.count, 0)
        capture("131-personal-and-shared-at-rest")

        // Commit the collaborator reply while a controlled drag is active.
        try sharedActivityFixture("during-drag", fixture: .receipts)
        let start = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.89, dy: 0.72))
        start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -180)),
                    withVelocity: .slow, thenHoldForDuration: 1.6)
        XCTAssertLessThan(newer.frame.minY, shared.frame.minY)
        capture("130-held-order-during-scroll")
        viewport.swipeDown()
        XCTAssertTrue(overline.firstMatch.waitForExistence(timeout: 20))
        XCTAssertEqual(overline.firstMatch.label, "New activity · 1")
        let reordered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            newer.exists && shared.frame.minY < newer.frame.minY
        }, object: shared)
        XCTAssertEqual(XCTWaiter.wait(for: [reordered], timeout: 12), .completed)
        XCTAssertEqual(overline.firstMatch.frame.minX, shared.frame.minX, accuracy: 1)
        capture("130-moved-with-one-unread")

        try sharedActivityFixture("second", fixture: .receipts)
        let two = overline.matching(NSPredicate(format: "label == %@", "New activity · 2"))
        XCTAssertTrue(two.firstMatch.waitForExistence(timeout: 20))
        capture("130-moved-with-two-unread")
        try verifySharedHeader(root: shared, count: 5, captureName: "130-large-light")
        tap(app.buttons["Back"])
        XCTAssertTrue(two.firstMatch.waitForExistence(timeout: 8))

        let bell = app.buttons["notifications-bell"]
        tap(bell)
        let group = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 15))
        tap(group)
        let items = app.buttons.matching(identifier: "activity-group-item")
        let newestReply = items.matching(NSPredicate(format: "label CONTAINS %@", "Casey Ellis")).firstMatch
        XCTAssertTrue(newestReply.exists)
        let oldY = newestReply.frame.minY
        tap(newestReply)
        let casey = app.staticTexts["Casey’s exact nested reply"]
        XCTAssertTrue(casey.waitForExistence(timeout: 12))
        capture("131-activity-exact-nested-reply")
        XCTAssertTrue(try waitForUnreads(1))
        tap(app.buttons["Back"])
        XCTAssertTrue(newestReply.waitForExistence(timeout: 10))
        XCTAssertEqual(newestReply.value as? String, "Read")
        XCTAssertEqual(newestReply.frame.minY, oldY, accuracy: 2)
        XCTAssertEqual(items.matching(NSPredicate(format: "label CONTAINS %@", "Blake Morgan")).firstMatch.value as? String, "Unread")
        capture("130-activity-exact-read-returns-to-group")

        tap(app.buttons["Back"])
        XCTAssertEqual(overline.firstMatch.label, "New activity · 1")
        tap(shared)
        let blake = app.staticTexts["Blake’s exact first reply"]
        XCTAssertEqual(try sharedActivityReceipts(fixture: .receipts).count, 1)
        let replyByline = app.descendants(matching: .any).matching(identifier: "entry-identity")
            .matching(NSPredicate(format: "label CONTAINS %@", "Blake Morgan")).firstMatch
        XCTAssertTrue(replyByline.waitForExistence(timeout: 8))
        XCTAssertEqual(replyByline.value as? String, "Unread reply")
        scrollToBody(blake, scrollWhileOffscreen: true)
        XCTAssertTrue(blake.isHittable)
        XCTAssertTrue(try waitForUnreads(0))
        XCTAssertNotEqual(replyByline.value as? String, "Unread reply")
        XCTAssertEqual(try sharedActivityReceipts(fixture: .receipts, viewer: "devon").count, 2)
        capture("131-first-reply-visible-through-feed")
        tap(app.buttons["Back"])
        XCTAssertTrue(overline.firstMatch.waitForNonExistence(timeout: 8))
        let active = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Active")).firstMatch
        XCTAssertTrue(active.exists)
        XCTAssertLessThan(shared.frame.minY, newer.frame.minY)
        capture("130-order-persists-after-read")

        tap(bell)
        XCTAssertTrue(group.waitForExistence(timeout: 12))
        XCTAssertEqual(group.value as? String, "Read")
        capture("130-feed-read-synchronized-to-activity")
    }

    func testSharedActivity130HorizontalHeaderLight() throws {
        try launchSharedActivity(as: "avery", fixture: .canonical, appearance: "light")
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        scrollToBody(root, scrollWhileOffscreen: true)
        try verifySharedHeader(root: root, count: 5, captureName: "130-horizontal-large-light")
    }

    func testSharedActivity130DarkAccessibilityHeader() throws {
        try verifySharedHeader130OnDarkDevice(person: "blake", evidence: "130-SE-dark-accessibility")
    }

    func testSharedActivity130DarkReduceMotionHeader() throws {
        try withReduceMotion {
            try verifySharedHeader130OnDarkDevice(person: "avery", evidence: "130-dark-reduce-motion")
        }
    }

    private func verifySharedHeader130OnDarkDevice(person: String, evidence: String) throws {
        try launchSharedActivity(as: person, fixture: .canonical, appearance: "dark")
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        scrollToBody(root, scrollWhileOffscreen: true)
        try verifySharedHeader(root: root, count: 5, captureName: evidence)
    }

    func testSharedActivity131ActivitySwipeRestoresExactRow() throws {
        try launchSharedActivity(as: "avery", fixture: .receipts, appearance: "light")
        tap(app.buttons["notifications-bell"])
        let group = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 15))
        tap(group)
        let exact = app.buttons.matching(identifier: "activity-group-item")
            .matching(NSPredicate(format: "label CONTAINS %@", "Casey Ellis")).firstMatch
        XCTAssertTrue(exact.exists)
        let prior = exact.frame
        tap(exact)
        XCTAssertTrue(app.staticTexts["Casey’s exact nested reply"].waitForExistence(timeout: 12))
        assertLeadingBackButton()
        capture("autonomy-back-light-detail")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.007, dy: 0.47))
        let destination = app.coordinate(withNormalizedOffset: CGVector(dx: 0.84, dy: 0.47))
        edge.press(forDuration: 0.05, thenDragTo: destination, withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertTrue(exact.waitForExistence(timeout: 10))
        XCTAssertEqual(exact.frame.minY, prior.minY, accuracy: 2)
        capture("131-activity-swipe-back-restored-position")
    }

    func testNewEntryCounter134ExcludesSharedMovesAndDeletedArrivals() throws {
        try launchSharedActivity(as: "avery", fixture: .newEntryCounter, appearance: "light")
        let feed = app.scrollViews["feed-viewport"]
        let jump = app.buttons["Jump to newest entry"]
        XCTAssertTrue(feed.waitForExistence(timeout: 12))
        for _ in 0..<4 where !jump.exists { feed.swipeUp(velocity: .fast) }
        XCTAssertTrue(jump.waitForExistence(timeout: 6))
        XCTAssertEqual(jump.frame.width, 44, accuracy: 1)
        XCTAssertEqual(jump.frame.height, 44, accuracy: 1)
        XCTAssertEqual(jump.value as? String ?? "", "")

        try sharedActivityFixture("first", fixture: .newEntryCounter)
        try sharedActivityFixture("second", fixture: .newEntryCounter)
        refreshFeedInPlace()
        XCTAssertTrue(try waitForUnreads(2, fixture: .newEntryCounter))
        XCTAssertEqual(jump.value as? String ?? "", "")
        capture("134-moved-shared-root-no-new-entry")

        try sharedActivityFixture("new-root", fixture: .newEntryCounter)
        refreshFeedInPlace()
        let oneArrival = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "1 new entry"), object: jump)
        XCTAssertEqual(XCTWaiter.wait(for: [oneArrival], timeout: 16), .completed)
        capture("134-one-genuine-new-entry")

        try sharedActivityFixture("delete-new-root", fixture: .newEntryCounter)
        refreshFeedInPlace()
        let noArrival = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            jump.exists && (jump.value as? String ?? "").isEmpty
        }, object: jump)
        XCTAssertEqual(XCTWaiter.wait(for: [noArrival], timeout: 16), .completed)
        tap(jump)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["134 New root from another device"].exists)
        capture("134-existing-root-at-live-edge")
    }

    private func refreshFeedInPlace() {
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.scrollViews["feed-viewport"].waitForExistence(timeout: 8))
    }

    func testSharedActivity131OwnOfflineReplyPromotesOnceAfterRelaunch() throws {
        try sharedActivityFixture("up", fixture: .receipts)
        defer { try? sharedActivityFixture("up", fixture: .receipts) }
        try launchSharedActivity(as: "avery", fixture: .receipts, appearance: "light")

        let root = app.staticTexts["130 Offline shared root"]
        let checkpoint = app.staticTexts["130 Offline personal checkpoint"]
        if !root.waitForExistence(timeout: 3) { try sharedActivityFixture("offline-setup", fixture: .receipts) }
        XCTAssertTrue(root.waitForExistence(timeout: 20))
        XCTAssertLessThan(checkpoint.frame.minY, root.frame.minY)
        tap(root)
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        try sharedActivityFixture("down", fixture: .receipts)
        let body = "A durable offline reply " + UUID().uuidString.prefix(6)
        tap(editor)
        editor.typeText(String(body))
        let send = app.buttons["Send comment"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        tap(send)
        let reply = app.staticTexts[String(body)]
        XCTAssertTrue(reply.waitForExistence(timeout: 10))
        tap(app.buttons["Back"])
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        XCTAssertLessThan(root.frame.minY, checkpoint.frame.minY)
        XCTAssertEqual(app.staticTexts.matching(identifier: "130 Offline shared root").count, 1)
        capture("131-provisional-offline-promotion")

        app.terminate()
        try sharedActivityFixture("up", fixture: .receipts)
        app.launch()
        XCTAssertTrue(root.waitForExistence(timeout: 20))
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            root.exists && checkpoint.exists && root.frame.minY < checkpoint.frame.minY
        }, object: root)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 20), .completed)
        XCTAssertEqual(app.staticTexts.matching(identifier: "130 Offline shared root").count, 1)
        capture("131-reconciled-offline-promotion")
        tap(root)
        XCTAssertTrue(reply.waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts.matching(identifier: String(body)).count, 1)
        capture("131-recovered-reply-once")
    }

    private func verifySharedHeader(root: XCUIElement, count: Int, captureName: String) throws {
        tap(root)
        let header = app.buttons["shared-entry-people"]
        XCTAssertTrue(header.waitForExistence(timeout: 12))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "\(count) people in this entry"),
                                              object: header)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 12), .completed)
        XCTAssertTrue(header.label.contains("Avery Carter"))
        XCTAssertFalse(app.staticTexts["shared-entry-status"].exists)
        XCTAssertGreaterThanOrEqual(header.frame.height, 44)
        XCTAssertGreaterThanOrEqual(header.frame.width, 44)
        XCTAssertGreaterThanOrEqual(header.frame.minY, 35)
        XCTAssertLessThan(header.frame.maxY, app.frame.height * 0.45)
        XCTAssertFalse(app.buttons.matching(identifier: "More entry actions").allElementsBoundByIndex.contains {
            $0.frame.midY >= header.frame.minY && $0.frame.midY <= header.frame.maxY
        })
        capture("\(captureName)-shared-header")
        tap(header)
        XCTAssertTrue(app.staticTexts["People in this entry"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Blake Morgan"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.staticTexts["Casey Ellis"].exists)
        capture("\(captureName)-participants")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.25)).tap()
        XCTAssertTrue(app.staticTexts["People in this entry"].waitForNonExistence(timeout: 5))
    }

    private enum SharedActivityFixture: Int {
        case canonical = 130
        case receipts = 131
        case groupedPreviews = 132
        case newEntryCounter = 134
        case shareLinks = 136
        case latency = 138

        var port: Int {
            switch self {
            case .canonical: 55582
            case .receipts: 55583
            case .groupedPreviews: 55584
            case .newEntryCounter: 55585
            case .shareLinks: 55586
            case .latency: 55587
            }
        }

        var mailNamespace: String { "shared-\(rawValue)" }

        func endpoint(_ action: String, viewer: String? = nil) throws -> URL {
            var components = URLComponents()
            components.scheme = "http"
            components.host = "127.0.0.1"
            components.port = port
            components.path = "/__test/\(action)"
            if let viewer { components.queryItems = [URLQueryItem(name: "viewer", value: viewer)] }
            return try XCTUnwrap(components.url)
        }
    }

    private struct FixtureReplyReceipt: Decodable {
        let root_id: UUID
        let entry_id: UUID
        let notification_id: UUID
    }

    private func launchSharedActivity(as viewer: String, fixture: SharedActivityFixture, appearance: String) throws {
        try launch(as: viewer, gateway: fixture.port, fixture: fixture.mailNamespace, appearance: appearance)
    }

    private func sharedActivityFixture(_ action: String, fixture: SharedActivityFixture = .canonical) throws {
        let data = try Data(contentsOf: fixture.endpoint(action))
        XCTAssertEqual(try JSONDecoder().decode([String: Bool].self, from: data), ["ok": true])
    }

    private func sharedActivityReceipts(fixture: SharedActivityFixture = .canonical,
                                        viewer: String = "avery") throws -> [FixtureReplyReceipt] {
        let data = try Data(contentsOf: fixture.endpoint("receipts", viewer: viewer))
        return try JSONDecoder().decode([FixtureReplyReceipt].self, from: data)
    }

    func testLatency138CachedColdLaunchAndOfflineReturn() throws {
        try launchSharedActivity(as: "avery", fixture: .latency, appearance: "light")
        let cached = app.staticTexts["130 Newer personal entry"]
        let shared = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        XCTAssertTrue(cached.waitForExistence(timeout: 12))
        XCTAssertTrue(shared.waitForExistence(timeout: 12))
        let fixture = SharedActivityFixture.latency
        app.terminate()
        let delay = try fixture.endpoint("latency-reset").absoluteString + "?delay=1500"
        _ = try Data(contentsOf: XCTUnwrap(URL(string: delay)))
        defer { try? sharedActivityFixture("latency-reset", fixture: fixture) }
        for index in 1...3 {
            app.terminate()
            let start = ProcessInfo.processInfo.systemUptime
            app.launch()
            XCTAssertTrue(cached.exists && cached.isHittable)
            let cachedMS = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            XCTAssertTrue(shared.waitForExistence(timeout: 12))
            let authoritativeMS = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            XCTAssertTrue(app.textViews["composer-editor"].firstMatch.isHittable)
            let interactiveMS = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
            print("latency cold sample=\(index) cachedVisibleMs=\(cachedMS) sharedVisibleMs=\(authoritativeMS) interactiveMs=\(interactiveMS)")
            if index == 1 { capture("138-network-reconciled") }
        }
        let count = try Data(contentsOf: fixture.endpoint("latency-count"))
        XCTAssertEqual(try JSONDecoder().decode([String: Int].self, from: count)["feedRequests"], 3)
        print("latency coldFeedRequests=\(String(decoding: count, as: UTF8.self))")
        try sharedActivityFixture("down", fixture: fixture)
        defer { try? sharedActivityFixture("up", fixture: fixture) }
        app.terminate()
        let start = ProcessInfo.processInfo.systemUptime
        app.launch()
        XCTAssertTrue(cached.waitForExistence(timeout: 10))
        XCTAssertFalse(shared.exists)
        print("latency offlineCachedVisibleMs=\(Int((ProcessInfo.processInfo.systemUptime - start) * 1000))")
        capture("138-offline-cached-personal")
    }

    func testLatency139CachedFeedAcceptsATouchBeforeRevalidation() throws {
        let fixture = SharedActivityFixture.latency
        try launchSharedActivity(as: "avery", fixture: fixture, appearance: "light")
        XCTAssertTrue(app.staticTexts["130 Newer personal entry"].waitForExistence(timeout: 12))
        app.terminate()
        try sharedActivityFixture("down", fixture: fixture)
        defer { try? sharedActivityFixture("up", fixture: fixture) }

        let start = ProcessInfo.processInfo.systemUptime
        app.launch()
        let launchReturned = ProcessInfo.processInfo.systemUptime
        // A coordinate touches the body directly without first asking
        // XCTest for the cached row's accessibility or hittability.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.37, dy: 0.23)).tap()
        let back = app.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["130 Newer personal entry"].firstMatch.exists)
        let accepted = ProcessInfo.processInfo.systemUptime
        print("direct startup interaction launchReturnedMs=\(Int((launchReturned - start) * 1000)) detailObservedMs=\(Int((accepted - start) * 1000))")
        capture("139-offline-initial-row-touch")
        tap(back)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch.exists)
        try sharedActivityFixture("up", fixture: fixture)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch.waitForExistence(timeout: 22))
        capture("139-reconnect-after-touch")
    }

    func testLatency138CachelessFeedAndRevocationDuringHydration() throws {
        let fixture = SharedActivityFixture.latency
        try launchSharedActivity(as: "evan", fixture: fixture, appearance: "dark")
        let shared = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        XCTAssertTrue(shared.waitForExistence(timeout: 12))
        let empty = app.staticTexts["No entries here"]
        XCTAssertFalse(empty.exists)
        try sharedActivityFixture("down", fixture: fixture)
        defer { try? sharedActivityFixture("up", fixture: fixture) }
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Couldn’t load entries"].waitForExistence(timeout: 12))
        XCTAssertFalse(shared.exists)
        XCTAssertFalse(empty.exists)
        capture("138-cacheless-offline-retry")

        try sharedActivityFixture("up", fixture: fixture)
        let delay = try fixture.endpoint("latency-reset").absoluteString + "?delay=2500"
        _ = try Data(contentsOf: XCTUnwrap(URL(string: delay)))
        defer { try? sharedActivityFixture("latency-reset", fixture: fixture) }
        tap(app.buttons["Retry"].firstMatch)
        try sharedActivityFixture("revoke", fixture: fixture)
        XCTAssertTrue(empty.waitForExistence(timeout: 14))
        XCTAssertFalse(shared.exists)
        capture("138-revoked-during-cacheless-hydration")
    }

    private func waitForUnreads(_ count: Int, fixture: SharedActivityFixture = .receipts) throws -> Bool {
        let deadline = Date().addingTimeInterval(12)
        repeat {
            if try sharedActivityReceipts(fixture: fixture).count == count { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        } while Date() < deadline
        return false
    }

    func testSharedActivity131DarkAccessibilityHeaderAndInbox() throws {
        try launchSharedActivity(as: "devon", fixture: .receipts, appearance: "dark")
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        scrollToBody(root, scrollWhileOffscreen: true)
        capture("131-dark-accessibility-unread-bell")
        try verifySharedHeader(root: root, count: 5, captureName: "131-dark-accessibility")
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["notifications-bell"])
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        let reminder = rows.matching(NSPredicate(format: "label CONTAINS %@", "Return to this decision")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 12))
        let group = rows.matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        scrollToBody(group, scrollWhileOffscreen: true)
        tap(group)
        let nested = app.buttons.matching(identifier: "activity-group-item").firstMatch
        XCTAssertTrue(nested.waitForExistence(timeout: 8))
        scrollToBody(nested, scrollWhileOffscreen: true)
        capture("131-dark-accessibility-nested-activity")
        let invite = rows.matching(NSPredicate(format: "label CONTAINS %@", "131 Invitation to design notes")).firstMatch
        scrollToBody(invite, scrollWhileOffscreen: true)
        capture("131-dark-accessibility-invitation")
        scrollToBody(reminder, scrollWhileOffscreen: true)
        capture("131-dark-accessibility-reminder")
    }

    func testSharedActivity131AgeWindowAndReduceMotion() throws {
        try withReduceMotion {
            try launchSharedActivity(as: "avery", fixture: .receipts, appearance: "light")
            let dated = app.staticTexts["131 Last active fixture"]
            scrollToBody(dated, scrollWhileOffscreen: true)
            let overlines = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline")
            let last = overlines.matching(NSPredicate(format: "label == %@", "Last active · 2d")).firstMatch
            XCTAssertTrue(last.exists)
            XCTAssertEqual(last.frame.minX, dated.frame.minX, accuracy: 1)
            let expired = app.staticTexts["131 Expired overline fixture"]
            scrollToBody(expired, scrollWhileOffscreen: true)
            XCTAssertFalse(overlines.allElementsBoundByIndex.contains {
                $0.frame.minY < expired.frame.minY && expired.frame.minY - $0.frame.minY < 70
            })
            capture("131-recency-boundaries-reduce-motion")
        }
    }

    private func openMarkdownShareActions(appearance: String) throws -> XCUIElement {
        try launchSharedActivity(as: "avery", fixture: .receipts, appearance: appearance)
        let personal = app.staticTexts["130 Newer personal entry"]
        scrollToBody(personal, scrollWhileOffscreen: true)
        tap(personal)
        let share = app.buttons["Share entry"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 8))
        tap(share)
        let send = app.buttons["share-send-to-ai"]
        XCTAssertTrue(send.waitForExistence(timeout: 8))
        return send
    }

    func testSharedActivity131DarkMarkdownShareActions() throws {
        _ = try openMarkdownShareActions(appearance: "dark")
        capture("131-share-actions-dark")
    }

    func testSharedActivity131MarkdownShareAndOffline() throws {
        let send = try openMarkdownShareActions(appearance: "light")
        capture("131-share-actions")
        try sharedActivityFixture("down", fixture: .receipts)
        defer { try? sharedActivityFixture("up", fixture: .receipts) }
        tap(send)
        XCTAssertTrue(app.staticTexts["Couldn’t prepare Markdown. Connect and try again."].waitForExistence(timeout: 10))
        capture("131-export-offline")
        try sharedActivityFixture("up", fixture: .receipts)
        tap(send)
        let copy = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Copy Markdown")).firstMatch
        XCTAssertTrue(copy.waitForExistence(timeout: 15), app.debugDescription)
        capture("131-native-markdown-share")
        tap(copy)
        XCTAssertTrue(app.buttons["Share entry"].firstMatch.waitForExistence(timeout: 8))
    }

    func testShareLinkActivity136DoesNotRaiseEntryUntilMembership() throws {
        try launchSharedActivity(as: "avery", fixture: .shareLinks, appearance: "light")
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        let newer = app.staticTexts["130 Newer personal entry"]
        let overline = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline").firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 12))
        XCTAssertTrue(newer.waitForExistence(timeout: 12))
        XCTAssertLessThan(newer.frame.minY, root.frame.minY)
        XCTAssertFalse(overline.exists)

        try sharedActivityFixture("create-link", fixture: .shareLinks)
        app.terminate()
        app.launch()
        XCTAssertTrue(root.waitForExistence(timeout: 12))
        XCTAssertLessThan(newer.frame.minY, root.frame.minY)
        XCTAssertFalse(overline.exists)
        capture("136-invitation-created-without-feed-activity")

        try sharedActivityFixture("join-link", fixture: .shareLinks)
        app.terminate()
        app.launch()
        XCTAssertTrue(overline.waitForExistence(timeout: 12))
        XCTAssertTrue(overline.label.hasPrefix("Active"))
        XCTAssertLessThan(root.frame.minY, newer.frame.minY)
        capture("136-member-join-moves-canonical-entry")
        tap(app.buttons["notifications-bell"])
        let join = app.buttons.matching(identifier: "multiplayer-activity-row").matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Joined your shared entry", "Blake Morgan")
        ).firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 12))
        XCTAssertEqual(join.value as? String, "Unread")
        capture("136-join-activity-receipt")
    }

    func testAppIconBadge137KeepsUnreadUntilExactActivityIsViewed() throws {
        let fixture = SharedActivityFixture.groupedPreviews
        try launchSharedActivity(as: "avery", fixture: fixture, appearance: "light")
        try sharedActivityFixture("badge-baseline", fixture: fixture)
        try addBadgeIconToHomeScreenIfNeeded()
        let title = "Badge permission fixture " + UUID().uuidString.prefix(6)
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let personal = app.staticTexts[String(title)]
        scrollToBody(personal)
        tap(try XCTUnwrap(moreAction(above: personal)))
        let remind = app.buttons["Remind me"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 8))
        let settled = expectation(description: "Entry actions sheet settled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { settled.fulfill() }
        wait(for: [settled], timeout: 3)
        tap(remind)
        XCTAssertTrue(app.staticTexts["Remind me"].waitForExistence(timeout: 8))
        let tomorrow = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 8))
        tap(tomorrow)
        let next = app.buttons["Next"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        tap(next)
        let set = app.buttons["Set reminder"]
        XCTAssertTrue(set.waitForExistence(timeout: 8))
        tap(set)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        XCTAssertTrue(set.waitForNonExistence(timeout: 10))
        try sharedActivityFixture("first", fixture: fixture)
        try sharedActivityFixture("second", fixture: fixture)
        app.terminate()
        app.launch()
        XCTAssertTrue(try waitForUnreads(2, fixture: fixture))
        let bell = app.buttons["notifications-bell"]
        XCTAssertTrue(bell.waitForExistence(timeout: 12))
        try assertHomeBadge(2, screenshot: "137-two-unread-home-screen")
        app.activate()

        try sharedActivityFixture("down", fixture: fixture)
        defer { try? sharedActivityFixture("up", fixture: fixture) }
        app.terminate()
        app.launch()
        XCTAssertTrue(bell.waitForExistence(timeout: 12))
        try assertHomeBadge(2, screenshot: "137-offline-relaunch-keeps-badge")
        try sharedActivityFixture("up", fixture: fixture)
        app.activate()

        let (_, blake, casey) = openExactPreviewGroup132()
        XCTAssertEqual(try sharedActivityReceipts(fixture: fixture).count, 2)
        try assertHomeBadge(2, screenshot: "137-opening-inbox-keeps-badge")
        app.activate()
        tap(casey)
        XCTAssertTrue(try waitForUnreads(1, fixture: fixture))
        try assertHomeBadge(1, screenshot: "137-one-exact-read-home-screen")
        app.activate()
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(blake.waitForExistence(timeout: 12))
        tap(blake)
        XCTAssertTrue(try waitForUnreads(0, fixture: fixture))
        try assertHomeBadge(0, screenshot: "137-cleared-home-screen")
    }

    func testAppIconBadge137HonorsSystemBadgesSetting() throws {
        let fixture = SharedActivityFixture.groupedPreviews
        try launchSharedActivity(as: "avery", fixture: fixture, appearance: "light")
        try sharedActivityFixture("badge-baseline", fixture: fixture)
        try sharedActivityFixture("first", fixture: fixture)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["notifications-bell"].waitForExistence(timeout: 12))
        try assertHomeBadge(1, screenshot: "137-badge-enabled")

        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.launch()
        let badges = settings.switches["Badges"].firstMatch
        if !badges.exists {
            let apps = settings.descendants(matching: .any).matching(identifier: "Apps").firstMatch
            for _ in 0..<6 where !apps.exists || !apps.isHittable { settings.swipeUp() }
            XCTAssertTrue(apps.isHittable, settings.debugDescription)
            apps.tap()
            let kebab = settings.descendants(matching: .any)
                .matching(NSPredicate(format: "label ==[cd] %@", "kebab")).firstMatch
            for _ in 0..<7 where !kebab.isHittable { settings.swipeUp() }
            XCTAssertTrue(kebab.isHittable, settings.debugDescription)
            kebab.tap()
            let notifications = settings.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", "Notifications")).firstMatch
            XCTAssertTrue(notifications.waitForExistence(timeout: 8), settings.debugDescription)
            notifications.tap()
        }
        XCTAssertTrue(badges.waitForExistence(timeout: 8))
        XCTAssertEqual(badges.value as? String, "1")
        let toggle = badges.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        defer {
            settings.activate()
            if badges.value as? String == "0" { toggle.tap() }
        }
        toggle.tap()
        let disabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "0"), object: badges)
        XCTAssertEqual(XCTWaiter.wait(for: [disabled], timeout: 5), .completed)
        app.activate()
        XCTAssertTrue(try waitForUnreads(1, fixture: fixture))
        try assertHomeBadge(0, screenshot: "137-disabled-badge-unread-preserved")
    }

    private func addBadgeIconToHomeScreenIfNeeded() throws {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let appLibrary = springboard.searchFields["App Library"].firstMatch
        let icons = springboard.icons.matching(NSPredicate(format: "label ==[cd] %@", "kebab"))
        var icon = visibleBadgeIcon(icons, in: springboard)
        for _ in 0..<4 where icon == nil {
            springboard.swipeLeft()
            icon = visibleBadgeIcon(icons, in: springboard)
        }
        let candidate = try XCTUnwrap(icon, springboard.debugDescription)
        if appLibrary.exists || !candidate.isHittable {
            candidate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
            let add = springboard.buttons["Add to Home Screen"].firstMatch
            if add.waitForExistence(timeout: 3) { add.tap() }
            else { XCUIDevice.shared.press(.home) }
        }
        app.activate()
    }

    private func visibleBadgeIcon(_ icons: XCUIElementQuery, in springboard: XCUIApplication) -> XCUIElement? {
        icons.allElementsBoundByIndex.first {
            let frame = $0.frame
            return frame.width > 30 && springboard.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
    }

    private func assertHomeBadge(_ count: Int, screenshot: String) throws {
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icons = springboard.icons.matching(NSPredicate(format: "label ==[cd] %@", "kebab"))
        var icon = visibleBadgeIcon(icons, in: springboard)
        for _ in 0..<3 where icon == nil {
            springboard.swipeLeft()
            icon = visibleBadgeIcon(icons, in: springboard)
        }
        let visible = try XCTUnwrap(icon, springboard.debugDescription)
        let badge = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let value = visible.value as? String ?? ""
            return (value.split { !$0.isNumber }.first.flatMap { Int($0) } ?? 0) == count
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [badge], timeout: 8), .completed,
                       "Expected \(count), Home Screen icon value: \(String(describing: visible.value))")
        let evidence = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        evidence.name = screenshot
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    func testActivityPreviews132ExactTargetsAndIndependentReads() throws {
        try launchSharedActivity(as: "avery", fixture: .groupedPreviews, appearance: "light")
        try sharedActivityFixture("first", fixture: .groupedPreviews)
        try sharedActivityFixture("second", fixture: .groupedPreviews)

        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        let unread = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline")
            .matching(NSPredicate(format: "label == %@", "New activity · 2")).firstMatch
        XCTAssertTrue(unread.waitForExistence(timeout: 22))
        tap(root)
        XCTAssertEqual(try sharedActivityReceipts(fixture: .groupedPreviews).count, 2)
        capture("132-feed-root-leaves-offscreen-replies-unread")
        tap(app.buttons["Back"].firstMatch)

        let (parent, blake, casey) = openExactPreviewGroup132()
        capture("132-distinct-grouped-previews")
        let caseyY = casey.frame.minY
        tap(casey)
        let nested = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Casey’s exact nested reply")).firstMatch
        XCTAssertTrue(nested.waitForExistence(timeout: 10))
        XCTAssertTrue(nested.isHittable)
        XCTAssertTrue(try waitForUnreads(1, fixture: .groupedPreviews))
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "entry-identity")
            .matching(NSPredicate(format: "label CONTAINS %@", "Blake Morgan")).firstMatch.value as? String, "Unread reply")
        capture("132-exact-nested-target")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(casey.waitForExistence(timeout: 10))
        XCTAssertEqual(casey.frame.minY, caseyY, accuracy: 2)
        XCTAssertEqual(casey.value as? String, "Read")
        XCTAssertEqual(blake.value as? String, "Unread")

        tap(blake)
        let first = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Blake’s exact first reply")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertTrue(first.isHittable)
        XCTAssertTrue(try waitForUnreads(0, fixture: .groupedPreviews))
        capture("132-exact-first-target")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(parent.waitForExistence(timeout: 10))
        XCTAssertEqual(parent.value as? String, "Read")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(unread.waitForNonExistence(timeout: 10))
        let active = app.descendants(matching: .any).matching(identifier: "shared-entry-activity-overline")
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Active")).firstMatch
        XCTAssertTrue(active.exists)
        let devon = try sharedActivityReceipts(fixture: .groupedPreviews, viewer: "devon")
        let blakeReceipts = try sharedActivityReceipts(fixture: .groupedPreviews, viewer: "blake")
        let caseyReceipts = try sharedActivityReceipts(fixture: .groupedPreviews, viewer: "casey")
        XCTAssertEqual(devon.count, 2)
        XCTAssertEqual(blakeReceipts.count, 1)
        let fromCasey = try XCTUnwrap(blakeReceipts.first)
        XCTAssertEqual(caseyReceipts.count, 1)
        let fromBlake = try XCTUnwrap(caseyReceipts.first)
        XCTAssertEqual(Set(devon.map(\.entry_id)), Set([fromCasey.entry_id, fromBlake.entry_id]))
        XCTAssertNotEqual(fromCasey.entry_id, fromBlake.entry_id)
        XCTAssertTrue(devon.allSatisfy { $0.root_id == fromCasey.root_id && $0.root_id == fromBlake.root_id })
        XCTAssertTrue(devon.allSatisfy { $0.notification_id != fromCasey.notification_id && $0.notification_id != fromBlake.notification_id })
        capture("132-feed-and-inbox-synchronized")
    }

    func testActivityPreviews132DarkAccessibility() throws {
        try launchSharedActivity(as: "devon", fixture: .groupedPreviews, appearance: "dark")
        let (_, blake, casey) = openExactPreviewGroup132()
        scrollToBody(casey, scrollWhileOffscreen: true)
        capture("132-dark-accessibility-nested-preview")
        scrollToBody(blake, scrollWhileOffscreen: true)
        capture("132-dark-accessibility-multiline-preview")
        XCTAssertEqual(try sharedActivityReceipts(fixture: .groupedPreviews, viewer: "devon").count, 2)
        assertLeadingBackButton()
        capture("autonomy-back-dark-accessibility")
        tap(app.buttons["Back"])
        XCTAssertTrue(app.buttons["notifications-bell"].waitForExistence(timeout: 10))
    }

    private func assertLeadingBackButton(file: StaticString = #filePath, line: UInt = #line) {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", "Back"))
        let back = matches.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 6), file: file, line: line)
        XCTAssertEqual(matches.count, 1, file: file, line: line)
        XCTAssertTrue(back.isEnabled && back.isHittable, file: file, line: line)
        XCTAssertEqual(back.frame.width, 44, accuracy: 1, file: file, line: line)
        XCTAssertEqual(back.frame.height, 44, accuracy: 1, file: file, line: line)
        XCTAssertLessThan(back.frame.midX, app.frame.width / 4, file: file, line: line)
    }

    func testNotificationDelivery135JoinAndReminderCopy() throws {
        try launchSharedActivity(as: "devon", fixture: .groupedPreviews, appearance: "light")
        tap(app.buttons["notifications-bell"])
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        let join = rows.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                             "Evan Park", "Joined a shared entry")).firstMatch
        XCTAssertTrue(join.waitForExistence(timeout: 15))
        scrollToBody(join, scrollWhileOffscreen: true)
        XCTAssertTrue(join.label.contains("130 Shared conversation"))
        capture("135-join-actor-action-preview")
        tap(join)
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "130 Shared conversation")).firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        XCTAssertTrue(root.isHittable)
        capture("135-join-opens-shared-entry")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(join.waitForExistence(timeout: 10))

        let reminder = rows.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                 "Reminder for Devon Rivera", "Return to this decision")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 15))
        scrollToBody(reminder, scrollWhileOffscreen: true)
        capture("135-reminder-name-and-note")
        tap(reminder)
        let reminderBody = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                                "131 Reminder to review the design")).firstMatch
        XCTAssertTrue(reminderBody.waitForExistence(timeout: 10))
        XCTAssertTrue(reminderBody.isHittable)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 10))
        scrollToBody(reminder, scrollWhileOffscreen: true)
        XCTAssertEqual(reminder.value as? String, "Read")
        capture("135-reminder-read-in-activity")
    }

    func testActivityPreviews132ReduceMotion() throws {
        try withReduceMotion {
            try launchSharedActivity(as: "avery", fixture: .groupedPreviews, appearance: "light")
            _ = openExactPreviewGroup132()
            capture("132-reduce-motion-grouped-previews")
        }
    }

    private func openExactPreviewGroup132() -> (XCUIElement, XCUIElement, XCUIElement) {
        tap(app.buttons["notifications-bell"])
        let group = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 15))
        XCTAssertTrue(group.label.contains("130 Shared conversation"))
        scrollToBody(group, scrollWhileOffscreen: true)
        tap(group)

        let items = app.buttons.matching(identifier: "activity-group-item")
        let blake = items.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                             "Blake Morgan", "Bring the draft on Tuesday.")).firstMatch
        let casey = items.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                             "Casey Ellis", "Casey’s exact nested reply")).firstMatch
        XCTAssertTrue(blake.waitForExistence(timeout: 12))
        XCTAssertTrue(casey.waitForExistence(timeout: 12))
        for reply in [casey, blake] {
            XCTAssertTrue(reply.label.localizedCaseInsensitiveContains("commented on") || reply.label.localizedCaseInsensitiveContains("replied to"))
            XCTAssertFalse(reply.label.contains("130 Shared conversation"))
        }
        return (group, blake, casey)
    }

    func testPolish129ActivityFailurePullRecoveryAndRead() throws {
        try launch(as: "avery", gateway: 55581, fixture: "polish-129", appearance: "light")
        try setVisual103("inbox/malformed", port: 55581)
        defer { try? setVisual103("inbox/normal", port: 55581) }
        tap(app.buttons["notifications-bell"])
        let failure = app.staticTexts["activity-load-failed"]
        XCTAssertTrue(failure.waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["No activity yet"].exists)
        assertQuietActivity()
        capture("129-initial-failure-pull-instruction")
        try setVisual103("inbox/normal", port: 55581)
        pullActivity()
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        let note = rows.matching(NSPredicate(format: "label CONTAINS %@", "Review the photos")).firstMatch
        let noNote = rows.matching(NSPredicate(format: "label CONTAINS %@", "128 candidate · no note")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 14))
        XCTAssertTrue(noNote.exists)
        XCTAssertTrue(failure.waitForNonExistence(timeout: 8))
        XCTAssertTrue(note.label.contains("128 candidate · with note"))
        XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "HISTORICAL NOTE")).firstMatch.exists)
        XCTAssertFalse(rows.matching(NSPredicate(format: "label CONTAINS %@", "FUTURE NOTE")).firstMatch.exists)
        assertQuietActivity()
        capture("129-activity-recovered-centered-clocks")
        tap(note)
        XCTAssertTrue(app.staticTexts["128 candidate · with note"].waitForExistence(timeout: 12))
        tap(app.buttons["Back"])
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertEqual(note.value as? String, "Read")

        try setVisual103("network/down", port: 55581)
        defer { try? setVisual103("network/up", port: 55581) }
        app.terminate()
        app.launch()
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(failure.waitForExistence(timeout: 15))
        XCTAssertGreaterThan(rows.count, 0)
        assertQuietActivity()
        capture("129-offline-relaunch-retained-rows")
        try setVisual103("network/up", port: 55581)
        pullActivity()
        XCTAssertTrue(note.waitForExistence(timeout: 14))
        XCTAssertTrue(failure.waitForNonExistence(timeout: 8))
    }

    func testPolish129ActivityDarkAccessibility() throws {
        try launch(as: "avery", gateway: 55581, fixture: "polish-129", appearance: "dark")
        tap(app.buttons["notifications-bell"])
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 16))
        assertQuietActivity()
        capture("129-dark-short-reminder")
        let note = rows.matching(NSPredicate(format: "label CONTAINS %@", "Review the photos")).firstMatch
        if !note.isHittable { app.scrollViews["activity-inbox-scroll"].swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        capture("129-dark-multiline-reminder")
    }

    func testPolish129EmptyActivity() throws {
        try launch(as: "blake", gateway: 55581, fixture: "polish-129", appearance: "dark")
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["No activity yet"].waitForExistence(timeout: 12))
        assertQuietActivity()
        capture("129-confirmed-empty")
    }

    func testPolish129ReactionRhythmLight() throws {
        try verifyPolish129Reactions(appearance: "light")
    }

    func testPolish129ReactionRhythmDarkReduceMotion() throws {
        try withReduceMotion { try verifyPolish129Reactions(appearance: "dark", evidence: "dark-reduce-motion") }
    }

    func testPolish129ReactionRhythmDarkAccessibility() throws {
        try verifyPolish129Reactions(appearance: "dark", evidence: "dark-accessibility")
    }

    private func verifyPolish129Reactions(appearance: String, evidence: String? = nil) throws {
        try launch(as: "avery", gateway: 55581, fixture: "polish-129", appearance: appearance)
        let chips = app.descendants(matching: .any).matching(identifier: "entry-reaction-chip")
        let root = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "129 attachment and wrapped reactions")).firstMatch
        scrollToBody(root, scrollWhileOffscreen: true)
        tap(root)
        let comment = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "129 multiline comment")).firstMatch
        XCTAssertTrue(chips.element(boundBy: 9).waitForExistence(timeout: 10))
        let rootChips = chips.allElementsBoundByIndex.prefix(10)
        XCTAssertGreaterThan(Set(rootChips.map { Int($0.frame.midY) }).count, 1)
        XCTAssertTrue(rootChips.allSatisfy { $0.frame.width >= 44 && $0.frame.height >= 44 })
        let adds = app.buttons.matching(identifier: "add-entry-reaction")
        let entryAction = adds.matching(NSPredicate(format: "label == %@", "Add reaction to entry")).firstMatch
        scrollToBody(entryAction, scrollWhileOffscreen: true)
        capture("129-\(evidence ?? appearance)-wrapped-entry-attachment")
        scrollToBody(comment, scrollWhileOffscreen: true)
        let commentAction = adds.matching(NSPredicate(format: "label == %@", "Add reaction to comment")).firstMatch
        scrollToBody(commentAction, scrollWhileOffscreen: true)
        capture("129-\(evidence ?? appearance)-multiline-comment")
        tap(app.buttons["Back"])

        let single = app.staticTexts["129 single reaction"].firstMatch
        scrollToBody(single, scrollWhileOffscreen: true)
        tap(single)
        XCTAssertTrue(chips.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(chips.count, 1)
        XCTAssertGreaterThanOrEqual(chips.firstMatch.frame.width, 44)
        XCTAssertGreaterThanOrEqual(chips.firstMatch.frame.height, 44)
        capture("129-\(evidence ?? appearance)-single-pill")
    }

    func testPolish129CollectionEditContinuity() throws {
        try launch(as: "avery", gateway: 55581, fixture: "polish-129", appearance: "light")
        let entries = app.buttons.matching(identifier: "entry-collection")
        let parent = entries.matching(NSPredicate(format: "label == %@", "129 Research")).firstMatch
        let child = entries.matching(NSPredicate(format: "label == %@", "129 Notes")).firstMatch
        let parentBody = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "129 parent edit")).firstMatch
        let childBody = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "129 child edit")).firstMatch
        let marker = UUID().uuidString.prefix(5)
        func save(_ row: XCUIElement, addition: String) throws {
            scrollToBody(row, scrollWhileOffscreen: true)
            tap(try XCTUnwrap(moreAction(above: row)))
            let edit = app.buttons["Edit entry"].firstMatch
            XCTAssertTrue(edit.waitForExistence(timeout: 8))
            tap(edit)
            let editor = app.textViews["full-screen-text-editor"].firstMatch
            XCTAssertTrue(editor.waitForExistence(timeout: 8))
            tap(editor)
            editor.typeKey(.rightArrow, modifierFlags: .command)
            editor.typeText(" " + addition)
            tap(app.buttons["full-screen-editor-submit"])
            XCTAssertTrue(editor.waitForNonExistence(timeout: 8))
        }

        try setVisual103("editor/slow", port: 55581)
        defer { try? setVisual103("editor/normal", port: 55581) }
        try save(parentBody, addition: "parent-\(marker)")
        XCTAssertTrue(parent.exists)
        capture("129-collection-label-pending-parent-save")
        let savedParent = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "parent-\(marker)")).firstMatch
        XCTAssertTrue(savedParent.waitForExistence(timeout: 16))
        XCTAssertTrue(parent.exists)
        capture("129-collection-label-confirmed-parent-save")
        tap(savedParent)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        XCTAssertTrue(savedParent.exists)
        tap(app.buttons["Back"])
        try setVisual103("editor/normal", port: 55581)

        scrollToBody(childBody)
        XCTAssertTrue(child.exists)
        try setVisual103("network/down", port: 55581)
        defer { try? setVisual103("network/up", port: 55581) }
        try save(childBody, addition: "child-\(marker)")
        XCTAssertTrue(child.exists)
        app.terminate()
        app.launch()
        scrollToBody(childBody)
        XCTAssertTrue(child.exists)
        capture("129-offline-collection-label-relaunch")
        try setVisual103("network/up", port: 55581)
        let savedChild = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "child-\(marker)")).firstMatch
        scrollToBody(savedChild, timeout: 25)
        XCTAssertTrue(child.exists)
        XCTAssertTrue(app.staticTexts["129 retained source"].exists)
        capture("129-subcollection-label-after-offline-save")
        scrollToBody(child, scrollWhileOffscreen: true)
        tap(child)
        let active = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "129 Research", "129 Notes")).firstMatch
        XCTAssertTrue(active.waitForExistence(timeout: 10))
        XCTAssertTrue(savedChild.exists)
        capture("129-edited-subcollection-destination")
    }

    func testActivity128DarkReminders() throws {
        try launch(as: "avery", gateway: 55579, fixture: "activity-128", appearance: "dark")
        tap(app.buttons["notifications-bell"])
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        let note = rows.matching(NSPredicate(format: "label CONTAINS %@", "Review the photos")).firstMatch
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 18))
        if !note.exists { app.scrollViews.firstMatch.swipeUp() }
        XCTAssertTrue(note.waitForExistence(timeout: 8))
        capture("128-dark-reminder-note-accessibility")
    }

    func testActivity128EntryAndCommentReactionSpacing() throws {
        try launch(as: "avery", gateway: 55579, fixture: "activity-128", appearance: "light")
        let entry = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "128 media and reactions")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 12))
        let add = app.buttons.matching(identifier: "add-entry-reaction")
        XCTAssertTrue(add.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(add.firstMatch.label, "Add reaction to entry")
        capture("128-feed-entry-attachment-and-reactions")
        tap(entry)

        let comment = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "128 multiline comment")).firstMatch
        XCTAssertTrue(comment.waitForExistence(timeout: 10))
        scrollToBody(comment)
        let chips = app.descendants(matching: .any).matching(identifier: "entry-reaction-chip")
        let chip = chips.matching(NSPredicate(format: "label == %@", "light bulb")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(chip.frame.height, 44)
        XCTAssertGreaterThanOrEqual(chip.frame.width, 44)
        capture("128-light-multiline-comment-and-reactions")
        tap(chip)
        XCTAssertTrue(chip.waitForNonExistence(timeout: 8))
        XCTAssertTrue(comment.exists)
        let commentAdd = try XCTUnwrap(add.allElementsBoundByIndex.filter { $0.frame.midY > comment.frame.midY }.first)
        tap(commentAdd)
        let option = app.buttons.matching(identifier: "reaction-emoji-option")
            .matching(NSPredicate(format: "label == %@", "light bulb")).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 8))
        tap(option)
        XCTAssertTrue(chip.waitForExistence(timeout: 8))
    }

    func testActivity128EmptyInbox() throws {
        try launch(as: "blake", gateway: 55579, fixture: "activity-128", appearance: "dark")
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["No activity yet"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch.exists)
        capture("128-dark-confirmed-empty")
    }

    func testReactions127PickerReminderAndOfflineRecovery() throws {
        try verifyReactions127Author(appearance: "light")
    }

    func testReactions127AccessibilityLarge() throws {
        try verifyReactions127Author(appearance: "dark", exerciseOffline: false)
    }

    private func verifyReactions127Author(
        appearance: String, exerciseOffline: Bool = true, exerciseReminder: Bool = true
    ) throws {
        try launch(as: "avery", gateway: 55568, fixture: "reactions-127", appearance: appearance)
        let personal = app.staticTexts["Reaction 127 personal thought"]
        XCTAssertTrue(personal.waitForExistence(timeout: 10))
        tap(personal)
        let add = app.buttons.matching(identifier: "add-entry-reaction").firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        let initialHeart = reactionChip127("red heart")
        if initialHeart.waitForExistence(timeout: 2), initialHeart.isSelected {
            tap(initialHeart)
            XCTAssertTrue(initialHeart.waitForNonExistence(timeout: 8))
        }
        tap(add)
        let heart = app.buttons.matching(identifier: "reaction-emoji-option")
            .matching(NSPredicate(format: "label == %@", "red heart")).firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 8))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture("127-quick-picker-\(appearance)")
        tap(heart)
        let heartChip = reactionChip127("red heart")
        XCTAssertTrue(heartChip.waitForExistence(timeout: 8))
        XCTAssertEqual(heartChip.value as? String, "1 reaction")
        XCTAssertTrue(heartChip.isSelected)
        capture("127-first-reaction-\(appearance)")

        tap(add)
        let browse = app.buttons["browse-reaction-emoji"]
        XCTAssertTrue(browse.waitForExistence(timeout: 8))
        tap(browse)
        let search = app.textFields["reaction-emoji-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        capture("127-full-picker-\(appearance)")
        tap(search)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        search.typeText("partying face")
        let party = app.buttons.matching(identifier: "reaction-emoji-option")
            .matching(NSPredicate(format: "label == %@", "partying face")).firstMatch
        XCTAssertTrue(party.waitForExistence(timeout: 8))
        capture("127-picker-search-\(appearance)")
        tap(party)
        XCTAssertTrue(reactionChip127("partying face").waitForExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        heartChip.press(forDuration: 0.6)
        XCTAssertTrue(app.staticTexts["❤️ Reactions"].waitForExistence(timeout: 8))
        capture("127-attribution-\(appearance)")
        tap(app.descendants(matching: .any)["sheet-grabber"].firstMatch)
        if app.staticTexts["❤️ Reactions"].exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        }
        XCTAssertTrue(app.staticTexts["❤️ Reactions"].waitForNonExistence(timeout: 8))
        tap(heartChip)
        XCTAssertTrue(heartChip.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Entry"].exists)
        XCTAssertTrue(reactionChip127("partying face").exists)
        tap(app.buttons["Back"].firstMatch)

        guard exerciseReminder else { return }
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        let reminder = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "Read the first sentence again.")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        capture("127-due-reminder-\(appearance)")
        tap(reminder)
        XCTAssertTrue(personal.waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        XCTAssertTrue(reminder.exists)
        tap(app.buttons["Back"].firstMatch)

        guard exerciseOffline else { return }
        try setVisual103("network/down", port: 55568)
        defer { try? setVisual103("network/up", port: 55568) }
        XCTAssertTrue(personal.waitForExistence(timeout: 8))
        tap(personal)
        tap(app.buttons.matching(identifier: "add-entry-reaction").firstMatch)
        let raised = app.buttons.matching(identifier: "reaction-emoji-option")
            .matching(NSPredicate(format: "label == %@", "raising hands")).firstMatch
        // The recent tray can displace one default after two selections.
        if raised.exists { tap(raised) }
        else {
            tap(app.buttons["browse-reaction-emoji"])
            let input = app.textFields["reaction-emoji-search"]
            tap(input)
            input.typeText("raising hands")
            tap(raised)
        }
        XCTAssertTrue(reactionChip127("raising hands").waitForExistence(timeout: 8))
        app.terminate()
        app.launch()
        XCTAssertTrue(personal.waitForExistence(timeout: 10))
        tap(personal)
        XCTAssertTrue(reactionChip127("raising hands").waitForExistence(timeout: 8))
        capture("127-offline-relaunch")
        try setVisual103("network/up", port: 55568)
    }

    func testRetrieval141SearchAndExactComment() throws {
        try launch(as: "blake", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let field = openSearch141()
        XCTAssertTrue(app.buttons["search-random"].exists)
        XCTAssertTrue(app.buttons["search-collections"].exists)
        capture("141-search-landing-light")

        let start = ProcessInfo.processInfo.systemUptime
        search141("Baltimroe", field: field)
        let correction = app.buttons["Try “baltimore”"]
        let first = match141("footbridge plan")
        let nested = match141("tide chart")
        let visible = first.waitForExistence(timeout: 10) || nested.waitForExistence(timeout: 5)
        XCTAssertTrue(visible)
        print("retrieval query-to-accessibility-ms=\(Int((ProcessInfo.processInfo.systemUptime - start) * 1000))")
        XCTAssertTrue(correction.waitForExistence(timeout: 8))
        capture("141-typo-and-query")
        tap(correction)
        let disclosure = app.buttons["search-group-matches"].firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 8))
        tap(disclosure)
        XCTAssertTrue(nested.waitForExistence(timeout: 8))
        XCTAssertTrue(first.exists)
        capture("141-grouped-comment-matches")
        let y = nested.frame.minY
        tap(nested)
        let exact = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Baltimore marina tide chart")).firstMatch
        XCTAssertTrue(exact.waitForExistence(timeout: 10))
        XCTAssertTrue(exact.isHittable)
        capture("141-exact-comment")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(nested.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "baltimore")
        XCTAssertEqual(nested.frame.minY, y, accuracy: 12)
        capture("141-restored-search")

        search141("zqvnoentry141", field: field)
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "zqvnoentry141")
        capture("141-empty-recovery")
    }

    func testRetrieval141OfflinePersonal() throws {
        try launch(as: "blake", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let field = openSearch141()
        search141("Basalt", field: field)
        let personal = match141("Basalt private")
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        try setVisual103("network/down", port: 55592)
        defer { try? setVisual103("network/up", port: 55592) }
        app.terminate()
        app.launch()
        let offline = openSearch141()
        search141("Basalt", field: offline)
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        capture("141-offline-personal-search")
        tap(personal)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 Basalt private")).firstMatch
            .waitForExistence(timeout: 8))
        capture("141-offline-personal-detail")
        tap(app.buttons["Back"].firstMatch)
        let shared = match141("footbridge plan")
        search141("footbridge", field: offline)
        XCTAssertTrue(app.staticTexts["No matches in saved entries"].waitForExistence(timeout: 12))
        XCTAssertFalse(shared.exists)
        capture("141-offline-shared-hidden")
        try setVisual103("network/up", port: 55592)
        tap(app.buttons["Retry search sync"])
        XCTAssertTrue(shared.waitForExistence(timeout: 12))
        XCTAssertEqual(offline.value as? String, "footbridge")
        capture("141-reconnect-restored-shared")
    }

    func testRetrieval141ScopeAndFilters() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let tabs = app.scrollViews["collection-navigation"]
        let research = tabs.buttons["Research 141"]
        XCTAssertTrue(research.waitForExistence(timeout: 10))
        tap(research)
        let field = openSearch141()
        let scope = app.buttons["search-scope"]
        search141("Foxen procedure independent tasks", field: field)
        XCTAssertTrue(match141("Foxen workflow").waitForExistence(timeout: 10))
        XCTAssertTrue(scope.label.contains("All"))
        tap(scope)
        let parentScope = app.buttons["Research 141"].firstMatch
        XCTAssertTrue(parentScope.waitForExistence(timeout: 8))
        tap(parentScope)
        let apply = app.buttons["apply-search-filters"]
        tap(apply)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 8))
        XCTAssertTrue(scope.label.contains("Research 141"))
        capture("141-collection-scope-conceptual")

        let chips = app.scrollViews["search-filter-chips"]
        let sort = app.buttons["search-filter-sort"]
        revealChip144(sort, in: chips, towardEnd: true)
        tap(sort)
        XCTAssertTrue(app.staticTexts["Sort"].waitForExistence(timeout: 8))
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        XCTAssertLessThan(apply.frame.height, 140)
        capture("141-filter-sheet")
        let oldest = app.buttons["Oldest"].firstMatch
        XCTAssertTrue(oldest.waitForExistence(timeout: 8))
        tap(oldest)
        tap(apply)
        let clear = app.buttons["clear-search-refinements"]
        XCTAssertTrue(clear.waitForExistence(timeout: 8))
        revealChip144(clear, in: chips, towardEnd: true)
        capture("141-applied-sort")
        tap(clear)
        XCTAssertTrue(clear.waitForNonExistence(timeout: 8))

        let clearScope = app.buttons["clear-search-scope"]
        revealChip144(clearScope, in: chips, towardEnd: false)
        tap(clearScope)
        XCTAssertTrue(scope.label.contains("All"))
        search141("Team Notes", field: field)
        let collection = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Team Notes 141")).firstMatch
        XCTAssertTrue(collection.waitForExistence(timeout: 8))
        capture("141-collection-result")
        tap(collection)
        let breadcrumb = tabs.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Team Notes 141")).firstMatch
        XCTAssertTrue(breadcrumb.waitForExistence(timeout: 10))
        XCTAssertTrue(breadcrumb.isSelected)
    }

    func testRetrieval141RandomDraftAndSingleRoute() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "dark")
        _ = openSearch141()
        let random = app.buttons["search-random"]
        XCTAssertTrue(random.waitForExistence(timeout: 8))
        tap(random)
        let next = app.buttons["next-random-entry"]
        XCTAssertTrue(next.waitForExistence(timeout: 15))
        let body = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 ")).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        let first = body.label
        let draft = app.textViews["composer-editor"].firstMatch
        XCTAssertTrue(draft.waitForExistence(timeout: 8))
        tap(draft)
        draft.typeText("Unposted retrieval draft")
        capture("141-random-first-draft")

        var visited: Set<String> = [first]
        for _ in 0..<6 {
            let previous = body.label
            tap(next)
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                body.exists && body.label != previous
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 9), .completed)
            XCTAssertTrue(visited.insert(body.label).inserted)
            XCTAssertFalse((draft.value as? String)?.contains("Unposted retrieval draft") == true)
        }
        capture("141-random-replacement")
        for _ in 0..<7 where body.label != first {
            let previous = body.label
            tap(next)
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                body.exists && body.label != previous
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 9), .completed)
        }
        XCTAssertEqual(body.label, first)
        XCTAssertTrue((draft.value as? String)?.contains("Unposted retrieval draft") == true)
        capture("141-random-draft-restored")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(random.waitForExistence(timeout: 8))
        XCTAssertFalse(next.exists)
        capture("141-random-back-to-landing")
    }

    func testRetrieval141RepresentativeArchive() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let field = openSearch141()
        for (query, excerpt) in [
            ("Notebook margin quote", "Notebook margin quote"),
            ("snowy blankets", "first snowy evening"),
            ("weekend oranges", "Weekend errands"),
            ("Astronomy field guide", "Astronomy field guide"),
            ("Casey Fixture", "Harbor planning")
        ] {
            search141(query, field: field)
            XCTAssertTrue(match141(excerpt).waitForExistence(timeout: 10), query)
        }
        search141("Foxen zqvnoentry141", field: field)
        XCTAssertTrue(app.staticTexts["Possible matches"].waitForExistence(timeout: 10))
        capture("141-possible-matches")
        search141("folding bike joke", field: field)
        let photo = match141("folding bike")
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        XCTAssertTrue(photo.label.contains("Photo"))
        capture("141-photo-result")
        tap(photo)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 The folding bike")).firstMatch
            .waitForExistence(timeout: 8))
        capture("141-photo-detail")
    }

    func testRetrieval141AccessibilityAndRevocation() throws {
        try launch(as: "casey", gateway: 55592, fixture: "retrieval-141", appearance: "dark")
        let field = openSearch141()
        capture("141-accessibility-landing")
        search141("footbridge", field: field)
        let row = match141("footbridge plan")
        XCTAssertTrue(row.waitForExistence(timeout: 14))
        XCTAssertGreaterThanOrEqual(row.frame.height, 44)
        capture("141-accessibility-exact-result")
        tap(app.buttons["search-filter-content"])
        let apply = app.buttons["apply-search-filters"]
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        capture("141-accessibility-filters")
        tap(apply)
        XCTAssertTrue(row.waitForExistence(timeout: 8))
        try setVisual103("revoke?viewer=casey", port: 55592)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(row.waitForNonExistence(timeout: 15))
        XCTAssertEqual(field.value as? String, "footbridge")
        capture("141-withdrawn-search-result")
    }

    func testRetrieval141AccountSwitch() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let first = openSearch141()
        search141("Foxen", field: first)
        let privateEntry = match141("Foxen workflow")
        XCTAssertTrue(privateEntry.waitForExistence(timeout: 10))
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Settings"])
        tap(app.buttons["Manage account"])
        tap(app.buttons["Sign out"])
        XCTAssertTrue(app.buttons["Continue with email"].waitForExistence(timeout: 12))

        try launch(as: "blake", gateway: 55592, fixture: "retrieval-141", appearance: "light")
        let second = openSearch141()
        search141("Foxen", field: second)
        XCTAssertTrue(app.staticTexts["No matches"].waitForExistence(timeout: 12))
        XCTAssertFalse(privateEntry.exists)
        capture("141-account-switch-isolated-search")
        search141("Basalt", field: second)
        XCTAssertTrue(match141("Basalt private").waitForExistence(timeout: 12))
    }

    func testRetrieval141ReduceMotion() throws {
        try withReduceMotion {
            try launch(as: "avery", gateway: 55592, fixture: "retrieval-141", appearance: "dark")
            _ = openSearch141()
            tap(app.buttons["search-random"])
            let next = app.buttons["next-random-entry"]
            XCTAssertTrue(next.waitForExistence(timeout: 15))
            let body = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 ")).firstMatch
            XCTAssertTrue(body.waitForExistence(timeout: 8))
            let previous = body.label
            tap(next)
            let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                body.exists && body.label != previous
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 10), .completed)
            capture("141-random-reduce-motion")
            tap(app.buttons["Back"].firstMatch)
            XCTAssertTrue(app.buttons["search-random"].waitForExistence(timeout: 8))
        }
    }

    func testSheets144ShareRepeated() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-144", appearance: "light")
        try repeatShare144(name: "light")
    }

    func testSheets144CompactAndKeyboard() throws {
        try verifyCompactShareAndKeyboard(gateway: 55592, fixture: "retrieval-144")
    }

    private func verifyCompactShareAndKeyboard(gateway: Int, fixture: String) throws {
        try launch(as: "avery", gateway: gateway, fixture: fixture, appearance: "dark")
        if fixture == "motion-145" {
            let field = openSearch141()
            search141("145 Motion reference entry", field: field)
            let result = match141("145 Motion reference entry")
            XCTAssertTrue(result.waitForExistence(timeout: 12))
            tap(result)
            XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        }
        try repeatShare144(name: "compact")
        let share = app.buttons["Share entry"].firstMatch
        tap(share)
        let email = app.buttons["Share by email"].firstMatch
        XCTAssertTrue(email.waitForExistence(timeout: 6))
        tap(email)
        if app.buttons["Skip"].waitForExistence(timeout: 4) { tap(app.buttons["Skip"]) }
        let recipient = app.textFields["Recipient’s email"]
        XCTAssertTrue(recipient.waitForExistence(timeout: 8))
        tap(recipient)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        recipient.typeText("fixture@example.com")
        let keyboard = app.keyboards.firstMatch
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            keyboard.exists && keyboard.frame.height > 100 && recipient.frame.maxY < keyboard.frame.minY + 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 8), .completed)
        capture("144-share-keyboard")
        dragSheet(distance: 155)
        XCTAssertTrue(recipient.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
    }

    func testSheets144ActionsAndReduceMotion() throws {
        try withReduceMotion {
            try launch(as: "avery", gateway: 55592, fixture: "retrieval-144", appearance: "dark")
            try repeatShare144(name: "reduced")
            let body = app.staticTexts["144 Willow reference archive"].firstMatch
            scrollToBody(body)
            tap(try XCTUnwrap(moreAction(above: body)))
            let add = app.buttons["Add to collection"]
            XCTAssertTrue(add.waitForExistence(timeout: 8))
            capture("144-entry-actions")
            tap(add)
            let picker = app.staticTexts["Add to collection"].firstMatch
            XCTAssertTrue(picker.waitForExistence(timeout: 8))
            capture("144-add-to-collection")
            tap(app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "xmark", "close"])).firstMatch)
            XCTAssertTrue(picker.waitForNonExistence(timeout: 8))
            scrollToBody(body)
            tap(try XCTUnwrap(moreAction(above: body)))
            tap(app.buttons["Remind me"].firstMatch)
            let tomorrow = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
            XCTAssertTrue(tomorrow.waitForExistence(timeout: 8))
            capture("144-reminder-actions")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
            XCTAssertTrue(tomorrow.waitForNonExistence(timeout: 8))
            tap(app.scrollViews["collection-navigation"].buttons["Research 141"])
            tap(app.buttons["Collection actions"])
            let rename = app.buttons["Rename collection"]
            XCTAssertTrue(rename.waitForExistence(timeout: 8))
            capture("144-collection-actions")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
            XCTAssertTrue(rename.waitForNonExistence(timeout: 8))
        }
    }

    private func repeatShare144(name: String) throws {
        let share = app.buttons["Share entry"].firstMatch
        let copy = app.buttons["Copy Link"].firstMatch
        let grabber = app.buttons["sheet-grabber"]
        XCTAssertTrue(share.waitForExistence(timeout: 8))
        var first: CGRect?
        for index in 0..<3 {
            tap(share)
            XCTAssertTrue(copy.waitForExistence(timeout: 6))
            XCTAssertTrue(grabber.exists)
            if let first { XCTAssertEqual(grabber.frame.minY, first.minY, accuracy: 1) }
            else { first = grabber.frame }
            capture("144-share-\(name)-\(index)")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
            XCTAssertTrue(copy.waitForNonExistence(timeout: 6))
        }
    }

    func testSearch144LandingChipsAndRandom() throws {
        try launch(as: "avery", gateway: 55592, fixture: "retrieval-144", appearance: "light")
        let field = openSearch141()
        let ids = ["search-recent-images", "search-recent-links", "search-recent-files", "search-random", "search-collections"]
        let rows = ids.map { app.buttons[$0] }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 8))
        for (upper, lower) in zip(rows, rows.dropFirst()) {
            XCTAssertTrue(upper.frame.maxY <= lower.frame.minY + 1)
            XCTAssertGreaterThanOrEqual(upper.frame.height, 43.5)
        }
        XCTAssertEqual(rows[3].frame.minY - rows[2].frame.maxY, 16, accuracy: 1)
        XCTAssertEqual(rows[4].frame.minY - rows[3].frame.maxY, 16, accuracy: 1)
        XCTAssertGreaterThanOrEqual(app.buttons["search-back"].frame.width, 43.5)
        capture("144-search-landing")
        tap(rows[3])
        let next = app.buttons["next-random-entry"]
        XCTAssertTrue(next.waitForExistence(timeout: 12))
        capture("144-random-shuffle")
        let visibleBody = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@",
                                                               "141 ", "144 ")).firstMatch
        XCTAssertTrue(visibleBody.waitForExistence(timeout: 8))
        let before = visibleBody.label
        tap(next)
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            visibleBody.exists && visibleBody.label != before
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 8), .completed)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(rows[3].waitForExistence(timeout: 8))
        search141("Foxen", field: field)
        let hit = match141("Foxen workflow")
        XCTAssertTrue(hit.waitForExistence(timeout: 10))
        let chips = app.scrollViews["search-filter-chips"]
        XCTAssertTrue(chips.exists)
        let sort = app.buttons["search-filter-sort"]
        revealChip144(sort, in: chips, towardEnd: true)
        tap(sort)
        let apply = app.buttons["apply-search-filters"]
        XCTAssertTrue(apply.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        XCTAssertLessThan(apply.frame.height, 140)
        let oldest = app.buttons["Oldest"].firstMatch
        XCTAssertTrue(oldest.waitForExistence(timeout: 8))
        tap(oldest)
        tap(apply)
        XCTAssertTrue(apply.waitForNonExistence(timeout: 8))
        XCTAssertTrue(sort.waitForExistence(timeout: 8))
        XCTAssertEqual(sort.value as? String, "Oldest")
        XCTAssertTrue(sort.isSelected)
        capture("144-filter-chips-selected")
        let firstY = hit.frame.minY
        tap(hit)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(hit.waitForExistence(timeout: 8))
        XCTAssertEqual(hit.frame.minY, firstY, accuracy: 12)
        XCTAssertEqual(field.value as? String, "Foxen")
        XCTAssertEqual(sort.value as? String, "Oldest")
        tap(app.buttons["Clear search"])
        XCTAssertTrue(app.buttons["Clear recent searches"].waitForExistence(timeout: 8))
        capture("144-search-history-divider")
    }

    func testSearch144RecentsAndPaging() throws {
        try verifySearchRecentsAndPaging(gateway: 55592, fixture: "retrieval-144")
    }

    private func verifySearchRecentsAndPaging(gateway: Int, fixture: String, pagesEntries: Bool = true) throws {
        try launch(as: "avery", gateway: gateway, fixture: fixture, appearance: "dark")
        _ = openSearch141()
        tap(app.buttons["search-recent-images"])
        let photos = app.buttons.matching(identifier: "search-recent-photo-preview")
        let galleryPreview = photos.matching(NSPredicate(format: "label == %@", "View 2 photos")).firstMatch
        XCTAssertTrue(galleryPreview.waitForExistence(timeout: 8))
        capture("144-recent-images")
        tap(galleryPreview)
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        capture("144-viewer-first")
        swipe144(from: 0.8, to: 0.22, at: 0.5)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Photo 2 of 2"))
            .firstMatch.waitForExistence(timeout: 8))
        capture("144-viewer-second")
        tap(close)
        let gallery = recent144("Alder trail gallery")
        XCTAssertTrue(gallery.waitForExistence(timeout: 8))
        tap(gallery)
        let firstBody = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "144 Alder trail")).firstMatch
        XCTAssertTrue(firstBody.waitForExistence(timeout: 8))
        let media = app.scrollViews["posted-image-gallery"]
        if media.exists {
            media.swipeLeft()
            XCTAssertTrue(firstBody.exists)
        }
        swipe144(from: 0.84, to: 0.18, at: firstBody.frame.midY / app.frame.height)
        if pagesEntries {
            let secondBody = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 The folding bike")).firstMatch
            XCTAssertTrue(secondBody.waitForExistence(timeout: 8))
            capture("144-entry-paged-forward")
            swipe144(from: 0.18, to: 0.84, at: secondBody.frame.midY / app.frame.height)
            XCTAssertTrue(firstBody.waitForExistence(timeout: 8))
        } else {
            XCTAssertTrue(firstBody.exists)
            XCTAssertFalse(app.buttons["Next entry"].exists)
            capture("146-recents-ordinary-detail")
        }
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(gallery.waitForExistence(timeout: 8))
        capture("144-recent-images-restored")
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["search-recent-links"])
        let link = recent144("Link for later")
        let list = app.scrollViews["search-recent-list"]
        for _ in 0..<4 where !link.isHittable { list.swipeUp() }
        XCTAssertTrue(link.isHittable)
        let y = link.frame.minY
        capture("144-recent-links")
        tap(link)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "141 Link for later")).firstMatch
            .waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(link.waitForExistence(timeout: 8))
        XCTAssertEqual(link.frame.minY, y, accuracy: 12)
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["search-recent-files"])
        let file = recent144("Trail field notes.pdf")
        XCTAssertTrue(file.waitForExistence(timeout: 8))
        capture("144-recent-files")
        tap(file)
        XCTAssertTrue(app.staticTexts["Trail field notes.pdf"].waitForExistence(timeout: 8))
    }

    func testSearch144RecentsOfflineRelaunch() throws {
        try verifySearchRecentsOfflineRelaunch(gateway: 55592, fixture: "retrieval-144")
    }

    private func verifySearchRecentsOfflineRelaunch(gateway: Int, fixture: String) throws {
        try launch(as: "avery", gateway: gateway, fixture: fixture, appearance: "light")
        _ = openSearch141()
        tap(app.buttons["search-recent-files"])
        let file = recent144("Trail field notes.pdf")
        XCTAssertTrue(file.waitForExistence(timeout: 12))
        try setVisual103("network/down", port: gateway)
        defer { try? setVisual103("network/up", port: gateway) }
        app.terminate()
        app.launch()
        _ = openSearch141()
        tap(app.buttons["search-recent-files"])
        XCTAssertTrue(file.waitForExistence(timeout: 12))
        capture("144-recent-files-offline")
        tap(file)
        XCTAssertTrue(app.staticTexts["Trail field notes.pdf"].waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(file.waitForExistence(timeout: 8))
    }

    private func recent144(_ text: String) -> XCUIElement {
        app.buttons.matching(identifier: "search-recent-entry")
            .matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func revealChip144(_ chip: XCUIElement, in scroll: XCUIElement, towardEnd: Bool) {
        func visible() -> Bool {
            guard chip.exists else { return false }
            let frame = chip.frame
            return !frame.isEmpty && scroll.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        for _ in 0..<5 where !visible() {
            if towardEnd { scroll.swipeLeft() } else { scroll.swipeRight() }
        }
        XCTAssertTrue(visible())
    }

    private func swipe144(from: CGFloat, to: CGFloat, at y: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
    }

    private func openSearch141() -> XCUIElement {
        tap(app.buttons["Search"].firstMatch)
        let field = app.textFields["search-thoughts-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        return field
    }

    private func search141(_ query: String, field: XCUIElement) {
        let clear = app.buttons["Clear search"]
        if clear.exists { tap(clear) }
        tap(field)
        field.typeText(query)
    }

    private func match141(_ clue: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "search-result-match")
            .matching(NSPredicate(format: "label CONTAINS[c] %@", clue)).firstMatch
    }

    func testSmoothness140SharedCommentHydration() throws {
        try verifySmoothnessThread(requireCoherent: false)
    }

    func testSmoothness140CoherentSharedCommentHydration() throws {
        try verifySmoothnessThread(requireCoherent: true)
    }

    func testSmoothness140ReduceMotion() throws {
        try withReduceMotion { try verifySmoothnessThread(requireCoherent: true) }
    }

    func testSmoothness140PersonalReactionSurvivesOfflineRelaunch() throws {
        try launch(as: "avery", gateway: 55588, fixture: "smoothness-140")
        let personal = app.staticTexts["Reaction 127 personal thought"]
        let chip = reactionChip127("light bulb")
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        tap(personal)
        XCTAssertTrue(chip.waitForExistence(timeout: 12))
        try setVisual103("network/down", port: 55588)
        defer { try? setVisual103("network/up", port: 55588) }
        app.terminate()
        app.launch()
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        tap(personal)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        XCTAssertTrue(chip.exists)
        capture("140-offline-personal-reaction")
    }

    func testSmoothness140AccountSwitch() throws {
        try launch(as: "avery", gateway: 55588, fixture: "smoothness-140")
        let personal = app.staticTexts["Reaction 127 personal thought"]
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        tap(personal)
        XCTAssertTrue(reactionChip127("light bulb").waitForExistence(timeout: 12))
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Settings"])
        let account = app.buttons["Manage account"]
        XCTAssertTrue(account.waitForExistence(timeout: 8))
        tap(account)
        let signOut = app.buttons["Sign out"]
        XCTAssertTrue(signOut.waitForExistence(timeout: 8))
        tap(signOut)
        XCTAssertTrue(app.buttons["Continue with email"].waitForExistence(timeout: 12))

        try launch(as: "blake", gateway: 55588, fixture: "smoothness-140")
        XCTAssertTrue(app.staticTexts["Reaction 127 shared thought"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.staticTexts["Reaction 127 personal thought"].exists)
        XCTAssertFalse(reactionChip127("light bulb").exists)
        capture("140-account-switch-private-cache-absent")
    }

    func testSmoothness140CachedEntryWithUnknownReactions() throws {
        try setVisual103("reactions/unavailable", port: 55588)
        defer { try? setVisual103("reactions/available", port: 55588) }
        try launch(as: "avery", gateway: 55588, fixture: "smoothness-140", appearance: "light")
        let personal = app.staticTexts["Reaction 127 personal thought"]
        let chip = reactionChip127("light bulb")
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        XCTAssertFalse(chip.exists)

        try setVisual103("network/down", port: 55588)
        defer { try? setVisual103("network/up", port: 55588) }
        app.terminate()
        app.launch()
        XCTAssertTrue(personal.waitForExistence(timeout: 12))
        tap(personal)
        let action = app.buttons.matching(identifier: "add-entry-reaction").firstMatch
        XCTAssertTrue(action.waitForExistence(timeout: 8))
        let y = action.frame.minY
        XCTAssertFalse(chip.exists)
        capture("140-offline-unknown-reaction")

        try setVisual103("reactions/available", port: 55588)
        try setVisual103("network/up", port: 55588)
        // The loopback gateway changes its HTTP response without a system
        // network-path or WebSocket event. Foreground activation revalidates.
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(chip.waitForExistence(timeout: 12))
        XCTAssertEqual(action.frame.minY, y, accuracy: 1)
        capture("140-reconciled-reaction-slot")
    }

    private func verifySmoothnessThread(requireCoherent: Bool) throws {
        try launch(as: "blake", gateway: 55588, fixture: "smoothness-140", appearance: "dark")
        let root = app.staticTexts["Reaction 127 shared thought"]
        let anchor = app.staticTexts["Smoothness fixture second reply"]
        let reaction = reactionChip127("light bulb")
        XCTAssertTrue(root.waitForExistence(timeout: 12))

        let navigation = ProcessInfo.processInfo.systemUptime
        tap(root)
        XCTAssertTrue(anchor.waitForExistence(timeout: 16))
        let firstFrame = anchor.frame
        let first = ProcessInfo.processInfo.systemUptime
        let completeAtFirstQuery = reaction.exists
        capture("140-thread-initial")
        XCTAssertTrue(reaction.waitForExistence(timeout: 12))
        let settled = ProcessInfo.processInfo.systemUptime
        let offset = anchor.frame.minY - firstFrame.minY
        capture("140-thread-settled")
        print("smoothness thread firstQueryMs=\(Int((first-navigation)*1000)) settledQueryMs=\(Int((settled-navigation)*1000)) displacementPt=\(offset) chipsAtFirstQuery=\(completeAtFirstQuery)")

        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        tap(root)
        XCTAssertTrue(anchor.waitForExistence(timeout: 12))
        let warmComplete = reaction.exists
        capture("140-thread-warm")
        print("smoothness warmThread chipsAtFirstQuery=\(warmComplete)")
        if requireCoherent {
            XCTAssertTrue(completeAtFirstQuery)
            XCTAssertTrue(warmComplete)
            XCTAssertEqual(offset, 0, accuracy: 1)
        }
    }

    func testSmoothness140ActivityHydration() throws {
        try verifySmoothnessActivity(requireCoherent: false)
    }

    func testSmoothness140CoherentActivityHydration() throws {
        try verifySmoothnessActivity(requireCoherent: true)
    }

    private func verifySmoothnessActivity(requireCoherent: Bool) throws {
        try launch(as: "devon", gateway: 55589, fixture: "shared-140", appearance: "light")
        let bell = app.buttons["notifications-bell"]
        let group = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        let groupItems = app.buttons.matching(identifier: "activity-group-item")
        let anchor = groupItems.matching(NSPredicate(format: "label CONTAINS %@", "Blake Morgan")).firstMatch
        let exact = groupItems.matching(NSPredicate(format: "label CONTAINS %@", "Casey’s exact nested reply")).firstMatch
        let start = ProcessInfo.processInfo.systemUptime
        tap(bell)
        XCTAssertTrue(group.waitForExistence(timeout: 18))
        if !anchor.exists { tap(group) }
        XCTAssertTrue(anchor.waitForExistence(timeout: 10))
        let first = ProcessInfo.processInfo.systemUptime
        let position = anchor.frame.minY
        let warmAtFirst = exact.exists
        capture("140-activity-initial")
        XCTAssertTrue(exact.waitForExistence(timeout: 15))
        let settled = ProcessInfo.processInfo.systemUptime
        let shift = anchor.frame.minY - position
        capture("140-activity-settled")
        print("smoothness activity firstQueryMs=\(Int((first-start)*1000)) settledQueryMs=\(Int((settled-start)*1000)) displacementPt=\(shift) previewAtFirstQuery=\(warmAtFirst)")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(bell.waitForExistence(timeout: 12))
        tap(bell)
        XCTAssertTrue(group.waitForExistence(timeout: 12))
        if !anchor.exists { tap(group) }
        let warm = exact.exists
        print("smoothness warmActivity previewAtFirstQuery=\(warm)")
        if requireCoherent {
            XCTAssertTrue(warmAtFirst)
            XCTAssertTrue(warm)
            XCTAssertEqual(shift, 0, accuracy: 1)
        }
        XCTAssertTrue(exact.waitForExistence(timeout: 12))
        capture("140-activity-warm")
    }

    func testReactions127SharedExactComment() throws {
        try launch(as: "blake", gateway: 55568, fixture: "reactions-127", appearance: "dark")
        let shared = app.staticTexts["Reaction 127 shared thought"]
        XCTAssertTrue(shared.waitForExistence(timeout: 10))
        tap(shared)
        let comment = app.staticTexts["Reaction 127 exact comment"]
        XCTAssertTrue(comment.waitForExistence(timeout: 8))
        tap(comment)
        let focus = app.staticTexts["Comment"]
        XCTAssertTrue(focus.waitForExistence(timeout: 8))
        let add = app.buttons.matching(identifier: "add-entry-reaction")
            .allElementsBoundByIndex.last
        tap(try XCTUnwrap(add))
        let emoji = app.buttons.matching(identifier: "reaction-emoji-option")
            .matching(NSPredicate(format: "label == %@", "light bulb")).firstMatch
        XCTAssertTrue(emoji.waitForExistence(timeout: 8))
        tap(emoji)
        XCTAssertTrue(reactionChip127("light bulb").waitForExistence(timeout: 8))
        XCTAssertTrue(focus.exists)
        capture("127-exact-comment-reaction")
    }

    func testReactions127ReduceMotion() throws {
        try withReduceMotion {
            try verifyReactions127Author(appearance: "dark", exerciseOffline: false, exerciseReminder: false)
        }
    }

    func testReactions127ExactActivityAndWrap() throws {
        try launch(as: "avery", gateway: 55568, fixture: "reactions-127", appearance: "light")
        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        let received = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                  "Reacted 💡 to your comment", "Reaction 127 exact comment")).firstMatch
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        let originalPosition = received.frame.minY
        capture("127-reaction-activity")
        tap(received)
        XCTAssertTrue(app.staticTexts["Comment"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Reaction 127 exact comment"].exists)
        capture("127-activity-exact-comment")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        XCTAssertTrue(received.waitForExistence(timeout: 8))
        XCTAssertEqual(received.frame.minY, originalPosition, accuracy: 2)
        XCTAssertEqual(received.value as? String, "Read")
        tap(app.buttons["Back"].firstMatch)
        let body = app.staticTexts["Reaction 127 personal thought"]
        XCTAssertTrue(body.waitForExistence(timeout: 8))
        tap(body)
        let chips = app.descendants(matching: .any).matching(identifier: "entry-reaction-chip")
        XCTAssertTrue(chips.element(boundBy: 8).waitForExistence(timeout: 8))
        let positions = Set(chips.allElementsBoundByIndex.map { $0.frame.midY })
        XCTAssertGreaterThan(positions.count, 1)
        capture("127-many-reactions-wrapped")
    }

    func testHostedReactions127WhileScrolling() throws {
        continueAfterFailure = false
        let bridge = URL(string: "http://127.0.0.1:55578")!
        let session = try JSONDecoder().decode(FocusSession.self,
            from: Data(contentsOf: bridge.appendingPathComponent("session")))
        func send(_ action: String) {
            let finished = expectation(description: action)
            Task {
                defer { finished.fulfill() }
                do {
                    var request = URLRequest(url: bridge.appendingPathComponent(action), timeoutInterval: 10)
                    request.httpMethod = "POST"
                    let (_, response) = try await URLSession.shared.data(for: request)
                    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
                } catch { XCTFail("Hosted fixture action failed") }
            }
            wait(for: [finished], timeout: 12)
        }

        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-multiplayer_production_qa", "YES",
                               "-multiplayer_realtime_v1", "YES", "-kebab.appearance", "dark"]
        app.launchEnvironment = [
            "KEBAB_MULTIPLAYER_SUPABASE_URL": session.origin,
            "KEBAB_MULTIPLAYER_SUPABASE_KEY": session.publishable,
            "KEBAB_MULTIPLAYER_QA_EMAIL": session.email,
            "KEBAB_MULTIPLAYER_QA_OTP": session.otp
        ]
        app.launch()
        let root = app.staticTexts["Hosted 127 live reaction"]
        XCTAssertTrue(root.waitForExistence(timeout: 30))
        let rocket = reactionChip127("rocket")
        XCTAssertFalse(rocket.exists)
        capture("127-hosted-feed-before")
        send("react")

        let viewport = app.scrollViews["feed-viewport"].firstMatch
        let y = root.frame.minY
        let start = viewport.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.76))
        let after = start.withOffset(CGVector(dx: 0, dy: -38))
        start.press(forDuration: 0.05, thenDragTo: after, withVelocity: .slow, thenHoldForDuration: 2.0)
        if root.frame.minY < viewport.frame.minY + 14 {
            viewport.swipeDown(velocity: .slow)
        }
        let settled = root.frame.minY
        XCTAssertTrue(rocket.waitForExistence(timeout: 6))
        XCTAssertFalse(rocket.isSelected)
        XCTAssertEqual(rocket.value as? String, "1 reaction")
        XCTAssertEqual(root.frame.minY, settled, accuracy: 1)
        XCTAssertLessThan(y - settled, 125)
        capture("127-hosted-feed-after")
        send("finish")
    }

    private func reactionChip127(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "entry-reaction-chip")
            .matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    func testCollection126NavigationLight() throws {
        try verifyCollectionNavigation(appearance: "light")
    }

    func testCollection126NavigationDark() throws {
        try verifyCollectionNavigation(appearance: "dark")
    }

    func testCollection126NavigationDarkReduceMotion() throws {
        try withReduceMotion { try verifyCollectionNavigation(appearance: "dark") }
    }

    private func verifyCollectionNavigation(appearance: String) throws {
        try launch(as: "avery", gateway: 55567, fixture: "collection-126", appearance: appearance)
        let tabs = app.scrollViews["collection-navigation"]
        let family = tabs.buttons["Family"]
        let inbox = tabs.buttons["Inbox"]
        let all = tabs.buttons["All"]
        let grabber = app.descendants(matching: .any)["sheet-grabber"].firstMatch

        XCTAssertTrue(family.waitForExistence(timeout: 12))
        tap(family)
        XCTAssertTrue(family.isSelected)
        XCTAssertFalse(grabber.exists)
        XCTAssertFalse(tabs.buttons["Jay"].exists)
        capture("126-selected-parent-\(appearance)")

        let editor = app.textViews["composer-editor"].firstMatch
        tap(editor)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        tap(family)
        let parent = app.buttons["All of Family"]
        XCTAssertTrue(parent.waitForExistence(timeout: 8))
        XCTAssertTrue(parent.isSelected)
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        capture("126-selector-parent-\(appearance)")
        tap(app.buttons["Jay"])
        let breadcrumb = tabs.buttons["Family, Jay"]
        XCTAssertTrue(breadcrumb.waitForExistence(timeout: 8))
        XCTAssertTrue(breadcrumb.isSelected)
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["126 child destination"].waitForExistence(timeout: 8))
        capture("126-selected-child-\(appearance)")

        tap(breadcrumb)
        XCTAssertTrue(app.buttons["Jay"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Jay"].isSelected)
        capture("126-selector-child-\(appearance)")
        let longFamilyChild = "Vacation Planning for the Whole Family"
        tap(app.buttons[longFamilyChild])
        let familyLongBreadcrumb = tabs.buttons["Family, \(longFamilyChild)"]
        XCTAssertTrue(familyLongBreadcrumb.waitForExistence(timeout: 8))
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 8))
        capture("126-short-parent-long-child-\(appearance)")
        tap(familyLongBreadcrumb)
        XCTAssertTrue(parent.waitForExistence(timeout: 6))
        tap(parent)
        XCTAssertTrue(family.waitForExistence(timeout: 6))
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 8))
        tap(inbox)
        XCTAssertTrue(inbox.isSelected)
        tap(inbox)
        XCTAssertFalse(grabber.exists)
        capture("126-parent-without-children-\(appearance)")
        tap(all)

        let childBody = app.staticTexts["126 child destination"]
        scrollToBody(childBody, scrollWhileOffscreen: true)
        tap(childBody)
        let back = app.buttons["Back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 8))
        XCTAssertTrue(back.isHittable)
        tap(back)
        let childMetadata = app.buttons.matching(identifier: "entry-collection")
            .matching(NSPredicate(format: "label == %@", "Jay")).firstMatch
        scrollToBody(childMetadata, scrollWhileOffscreen: true)
        tap(childMetadata)
        XCTAssertTrue(breadcrumb.waitForExistence(timeout: 8))
        XCTAssertTrue(breadcrumb.isSelected)
        XCTAssertFalse(back.isHittable)
        XCTAssertTrue(childBody.waitForExistence(timeout: 8))
        tap(all)

        let longChild = "Artificial Intelligence Planning Archive"
        let longParent = "Work Design and Technology Archive"
        let longMetadata = app.buttons.matching(identifier: "entry-collection")
            .matching(NSPredicate(format: "label == %@", longChild)).firstMatch
        scrollToBody(longMetadata, scrollWhileOffscreen: true)
        tap(longMetadata)
        let longBreadcrumb = tabs.buttons["\(longParent), \(longChild)"]
        XCTAssertTrue(longBreadcrumb.waitForExistence(timeout: 8))
        XCTAssertTrue(longBreadcrumb.isSelected)
        XCTAssertTrue(longBreadcrumb.isHittable)
        XCTAssertGreaterThanOrEqual(longBreadcrumb.frame.minX, tabs.frame.minX - 1)
        XCTAssertLessThanOrEqual(longBreadcrumb.frame.maxX, tabs.frame.maxX + 1)
        XCTAssertTrue(app.staticTexts["126 long child destination"].waitForExistence(timeout: 8))
        capture("126-both-long-\(appearance)")

        tap(longBreadcrumb)
        let shortChild = app.buttons["AI"]
        XCTAssertTrue(shortChild.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons[longChild].isSelected)
        capture("126-long-selector-\(appearance)")
        tap(shortChild)
        let longParentShortChild = tabs.buttons["\(longParent), AI"]
        XCTAssertTrue(longParentShortChild.waitForExistence(timeout: 8))
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 6))
        capture("126-long-parent-short-child-\(appearance)")

        tap(longParentShortChild)
        XCTAssertTrue(grabber.waitForExistence(timeout: 8))
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        outside.tap()
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 8))
        XCTAssertTrue(longParentShortChild.isSelected)

        for _ in 0..<8 {
            let frame = all.frame
            if !frame.isEmpty && tabs.frame.contains(frame) { break }
            tabs.swipeRight()
        }
        XCTAssertTrue(tabs.frame.contains(all.frame))
        tap(all)
        XCTAssertTrue(all.isSelected)
        let parentMetadata = app.buttons.matching(identifier: "entry-collection")
            .matching(NSPredicate(format: "label == %@", longParent)).firstMatch
        scrollToBody(parentMetadata, scrollWhileOffscreen: true)
        tap(parentMetadata)
        let parentTab = tabs.buttons[longParent]
        XCTAssertTrue(parentTab.waitForExistence(timeout: 8))
        XCTAssertTrue(parentTab.isSelected)
        XCTAssertFalse(back.isHittable)
        tap(parentTab)
        XCTAssertTrue(grabber.waitForExistence(timeout: 8))
        let handle = grabber.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        handle.press(forDuration: 0.05, thenDragTo: handle.withOffset(CGVector(dx: 0, dy: 220)))
        XCTAssertTrue(grabber.waitForNonExistence(timeout: 8))
        XCTAssertTrue(parentTab.isSelected)
    }

    func testCollection126OrdinaryShowLess() throws {
        try verifyFeedViewport(appearance: "light", lineCount: 13, gateway: 55567, fixture: "collection-126")
    }

    func testCollection126LongShowLess() throws {
        try verifyFeedViewport(appearance: "dark", lineCount: 42, gateway: 55567, fixture: "collection-126")
    }

    private func verifyFeedViewport(appearance: String, verifyInactivity: Bool = false,
                                    returnViaQuickTop: Bool = false, lineCount: Int = 26,
                                    gateway: Int = 55566, fixture: String = "invitation-114") throws {
        try launch(as: "avery", gateway: gateway, fixture: fixture, appearance: appearance)
        let title = "A long feed entry " + UUID().uuidString.prefix(6)
        let text = ([String(title)] + (1...lineCount).map { "Line \($0) keeps moving through the feed." })
            .joined(separator: "\n")
        let editor = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(editor)
        tap(editor)
        editor.typeText(text)
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", String(title))).firstMatch
        let jump = app.buttons["Jump to newest entry"]
        if !body.waitForExistence(timeout: 3), jump.isHittable { tap(jump) }
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        XCTAssertFalse(app.keyboards.firstMatch.exists)

        let feed = app.scrollViews["feed-viewport"]
        let viewport = try XCTUnwrap(feed.exists ? feed : app.scrollViews.allElementsBoundByIndex
            .max(by: { $0.frame.height < $1.frame.height }))
        let pill = app.buttons["collapse-expanded-entry"]
        let composer = app.descendants(matching: .any)["composer-capsule"].firstMatch
        let screen = app.frame
        func drag(_ distance: CGFloat, from y: CGFloat) {
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: screen.maxX - 8, dy: y))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.15)
        }

        let moreButtons = app.buttons.matching(identifier: "Show more")
        func entryToggle() -> XCUIElement? {
            guard body.exists else { return nil }
            let bodyBottom = body.frame.maxY
            return moreButtons.allElementsBoundByIndex.first {
                $0.isHittable && (bodyBottom...(bodyBottom + 64)).contains($0.frame.midY)
            }
        }
        for _ in 0..<6 where entryToggle() == nil {
            let distance: CGFloat = body.frame.maxY < viewport.frame.minY + 64 ? 115 : -115
            drag(distance, from: viewport.frame.midY)
        }
        let more = try XCTUnwrap(entryToggle())
        let collapsedViewport = viewport.frame
        let collapsedHeight = body.frame.height
        let collapsedBodyTop = body.frame.minY
        capture("122-collapsed-\(appearance)")
        tap(more)
        XCTAssertTrue(pill.waitForExistence(timeout: 4))
        XCTAssertEqual(composer.frame.minY - pill.frame.maxY, 12, accuracy: 0.5)
        let expandedViewport = viewport.frame
        print("Feed viewport \(collapsedViewport) → \(expandedViewport), screen \(screen), composer \(composer.frame), pill \(pill.frame)")
        capture("122-expanded-\(appearance)")
        XCTAssertEqual(expandedViewport.maxY, screen.maxY, accuracy: 1)
        XCTAssertEqual(expandedViewport, collapsedViewport)
        XCTAssertEqual(body.frame.minY, collapsedBodyTop, accuracy: 1)
        XCTAssertGreaterThan(body.frame.height, collapsedHeight + 80)
        if verifyInactivity {
            XCTAssertFalse(pill.waitForNonExistence(timeout: 17))
        }

        // Begin alongside the glass at composer height. The pan must reach
        // the feed in this strip and leave the pill up while the row is visible.
        let bodyTop = body.frame.minY
        drag(lineCount < 20 ? -130 : -172, from: composer.frame.midY)
        XCTAssertLessThan(body.frame.minY, bodyTop - 80)
        XCTAssertTrue(pill.exists)
        capture("122-scrolling-with-pill-\(appearance)")
        for _ in 0..<28 where pill.exists {
            // Accessibility sizes can wrap each fixture line several times.
            // Cover the body quickly, then sample the visibility boundary in short steps.
            let farFromBoundary = body.frame.maxY - viewport.frame.minY > viewport.frame.height
            drag(farFromBoundary ? -220 : -64, from: composer.frame.midY - 65)
        }
        XCTAssertFalse(pill.exists)
        if gateway == 55567 {
            XCTAssertGreaterThan(body.frame.maxY, viewport.frame.minY, "The pill fades before the expanded entry fully leaves")
        }
        XCTAssertEqual(viewport.frame, expandedViewport)
        drag(-144, from: composer.frame.midY)
        capture("122-scrolling-without-pill-\(appearance)")

        if returnViaQuickTop {
            XCTAssertTrue(jump.isHittable)
            tap(jump)
            XCTAssertTrue(jump.waitForNonExistence(timeout: 5))
        } else {
            for _ in 0..<14 where !pill.exists { drag(195, from: viewport.frame.minY + 64) }
        }
        XCTAssertTrue(pill.exists)
        XCTAssertEqual(composer.frame.minY - pill.frame.maxY, 12, accuracy: 0.5)
        capture("122-returned-to-expanded-entry-\(appearance)")

        tap(app.buttons["notifications-bell"])
        XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
        XCTAssertFalse(pill.exists)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(pill.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(body.frame.height, collapsedHeight + 80)

        tap(pill)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 4))
        if jump.isHittable { tap(jump) }
        XCTAssertTrue(body.waitForExistence(timeout: 8))
        XCTAssertEqual(body.frame.height, collapsedHeight, accuracy: 1)
        capture("122-explicit-collapse-\(appearance)")
    }

    func testClient121PasteLinksInCaptureAndThreadEditors() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let suffix = UUID().uuidString.prefix(6).lowercased()
        let root = "Paste capture \(suffix)"
        let comment = "Paste comment \(suffix)"
        let reply = "Paste reply \(suffix)"
        let compact = app.textViews["composer-editor"].firstMatch
        let full = app.textViews["full-screen-text-editor"].firstMatch
        let preview = app.descendants(matching: .any)["composer-link-preview"].firstMatch

        func stage(_ name: String, into editor: XCUIElement) {
            let domain = "\(name)-\(suffix).local"
            if !app.keyboards.firstMatch.exists { tap(editor) }
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
            let link = "https://\(domain)/Path?ref=original%2Fvalue#section"
            UIPasteboard.general.setItems([["public.utf8-plain-text": link, "public.url": URL(string: link)!]],
                                           options: [.localOnly: true])
            pasteFromMenu121(editor)
            XCTAssertTrue(preview.waitForExistence(timeout: 7))
            let domainLabel = preview.staticTexts[domain].firstMatch
            XCTAssertTrue(domainLabel.waitForExistence(timeout: 7) || preview.label.contains(domain))
        }

        let staleLink = app.buttons["Remove link"].firstMatch
        if staleLink.exists { tap(staleLink) }
        clearComposerFixtureIfNeeded(compact)
        tap(compact)
        compact.typeText(root)
        stage("capture", into: compact)
        capture("121-compact-link")
        openRichComposer121()
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(preview.exists)
        stage("full-entry", into: full)
        capture("121-full-editor-link")
        tap(app.buttons["full-screen-editor-submit"])

        let rootBody = app.staticTexts[root].firstMatch
        scrollToBody(rootBody)
        tap(rootBody)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 7))
        XCTAssertTrue(postedLink121("full-entry-\(suffix).local").waitForExistence(timeout: 7))
        clearComposerFixtureIfNeeded(compact)
        stage("comment", into: compact)
        compact.typeText(comment)
        openRichComposer121()
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(preview.exists)
        stage("full-comment", into: full)
        tap(app.buttons["full-screen-editor-submit"])

        let commentBody = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", comment)).firstMatch
        XCTAssertTrue(commentBody.waitForExistence(timeout: 9))
        XCTAssertTrue(postedLink121("full-comment-\(suffix).local").exists)
        tap(app.buttons["More comment actions"].firstMatch)
        let edit = app.buttons["Edit comment"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(edit)
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        stage("edit-comment", into: full)
        tap(app.buttons["Close editor"])
        tap(app.buttons["More comment actions"].firstMatch)
        XCTAssertTrue(edit.waitForExistence(timeout: 7))
        tap(edit)
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(preview.staticTexts["edit-comment-\(suffix).local"].exists)
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(postedLink121("edit-comment-\(suffix).local").waitForExistence(timeout: 9))

        let entryOrigin = app.coordinate(withNormalizedOffset: .zero)
        entryOrigin.withOffset(CGVector(dx: commentBody.frame.minX + 10, dy: commentBody.frame.minY + 8)).tap()
        XCTAssertTrue(app.staticTexts["No replies yet"].waitForExistence(timeout: 8))
        stage("reply", into: compact)
        compact.typeText(reply)
        openRichComposer121()
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(preview.exists)
        stage("full-reply", into: full)
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(postedLink121("full-reply-\(suffix).local").waitForExistence(timeout: 9))

        let replyBody = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", reply)).firstMatch
        XCTAssertTrue(replyBody.waitForExistence(timeout: 8))
        let replyActions = app.buttons.matching(identifier: "More comment actions").allElementsBoundByIndex
            .last { $0.frame.midY < replyBody.frame.minY && $0.isHittable }
        tap(try XCTUnwrap(replyActions))
        XCTAssertTrue(edit.waitForExistence(timeout: 7))
        tap(edit)
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        stage("edit-reply", into: full)
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(postedLink121("edit-reply-\(suffix).local").waitForExistence(timeout: 9))
    }

    func testClient121ExistingRootMetadataEnrichment() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let compact = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(compact)
        let marker = "Link metadata \(UUID().uuidString.prefix(6))"
        tap(compact)
        compact.typeText(marker + " https://example.com/")
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", marker)).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 12))
        let rich = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Example Domain")).firstMatch
        XCTAssertTrue(rich.waitForExistence(timeout: 25))
        capture("121-existing-root-metadata")
    }

    func testClient121PasteLinkInPostedEntryEdit() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let suffix = UUID().uuidString.prefix(6).lowercased()
        let body = "Edit pasted source \(suffix)"
        let compact = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(compact)
        tap(compact)
        compact.typeText(body)
        tap(app.buttons["Send entry"].firstMatch)
        let row = app.staticTexts[body].firstMatch
        scrollToBody(row)
        tap(try XCTUnwrap(moreAction(above: row)))
        let edit = app.buttons["Edit entry"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 7))
        tap(edit)
        let full = app.textViews["full-screen-text-editor"].firstMatch
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        let domain = "edit-entry-\(suffix).local"
        paste121("https://\(domain)/SomePath#Original", into: full, fromMenu: true)
        let preview = app.descendants(matching: .any)["composer-link-preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 6))
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(postedLink121(domain).waitForExistence(timeout: 12))
        capture("121-posted-entry-edit-link")
    }

    func testClient121PasteFormattedText() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "light")
        let compact = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(compact)
        openRichComposer121()
        let editor = app.textViews["full-screen-text-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))

        let rich = NSMutableAttributedString(
            string: "Rich paste \(UUID().uuidString.prefix(6))",
            attributes: [.font: UIFont.boldSystemFont(ofSize: 17)]
        )
        rich.append(NSAttributedString(
            string: " italic and struck",
            attributes: [.font: UIFont.italicSystemFont(ofSize: 17),
                         .strikethroughStyle: NSUnderlineStyle.single.rawValue]
        ))
        let rtf = try rich.data(from: NSRange(location: 0, length: rich.length),
                                documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
        UIPasteboard.general.setData(rtf, forPasteboardType: "public.rtf")
        tap(editor)
        editor.typeKey("v", modifierFlags: .command)
        allowPaste121()
        waitFor(editor, value: rich.string, timeout: 8)
        capture("121-rich-text-paste")
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(app.staticTexts[rich.string].firstMatch.waitForExistence(timeout: 10))
        capture("121-posted-rich-text")
    }

    func testClient121PasteImagesFilesAndOfflineDraft() throws {
        try launch(as: "avery", gateway: 55570, fixture: "visual-104", appearance: "dark")
        defer {
            try? setVisual103("network/up", port: 55570)
            try? setVisual103("media/normal", port: 55570)
        }
        let title = "Paste media \(UUID().uuidString.prefix(6))"
        let compact = app.textViews["composer-editor"].firstMatch
        let full = app.textViews["full-screen-text-editor"].firstMatch
        let preview = attachmentPreviews
        let first = preview.buttons["composer-remove-photo-1"]
        clearComposerFixtureIfNeeded(compact)
        tap(compact)
        compact.typeText(title)

        let image = UIGraphicsImageRenderer(size: CGSize(width: 220, height: 160)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 220, height: 160))
            UIColor.systemYellow.setFill()
            context.fill(CGRect(x: 24, y: 26, width: 170, height: 110))
        }
        UIPasteboard.general.setItems([["public.png": try XCTUnwrap(image.pngData())]], options: [.localOnly: true])
        XCTAssertTrue(UIPasteboard.general.hasImages)
        pasteFromMenu121(compact)
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        capture("121-pasted-image-compact")

        openRichComposer121()
        XCTAssertTrue(full.waitForExistence(timeout: 8))
        XCTAssertTrue(first.exists)
        tap(first)
        XCTAssertTrue(first.waitForNonExistence(timeout: 5))
        UIPasteboard.general.setItems([[
            "public.png": try XCTUnwrap(image.pngData()),
            "public.url": URL(string: "https://example.local/copied-image")!
        ]], options: [.localOnly: true])
        pasteFromMenu121(full)
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["composer-link-preview"].exists)
        capture("121-pasted-image-full-editor")

        let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 200)).pdfData { context in
            context.beginPage()
            ("QA paste file" as NSString).draw(at: CGPoint(x: 12, y: 12), withAttributes: nil)
        }
        let provider = NSItemProvider()
        provider.suggestedName = "Pasted notes.pdf"
        provider.registerDataRepresentation(forTypeIdentifier: "com.adobe.pdf", visibility: .all) { completion in
            completion(pdf, nil)
            return nil
        }
        UIPasteboard.general.setItemProviders([provider], localOnly: true, expirationDate: nil)
        pasteFromMenu121(full)
        XCTAssertTrue(preview.buttons["Remove Pasted notes.pdf"].waitForExistence(timeout: 10))
        tap(app.buttons["Close editor"])
        XCTAssertTrue(compact.waitForExistence(timeout: 6))
        XCTAssertTrue(first.exists)

        try setVisual103("network/down", port: 55570)
        app.terminate()
        app.launch()
        XCTAssertTrue(compact.waitForExistence(timeout: 12))
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Remove Pasted notes.pdf"].exists)
        XCTAssertEqual(compact.value as? String, title)
        capture("121-paste-draft-offline-relaunch")
        tap(app.buttons["Send entry"].firstMatch)
        let row = app.staticTexts[title].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        try setVisual103("media/fail", port: 55570)
        try setVisual103("network/up", port: 55570)
        let issue = app.buttons["Review sync issue"].firstMatch
        XCTAssertTrue(issue.waitForExistence(timeout: 25))
        capture("121-paste-file-awaiting-retry")
        try setVisual103("media/normal", port: 55570)
        tap(issue)
        let retry = app.buttons["Try again"].firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 6))
        tap(retry)
        app.terminate()
        app.launch()
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        scrollToBody(row)
        let entry = app.staticTexts["Entry"]
        for _ in 0..<8 where !entry.exists {
            tap(row)
            if entry.waitForExistence(timeout: 2) { break }
        }
        XCTAssertTrue(entry.exists)
        XCTAssertTrue(app.buttons["posted-image-0"].waitForExistence(timeout: 10))
        let postedFile = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Pasted notes.pdf")).firstMatch
        XCTAssertTrue(postedFile.waitForExistence(timeout: 6))
        capture("121-posted-paste-retry")
    }

    private func postedLink121(_ domain: String) -> XCUIElement {
        app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", domain)).firstMatch
    }

    private func openRichComposer121() {
        tap(app.buttons["composer-options-toggle"].firstMatch)
        let richText = app.buttons["composer-option-richText"].firstMatch
        XCTAssertTrue(richText.waitForExistence(timeout: 7))
        tap(richText)
    }

    private func paste121(_ text: String, into editor: XCUIElement, fromMenu: Bool) {
        // Copy inside the isolated app. Simulator host clipboard sync can
        // substitute an unrelated test process's pasteboard for keyboard Paste.
        tap(editor)
        let original = editor.value as? String ?? ""
        editor.typeKey("a", modifierFlags: .command)
        editor.typeText(text)
        editor.typeKey("a", modifierFlags: .command)
        editor.typeKey("c", modifierFlags: .command)
        if original.isEmpty { editor.typeKey(.delete, modifierFlags: []) }
        else { editor.typeText(original) }
        if fromMenu { pasteFromMenu121(editor) }
        else { editor.typeKey("v", modifierFlags: .command) }
    }

    private func pasteFromMenu121(_ editor: XCUIElement) {
        // An active insertion point already offers Paste on a second tap.
        // Do not dismiss that menu by following it with a long press.
        let insertion = editor.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.5))
        let menuPaste = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Paste")).firstMatch
        insertion.tap()
        if !menuPaste.waitForExistence(timeout: 2) {
            insertion.tap()
            if !menuPaste.waitForExistence(timeout: 2) { insertion.press(forDuration: 0.85) }
        }
        XCTAssertTrue(menuPaste.waitForExistence(timeout: 6))
        tap(menuPaste)
        allowPaste121()
    }

    private func allowPaste121() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow Paste"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap() }
    }

    func testClient120ColdSheetAndRepeatedPresentation() throws {
        try launch(as: "avery", gateway: 55566, fixture: "invitation-114", appearance: "dark")
        let action = app.buttons.matching(identifier: "ellipsis").firstMatch
        let edit = app.buttons["Edit entry"]
        XCTAssertTrue(action.waitForExistence(timeout: 10))
        tap(action)
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Delete entry"].isHittable)
        capture("120-cold-entry-actions-dark")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        XCTAssertTrue(edit.waitForNonExistence(timeout: 6))

        tap(action)
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(app.buttons["Remind me"].firstMatch)
        let reminder = app.staticTexts["Remind me"]
        XCTAssertTrue(reminder.waitForExistence(timeout: 6))
        XCTAssertFalse(edit.exists)
        dragSheet(distance: 137)
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 6))
        tap(action)
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
    }

    func testClient118AccessibilityLargeBylineAndReminderPresets() throws {
        try launch(as: "avery", gateway: 55554, fixture: "visual-102", appearance: "dark")
        let author = identity("By Avery Calderón Montgomery Rivera")
        XCTAssertTrue(author.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(author.frame.height, 90)
        capture("118-long-byline-se")

        let actions = app.buttons.matching(identifier: "ellipsis").allElementsBoundByIndex
        tap(try XCTUnwrap(actions.first(where: { $0.isHittable })))
        let remind = app.buttons["Remind me"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 8))
        tap(remind)
        let tomorrow = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(tomorrow.frame.height, 70)
        capture("118-reminder-presets-se")
    }

    private func dragSheet(distance: CGFloat) {
        let grabber = app.buttons["sheet-grabber"]
        XCTAssertTrue(grabber.waitForExistence(timeout: 4))
        let x = grabber.frame.midX
        let y = grabber.frame.midY
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let start = origin.withOffset(CGVector(dx: x, dy: y))
        let end = origin.withOffset(CGVector(dx: x, dy: min(y + distance, app.frame.maxY - 4)))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    private func mail() throws -> [[String: Any]] {
        let url = URL(string: "http://127.0.0.1:55543/api/v1/messages?limit=1000")!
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

    private func commentAction(_ label: String? = nil, value: String? = nil) -> XCUIElement {
        var actions = app.descendants(matching: .any).matching(identifier: "entry-comment-action")
        if let label { actions = actions.matching(NSPredicate(format: "label == %@", label)) }
        if let value { actions = actions.matching(NSPredicate(format: "value == %@", value)) }
        return actions.firstMatch
    }

    private func scrollToBody(_ element: XCUIElement, timeout: TimeInterval = 8, scrollWhileOffscreen: Bool = false) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.73))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.46))
        let bounds = app.frame
        let visible = CGRect(x: bounds.minX, y: bounds.minY + 100, width: bounds.width, height: bounds.height - 185)
        if !scrollWhileOffscreen { XCTAssertTrue(element.waitForExistence(timeout: timeout)) }
        for _ in 0..<(scrollWhileOffscreen ? 16 : 10) {
            if element.exists {
                let frame = element.frame
                if visible.contains(CGPoint(x: frame.midX, y: frame.midY)) { return }
            }
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTFail("Body is outside the visible feed or thread: \(element)")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openRichText() {
        let toggle = app.buttons["composer-options-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 6))
        tap(toggle)
        let richText = app.buttons["composer-option-richText"]
        XCTAssertTrue(richText.waitForExistence(timeout: 6), app.debugDescription)
        tap(richText)
        XCTAssertTrue(app.textViews["full-screen-text-editor"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
    }

    private func checkMenu(_ name: String) {
        let wasTyping = app.keyboards.firstMatch.exists
        let toggle = app.buttons["composer-options-toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.label, "Composer options")
        tap(toggle)
        let options = [("richText", "Rich text"), ("files", "Files"), ("photos", "Photos"), ("camera", "Camera")]
        let buttons = options.map { app.buttons["composer-option-\($0.0)"] }
        for (button, option) in zip(buttons, options) {
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            XCTAssertTrue(button.isHittable)
            XCTAssertEqual(button.label, option.1)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44)
        }
        for (above, below) in zip(buttons, buttons.dropFirst()) {
            XCTAssertLessThan(above.frame.midY, below.frame.midY)
            XCTAssertEqual(above.frame.minX, below.frame.minX, accuracy: 1)
        }
        XCTAssertLessThan(buttons.last!.frame.maxY, toggle.frame.minY)
        XCTAssertFalse(app.textViews["full-screen-text-editor"].exists)
        XCTAssertFalse(app.buttons["Add to collection"].exists)
        capture(name)

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.12)).tap()
        XCTAssertTrue(buttons[0].waitForNonExistence(timeout: 5))
        if wasTyping { XCTAssertTrue(app.keyboards.firstMatch.exists) }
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
        let reply = commentAction("Open comment", value: "1 comment")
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
        XCTAssertLessThan(toast.frame.maxY, app.buttons["sheet-grabber"].frame.minY)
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
        tap(commentAction("Open comment", value: "1 comment"))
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
        let count = commentAction("Open entry", value: "2 comments")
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
        XCTAssertTrue(commentAction("Open entry", value: "2 comments").exists)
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
        tap(commentAction("Open comment", value: "1 comment"))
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
            let edit = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Edit current reminder")).firstMatch
            let next = app.buttons["Next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5))
            XCTAssertFalse(edit.exists)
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

    func testClient103InlineCountsReminderAndRapidScroll() throws {
        try launch(as: "avery", gateway: 55556, fixture: "visual-103", appearance: "light")
        let openEntries = app.descendants(matching: .any).matching(identifier: "entry-comment-action")
            .matching(NSPredicate(format: "label == %@", "Open entry"))
        let zero = openEntries.element(boundBy: 0)
        let count = openEntries.element(boundBy: 1)
        XCTAssertTrue(count.waitForExistence(timeout: 10))
        XCTAssertEqual(zero.value as? String ?? "", "")
        let countValue = try XCTUnwrap(count.value as? String)
        XCTAssertTrue(countValue.hasSuffix(" comments"))
        XCTAssertGreaterThan(count.frame.width, zero.frame.width)
        XCTAssertFalse(app.staticTexts[countValue].exists)
        let resurfaces = app.buttons.matching(identifier: "Resurface entry").allElementsBoundByIndex
        let pairedResurface = try XCTUnwrap(resurfaces.first { abs($0.frame.midY - count.frame.midY) < 1 })
        XCTAssertGreaterThan(pairedResurface.frame.minX, count.frame.minX)
        capture("103-inline-counts-light")

        let reminder = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch
        let author = identity("By Avery Calderón Montgomery Rivera")
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        XCTAssertEqual(reminder.frame.minX, author.frame.minX, accuracy: 2)
        XCTAssertGreaterThan(reminder.frame.midY, author.frame.midY)
        let needsAuthorization = reminder.label.contains("Reminders off")
        func assertNoSheetBack() {
            let title = app.staticTexts["Reminder"].firstMatch
            XCTAssertTrue(title.exists)
            let start = title.frame.minY - 44
            let back = app.buttons.matching(NSPredicate(format: "label == %@", "Back"))
            XCTAssertFalse(back.allElementsBoundByIndex.contains { $0.frame.minY >= start && !$0.frame.isEmpty })
        }
        tap(reminder)
        let edit = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Edit current reminder")).firstMatch
        let next = app.buttons["Next"]
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        XCTAssertFalse(edit.exists)
        assertNoSheetBack()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 8))
        tap(reminder)
        XCTAssertTrue(next.waitForExistence(timeout: 6))
        XCTAssertFalse(edit.exists)
        assertNoSheetBack()
        tap(next)
        let set = app.buttons["Set reminder"]
        XCTAssertTrue(set.waitForExistence(timeout: 6))
        assertNoSheetBack()
        capture("103-reminder-sheet-note")
        if needsAuthorization {
            tap(set)
            let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
        }
        XCTAssertTrue(set.waitForNonExistence(timeout: 10))
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        XCTAssertTrue(reminder.label.contains("Tomorrow"))
        capture("103-reminder-text-light")

        tap(reminder)
        XCTAssertTrue(edit.waitForExistence(timeout: 8))
        tap(edit)
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        let title = app.staticTexts["Reminder"].firstMatch
        XCTAssertTrue(title.exists)
        let grab = title.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        let below = grab.withOffset(CGVector(dx: 0, dy: 140))
        grab.press(forDuration: 0.05, thenDragTo: below, withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(next.waitForNonExistence(timeout: 8))
        XCTAssertTrue(reminder.exists)

        let pages = try visual103(port: 55556)["historyPages"] ?? 0
        for _ in 0..<24 {
            if try (visual103(port: 55556)["historyPages"] ?? 0) > pages { break }
            app.swipeUp(velocity: .fast)
        }
        XCTAssertGreaterThan(try visual103(port: 55556)["historyPages"] ?? 0, pages)
        XCTAssertEqual(try visual103(port: 55556)["rowIdentityRequests"], 0)
        capture("103-rapid-scroll")
    }

    func testClient103DarkAvatarNodesAndDeepReplies() throws {
        try setVisual103("avatars/fail", port: 55558)
        defer { try? setVisual103("avatars/normal", port: 55558) }
        try launch(as: "blake", gateway: 55558, fixture: "visual-103")
        let shared = commentAction("Open entry", value: "7 comments")
        XCTAssertTrue(shared.waitForExistence(timeout: 10))
        tap(shared)
        let root = identity("By Avery Calderón Montgomery Rivera, shared by")
        let child = identity("By Blake Woods")
        XCTAssertTrue(root.waitForExistence(timeout: 8))
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        XCTAssertEqual(root.frame.minX, child.frame.minX, accuracy: 1)
        let rootFrame = root.frame
        let childFrame = child.frame
        XCTAssertTrue(commentAction("Add comment", value: "7 comments").exists)
        capture("103-thread-dark-initials")

        try setVisual103("avatars/normal", port: 55558)
        app.terminate()
        app.launch()
        XCTAssertTrue(shared.waitForExistence(timeout: 12))
        tap(shared)
        let nestedLink = commentAction("Open comment", value: "5 comments")
        XCTAssertTrue(nestedLink.waitForExistence(timeout: 8))
        XCTAssertEqual(root.frame.minY, rootFrame.minY, accuracy: 1)
        XCTAssertEqual(child.frame.minY, childFrame.minY, accuracy: 1)
        capture("103-thread-dark-mixed-avatars")
        scrollToBody(app.staticTexts["Avery’s top-level sibling"])
        capture("103-top-level-sibling")
        app.swipeDown()
        scrollToBody(nestedLink)
        tap(nestedLink)

        let second = app.staticTexts["Avery’s nested reply"]
        let first = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Blake’s long comment")).firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 8))
        XCTAssertEqual(second.frame.minX, first.frame.minX, accuracy: 1)
        scrollToBody(second)
        capture("103-nested-rail")
        let nestedSibling = app.staticTexts["Blake’s nested sibling"]
        scrollToBody(nestedSibling)
        XCTAssertEqual(nestedSibling.frame.minX, second.frame.minX, accuracy: 1)
        capture("103-nested-sibling")
        app.swipeDown()

        for (count, title) in [
            ("3 comments", "Blake’s third level reply"),
            ("2 comments", "Avery’s fourth level reply"),
            ("1 comment", "Blake’s fifth level reply")
        ] {
            let action = commentAction("Open comment", value: count)
            scrollToBody(action)
            tap(action)
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 8))
        }
        let fourth = app.staticTexts["Avery’s fourth level reply"]
        let fifth = app.staticTexts["Blake’s fifth level reply"]
        scrollToBody(fifth)
        XCTAssertEqual(fifth.frame.minX, fourth.frame.minX, accuracy: 1)
        capture("103-deep-rail")
    }

    func testClient103SharedCommentOfflineRelaunch() throws {
        defer {
            try? setVisual103("network/up", port: 55558)
            try? setVisual103("checklists/normal", port: 55558)
        }
        try launch(as: "blake", gateway: 55558, fixture: "visual-103")
        let shared = app.staticTexts["Build 103 shared checklist"]
        XCTAssertTrue(shared.waitForExistence(timeout: 10))
        tap(shared)
        let composer = commentAction("Add comment")
        XCTAssertTrue(composer.waitForExistence(timeout: 10))

        let water = app.buttons["Water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        let child = identity("By Blake Woods")
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        let before = try visual103(port: 55558)
        let oldY = child.frame.midY
        let oldCount = composer.value as? String
        let newCheck = (water.value as? String) == "Checked" ? "Unchecked" : "Checked"
        try setVisual103("checklists/delay", port: 55558)
        tap(water)
        waitFor(water, value: newCheck)
        XCTAssertEqual(try visual103(port: 55558)["checklistReceipts"], before["checklistReceipts"])
        XCTAssertEqual(composer.value as? String, oldCount)
        XCTAssertEqual(child.frame.midY, oldY, accuracy: 1)
        let receipt = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? self.visual103(port: 55558)["checklistReceipts"]) != before["checklistReceipts"]
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [receipt], timeout: 10), .completed)
        XCTAssertEqual(try visual103(port: 55558)["entryReads"], before["entryReads"])
        XCTAssertEqual(child.frame.midY, oldY, accuracy: 1)
        try setVisual103("checklists/normal", port: 55558)
        capture("103-checklist-with-stable-rail")

        try setVisual103("network/down", port: 55558)
        tap(composer)
        let editor = app.textViews.firstMatch
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        let content = "A saved comment " + UUID().uuidString.prefix(6)
        editor.typeText(String(content))
        tap(app.buttons["Send comment"])

        let draft = app.staticTexts[String(content)]
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.31))
            let finish = app.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.89))
            start.press(forDuration: 0.05, thenDragTo: finish, withVelocity: .slow, thenHoldForDuration: 0.1)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 6))
        }
        scrollToBody(draft)
        XCTAssertTrue(app.staticTexts["Saved on this device"].waitForExistence(timeout: 12))
        let leading = draft.frame.minX
        capture("103-offline-comment-node")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Build 103 initials post"].waitForExistence(timeout: 12))
        XCTAssertFalse(shared.exists)
        try setVisual103("network/up", port: 55558)
        XCTAssertTrue(shared.waitForExistence(timeout: 25))
        tap(shared)
        scrollToBody(draft, timeout: 18)
        XCTAssertEqual(draft.frame.minX, leading, accuracy: 1)
        XCTAssertTrue(app.staticTexts["Saved on this device"].waitForNonExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts.matching(identifier: String(content)).count, 1)
        capture("103-confirmed-comment-node")
    }

    func testClient103NarrowMediaAndReminder() throws {
        try launch(as: "avery", gateway: 55556, fixture: "visual-103", appearance: "light")
        XCTAssertTrue(identity("By Avery Calderón Montgomery Rivera").waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch.waitForExistence(timeout: 8))
        capture("103-narrow-large-reminder")
        let media = app.staticTexts["Build 103 media context"]
        scrollToBody(media)
        tap(media)
        XCTAssertTrue(commentAction("Add comment", value: "1 comment").waitForExistence(timeout: 8))
        capture("103-narrow-large-media")
        scrollToBody(app.staticTexts["A reply to the private photo"])
        capture("103-narrow-large-child")
    }

    private func clearComposerFixtureIfNeeded(_ draft: XCUIElement) {
        guard let existing = draft.value as? String, !existing.isEmpty else { return }
        tap(draft)
        draft.typeKey("a", modifierFlags: .command)
        draft.typeText(XCUIKeyboardKey.delete.rawValue)
        // Let the next launch take the compact idle path.
        app.terminate()
        app.launch()
    }

    func testClient108ComposerKeepsKeyboardAndRestoresDraft() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        let draft = app.textViews["composer-editor"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        let expand = app.buttons["Expand composer"]
        let close = app.buttons["Close editor"]
        let keyboard = app.keyboards.firstMatch
        clearComposerFixtureIfNeeded(draft)
        XCTAssertFalse(expand.exists)
        XCTAssertFalse(app.buttons["Collection"].exists)
        tap(draft)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        let title = "Pack water " + UUID().uuidString.prefix(5)
        draft.typeText(String(title))
        XCTAssertTrue(app.buttons["Send entry"].waitForExistence(timeout: 6))
        XCTAssertFalse(expand.exists)
        XCTAssertFalse(app.buttons["Checklist"].exists)
        capture("108-compact")
        openRichText()
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Collection"].exists)
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(editor.value as? String, String(title))
        let bullets = app.buttons["Bullets"]
        tap(bullets)
        XCTAssertTrue(bullets.isSelected)
        tap(bullets)
        XCTAssertFalse(bullets.isSelected)
        tap(app.buttons["Numbers"])
        XCTAssertTrue(app.buttons["Numbers"].isSelected)
        tap(app.buttons["Checklist"])
        XCTAssertTrue(app.buttons["Checklist"].isSelected)
        let frame = editor.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.minX + 10, dy: frame.minY + 26)).tap()
        editor.typeText(" today\nBring a map")
        XCTAssertEqual(editor.value as? String, String(title) + " today\nBring a map")
        editor.typeText("\n\nTrail notes")
        XCTAssertFalse(app.buttons["Checklist"].isSelected)
        capture("108-full-screen-checklist")
        tap(close)
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Collection"].exists)
        XCTAssertFalse(app.buttons["Checklist"].exists)
        XCTAssertTrue(keyboard.exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(draft.waitForExistence(timeout: 12))
        XCTAssertTrue((draft.value as? String)?.contains("Bring a map") == true)
        tap(app.buttons["Send entry"].firstMatch)
        let checked = app.buttons[String(title) + " today"].firstMatch
        XCTAssertTrue(checked.waitForExistence(timeout: 12))
        XCTAssertEqual(checked.value as? String, "Checked")
        XCTAssertEqual(app.buttons["Bring a map"].firstMatch.value as? String, "Unchecked")
        capture("108-posted-checklist")
    }

    func testClient108NarrowSelection() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        clearComposerFixtureIfNeeded(draft)
        XCTAssertFalse(app.buttons["Collection"].exists)
        capture("108-narrow-idle")
        tap(draft)
        draft.typeText("Sunflower")
        draft.typeKey("a", modifierFlags: .command)
        openRichText()
        XCTAssertTrue(app.buttons["Close editor"].waitForExistence(timeout: 5))
        XCTAssertTrue(editor.exists)
        let bold = app.buttons["Bold"]
        let italic = app.buttons["Italic"]
        XCTAssertTrue(bold.isEnabled)
        XCTAssertTrue(italic.isEnabled)
        tap(bold)
        XCTAssertTrue(bold.isSelected)
        tap(italic)
        XCTAssertTrue(italic.isSelected)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["Collection"].exists)
        capture("108-narrow-formatted-selection")
        let rail = app.descendants(matching: .any)["composer-formatting-bar"].firstMatch
        XCTAssertTrue(rail.exists)
        rail.swipeLeft()
        XCTAssertTrue(rail.frame.intersects(app.buttons["Outdent"].frame))
        XCTAssertFalse(app.buttons["More formatting"].exists)
        capture("108-narrow-formatting-scroll")
        tap(app.buttons["Close editor"])
        XCTAssertTrue(app.buttons["Close editor"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        XCTAssertFalse(app.buttons["Bold"].exists)
        draft.typeText("Replaced selection")
        XCTAssertEqual(draft.value as? String, "Replaced selection")
        capture("108-narrow-returned")
        clearComposerFixtureIfNeeded(draft)
    }

    func testClient108OfflineRichPostAndDisclosure() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104", appearance: "light")
        defer { try? setVisual103("network/up", port: 55560) }
        let draft = app.textViews["composer-editor"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        let title = "Offline list " + UUID().uuidString.prefix(5)
        draft.typeText(String(title))
        openRichText()
        XCTAssertTrue(app.buttons["Close editor"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        let checklist = app.buttons["Checklist"]
        XCTAssertTrue(checklist.waitForExistence(timeout: 6))
        tap(checklist)
        XCTAssertTrue(checklist.isSelected)
        var additionalItems = ""
        for index in 2...11 { additionalItems += "\nItem \(index)" }
        editor.typeText(additionalItems)
        try setVisual103("network/down", port: 55560)
        tap(app.buttons["full-screen-editor-submit"])
        XCTAssertTrue(app.buttons[String(title)].firstMatch.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[String(title)].firstMatch.waitForExistence(timeout: 12))
        let disclosure = app.buttons["Show more"].firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Expand entry text"].exists)
        scrollToBody(disclosure)
        tap(disclosure)
        XCTAssertTrue(app.buttons["collapse-expanded-entry"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Item 11"].firstMatch.exists)
        capture("108-offline-post")
        try setVisual103("network/up", port: 55560)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons[String(title)].firstMatch.waitForExistence(timeout: 12))
    }

    func testClient108EditAndReplyReuseEditor() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        let draft = app.textViews["composer-editor"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        clearComposerFixtureIfNeeded(draft)
        let title = "Editor fixture " + UUID().uuidString.prefix(5)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let row = app.staticTexts[String(title)].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        tap(row)
        if !app.staticTexts["Entry"].waitForExistence(timeout: 3) {
            let action = app.buttons.matching(identifier: "entry-comment-action")
                .allElementsBoundByIndex.filter(\.isHittable).min { lhs, rhs in
                    abs(lhs.frame.minY - row.frame.maxY) < abs(rhs.frame.minY - row.frame.maxY)
                }
            tap(try XCTUnwrap(action))
        }
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 6), app.debugDescription)
        XCTAssertTrue(app.staticTexts[String(title)].exists)
        let comment = app.textViews["composer-editor"].firstMatch
        XCTAssertTrue(comment.waitForExistence(timeout: 6), app.debugDescription)
        tap(comment)
        XCTAssertFalse(app.buttons["Send comment"].exists)
        comment.typeText("Reply fixture")
        comment.typeKey("a", modifierFlags: .command)
        openRichText()
        XCTAssertTrue(app.staticTexts["New comment"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["Checklist"].exists)
        let bold = app.buttons["Bold"]
        XCTAssertTrue(bold.isEnabled)
        tap(bold)
        XCTAssertTrue(bold.isSelected)
        XCTAssertFalse(app.buttons["Collection"].exists)
        tap(app.buttons["full-screen-attachments-toggle"])
        XCTAssertTrue(app.buttons["composer-option-files"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["composer-option-camera"].exists)
        XCTAssertFalse(app.buttons["composer-option-richText"].exists)
        XCTAssertFalse(app.buttons["Add to collection"].exists)
        capture("108-reply-attachments")
        selectComposerPhoto()
        let removePhoto = app.buttons["Remove photo"].firstMatch
        XCTAssertTrue(removePhoto.waitForExistence(timeout: 10))
        capture("108-comment-photo-preview")
        tap(removePhoto)
        XCTAssertTrue(removePhoto.waitForNonExistence(timeout: 6))
        tap(app.buttons["full-screen-editor-submit"])
        let posted = app.staticTexts["Reply fixture"].firstMatch
        XCTAssertTrue(posted.waitForExistence(timeout: 10))
        tap(posted)
        let more = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "more")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 6))
        tap(more)
        let edit = app.buttons["Edit comment"].firstMatch
        let save = app.buttons["full-screen-editor-submit"]
        func openEdit() {
            XCTAssertTrue(edit.waitForExistence(timeout: 6))
            tap(edit)
            XCTAssertTrue(save.waitForExistence(timeout: 6))
            XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6), app.debugDescription)
            XCTAssertEqual(editor.value as? String, "Reply fixture")
        }
        openEdit()
        XCTAssertFalse(app.buttons["Collection"].exists)
        editor.typeText(" discarded")
        tap(app.buttons["Close editor"])
        XCTAssertTrue(app.staticTexts["Reply fixture"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["Reply fixture discarded"].exists)
        tap(more)
        openEdit()
        editor.typeText(" revised")
        capture("108-edit-existing-reply")
        tap(save)
        XCTAssertTrue(app.staticTexts["Reply fixture revised"].firstMatch.waitForExistence(timeout: 12))
        openRichText()
        XCTAssertTrue(app.staticTexts["Reply"].exists)
        tap(app.buttons["Close editor"])
    }

    private func selectComposerPhoto(count: Int = 1) {
        let photos = app.buttons["composer-option-photos"]
        XCTAssertTrue(photos.waitForExistence(timeout: 6))
        tap(photos)
        let picker = app.navigationBars["Photos"]
        XCTAssertTrue(picker.waitForExistence(timeout: 6), app.debugDescription)
        let privacyNotice = app.buttons["Close"].firstMatch
        if privacyNotice.exists { tap(privacyNotice) }
        let photosGrid = app.scrollViews["photosView_content_scroll_view"].firstMatch
        let pickerImages = photosGrid.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH[c] 'Photo,' OR label BEGINSWITH[c] 'Image,'"))
        if pickerImages.firstMatch.waitForExistence(timeout: 5) {
            let viewport = photosGrid.frame.intersection(app.frame)
            let frames = pickerImages.allElementsBoundByIndex.map(\.frame)
            var positions: [CGPoint] = []
            for frame in frames where !frame.isEmpty {
                let center = CGPoint(x: frame.midX, y: frame.midY)
                if viewport.contains(center), !positions.contains(center) { positions.append(center) }
            }
            XCTAssertGreaterThanOrEqual(positions.count, count, photosGrid.debugDescription)
            for position in positions.prefix(count) {
                app.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: position.x, dy: position.y)).tap()
            }
        } else {
            XCTAssertEqual(count, 1)
            photosGrid.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.29)).tap()
        }
        let add = picker.buttons["Add"].exists
            ? picker.buttons["Add"] : app.buttons.matching(identifier: "Add").allElementsBoundByIndex.last ?? app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 6), app.debugDescription)
        tap(add)
    }

    func testClient108PhotoDraftAndFilesPicker() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let send = app.buttons["Send entry"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        clearComposerFixtureIfNeeded(draft)
        XCTAssertFalse(send.exists)
        tap(draft)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        tap(plus)
        let files = app.buttons["composer-option-files"]
        XCTAssertTrue(files.waitForExistence(timeout: 6))
        tap(files)
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 6))
        capture("108-native-files-picker")
        tap(cancel)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        XCTAssertFalse(editor.exists)
        XCTAssertTrue(plus.waitForExistence(timeout: 6))
        tap(plus)
        selectComposerPhoto()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertTrue(send.isEnabled)
        XCTAssertFalse(editor.exists)
        capture("108-compact-attachment-only")
        app.terminate()
        app.launch()
        XCTAssertTrue(send.waitForExistence(timeout: 12))
        XCTAssertTrue(send.isEnabled)
        openRichText()
        let remove = app.buttons["Remove photo"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        capture("108-restored-photo-preview")
        tap(remove)
        XCTAssertTrue(remove.waitForNonExistence(timeout: 6))
        XCTAssertFalse(app.buttons["full-screen-editor-submit"].isEnabled)
        tap(app.buttons["Close editor"])
        XCTAssertFalse(send.exists)
    }

    func testClient108CameraUsesTheCompactAttachmentRoute() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        tap(app.buttons["composer-options-toggle"].firstMatch)
        let camera = app.buttons["composer-option-camera"]
        XCTAssertTrue(camera.waitForExistence(timeout: 6))
        tap(camera)
        let notice = app.alerts["Attachments"]
        let dismiss = app.buttons["DismissImagePickerButton"].firstMatch
        // Simulator runtimes can expose Apple's camera picker without a
        // physical source. Exercise dismissal, or the fallback if unavailable.
        if dismiss.waitForExistence(timeout: 6) {
            XCTAssertTrue(app.buttons["Take Picture"].exists)
            XCTAssertFalse(app.textViews["full-screen-text-editor"].exists)
            capture("108-native-camera")
            tap(dismiss)
            XCTAssertTrue(dismiss.waitForNonExistence(timeout: 6))
        } else {
            XCTAssertTrue(notice.exists, app.debugDescription)
            XCTAssertTrue(notice.staticTexts["Camera is unavailable on this device."].exists)
            capture("108-camera-unavailable")
            tap(notice.buttons["OK"])
        }
        XCTAssertTrue(app.textViews["composer-editor"].firstMatch.exists)
    }

    func testClient108CompactGrowthAndSendVisibility() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104", appearance: "dark")
        let draft = app.textViews["composer-editor"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let mic = app.buttons["Start dictation"]
        let send = app.buttons["Send entry"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        XCTAssertEqual(draft.label, "Make an entry")
        XCTAssertTrue(plus.exists)
        XCTAssertTrue(mic.exists)
        XCTAssertFalse(send.exists)
        XCTAssertFalse(app.buttons["Expand composer"].exists)
        capture("108-empty-compact")

        tap(draft)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        draft.typeKey("a", modifierFlags: .command)
        XCTAssertFalse(send.exists)
        XCTAssertEqual(draft.value as? String ?? "", "")
        capture("108-focused-empty-compact")

        draft.typeText("A")
        XCTAssertTrue(send.waitForExistence(timeout: 6))
        XCTAssertTrue(send.isEnabled)
        XCTAssertLessThan(mic.frame.maxX, send.frame.midX)
        let oneLine = draft.frame
        let plusY = plus.frame.midY
        let micY = mic.frame.midY
        let sendY = send.frame.midY
        draft.typeText(" sentence that wraps naturally when the writer needs more than one line.")
        XCTAssertGreaterThan(draft.frame.height, oneLine.height + 10)
        XCTAssertLessThan(draft.frame.minY, oneLine.minY)
        XCTAssertEqual(plus.frame.midY, plusY, accuracy: 2)
        XCTAssertEqual(mic.frame.midY, micY, accuracy: 2)
        XCTAssertEqual(send.frame.midY, sendY, accuracy: 2)
        capture("108-wrapped-compact")

        let lines = (1...15).map { "\nLine \($0)" }.joined()
        draft.typeText(lines)
        let longDraft = try XCTUnwrap(draft.value as? String)
        XCTAssertTrue(longDraft.hasSuffix("Line 15"))
        draft.typeKey("a", modifierFlags: .command)
        draft.typeKey("c", modifierFlags: .command)
        draft.typeKey(.rightArrow, modifierFlags: [])
        draft.typeKey("v", modifierFlags: .command)
        let pasted = try XCTUnwrap(draft.value as? String)
        XCTAssertTrue(pasted.hasPrefix(longDraft))
        // UIKit may insert a spacer between the two words on a smart paste.
        XCTAssertEqual(pasted.dropFirst(longDraft.count).trimmingCharacters(in: .whitespaces), longDraft)
        let terminal = draft.frame.height
        draft.typeText("\nA final line after scrolling")
        XCTAssertEqual(draft.frame.height, terminal, accuracy: 2)
        XCTAssertEqual(plus.frame.midY, plusY, accuracy: 2)
        XCTAssertEqual(mic.frame.midY, micY, accuracy: 2)
        XCTAssertEqual(send.frame.midY, sendY, accuracy: 2)
        draft.swipeDown()
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        capture("108-compact-scrolled-at-cap")
        checkMenu("108-options-at-terminal-height")

        draft.typeKey("a", modifierFlags: .command)
        XCTAssertTrue(send.exists)
        draft.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(send.waitForNonExistence(timeout: 6))
        XCTAssertTrue(plus.exists)
        XCTAssertTrue(mic.exists)
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        capture("108-compact-after-deleting-text")
    }

    private var optionsPanel: XCUIElement {
        app.descendants(matching: .any)["composer-options-panel"].firstMatch
    }

    private func compactCapsuleFrame() -> CGRect {
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let draft = app.textViews["composer-editor"].firstMatch
        let mic = app.buttons["Start dictation"]
        let send = app.buttons["Send entry"].firstMatch
        // The accessibility group's frame includes the safe-area and outer
        // padding. Measure the visible capsule from its row and 2pt inset.
        return plus.frame.union(draft.frame).union(send.exists ? send.frame : mic.frame)
            .insetBy(dx: -2, dy: -2)
    }

    private func assertMenuAnchored(to anchorFrame: CGRect) {
        let panel = optionsPanel
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let aligned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(anchorFrame.minY - panel.frame.maxY - 12) <= 2
        }, object: panel)
        XCTAssertEqual(XCTWaiter.wait(for: [aligned], timeout: 5), .completed)
        XCTAssertEqual(anchorFrame.minY - panel.frame.maxY, 12, accuracy: 2)
        XCTAssertEqual(panel.frame.minX, anchorFrame.minX, accuracy: 1)
        XCTAssertEqual(panel.frame.width, anchorFrame.width, accuracy: 1)
    }

    func testClient109CompactMenuAnchor() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104", appearance: "dark")
        let draft = app.textViews["composer-editor"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let keyboard = app.keyboards.firstMatch
        let send = app.buttons["Send entry"].firstMatch
        clearComposerFixtureIfNeeded(draft)

        func check(_ screenshot: String, keyboardVisible: Bool) {
            let anchor = compactCapsuleFrame()
            XCTAssertFalse(anchor.isEmpty)
            tap(plus)
            assertMenuAnchored(to: anchor)
            let buttons = optionsPanel.buttons
            XCTAssertEqual(buttons.allElementsBoundByIndex.map(\.label), ["Rich text", "Files", "Photos", "Camera"])
            XCTAssertTrue(buttons.allElementsBoundByIndex.allSatisfy { $0.isHittable && $0.frame.height >= 44 })
            XCTAssertFalse(app.textViews["full-screen-text-editor"].exists)
            capture(screenshot)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.10)).tap()
            XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 5))
            XCTAssertEqual(keyboard.exists, keyboardVisible)
        }

        XCTAssertFalse(keyboard.exists)
        XCTAssertFalse(send.exists)
        check("109-compact-idle", keyboardVisible: false)
        let portraitFrame = app.frame
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        // Kebab's iPhone interface stays portrait when the device rotates.
        check("109-compact-device-rotated", keyboardVisible: false)
        XCTAssertEqual(app.frame, portraitFrame)
        XCUIDevice.shared.orientation = .portrait
        tap(draft)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        XCTAssertFalse(send.exists)
        check("109-compact-focused-empty", keyboardVisible: true)
        draft.typeText("One line")
        let singleLine = compactCapsuleFrame()
        check("109-compact-one-line", keyboardVisible: true)
        draft.typeText("\nTwo lines\nThree lines\nFour lines\nFive lines\nSix lines\nSeven lines")
        XCTAssertLessThan(compactCapsuleFrame().minY, singleLine.minY - 20)
        check("109-compact-at-cap", keyboardVisible: true)

        let anchor = compactCapsuleFrame()
        tap(plus)
        assertMenuAnchored(to: anchor)
        tap(optionsPanel.buttons["composer-option-files"])
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 6))
        tap(cancel)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 6))
        XCTAssertTrue((draft.value as? String)?.hasSuffix("Seven lines") == true)
        check("109-compact-after-keyboard-return", keyboardVisible: true)
        clearComposerFixtureIfNeeded(draft)
    }

    func testClient109AttachmentLimitKeepsDraftAndAnchor() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        draft.typeText("Photo limit fixture")
        openRichText()

        let rail = app.descendants(matching: .any)["composer-formatting-bar"].firstMatch
        let plus = rail.buttons["full-screen-attachments-toggle"]
        let previews = app.buttons.matching(identifier: "Remove photo")
        let keyboard = app.keyboards.firstMatch
        for count in 1...4 {
            tap(plus)
            selectComposerPhoto()
            let staged = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in previews.count == count }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [staged], timeout: 8), .completed)
            XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        }
        let previewRow = app.scrollViews["composer-attachment-previews"].firstMatch
        let lastPhoto = previewRow.buttons["composer-remove-photo-4"]
        XCTAssertGreaterThan(lastPhoto.frame.maxX, previewRow.frame.maxX)
        previewRow.swipeLeft()
        XCTAssertLessThanOrEqual(lastPhoto.frame.maxX, previewRow.frame.maxX + 1)
        XCTAssertTrue(keyboard.exists)
        capture("110-narrow-preview-scroll")
        tap(plus)
        selectComposerPhoto()
        let notice = app.staticTexts["You can attach up to four photos."]
        XCTAssertTrue(notice.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(notice.frame.height, 52, "The attachment notice wraps at the SE accessibility size.")
        XCTAssertEqual(previews.count, 4)
        XCTAssertEqual(app.textViews["full-screen-text-editor"].value as? String, "Photo limit fixture")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        let railFrame = rail.frame
        tap(plus)
        assertMenuAnchored(to: railFrame)
        capture("109-editor-menu-with-attachment-limit")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.25)).tap()
        XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 5))
        previewRow.swipeRight()
        for _ in 1...4 { tap(previews.firstMatch) }
        tap(app.buttons["Close editor"])
        clearComposerFixtureIfNeeded(draft)
    }

    func testClient109NarrowMenuScroll() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        draft.typeText((1...10).map { "Line \($0)" }.joined(separator: "\n"))
        let anchor = compactCapsuleFrame()
        tap(app.buttons["composer-options-toggle"].firstMatch)
        assertMenuAnchored(to: anchor)
        let scroll = app.scrollViews["composer-options-panel"].firstMatch
        let rich = optionsPanel.buttons["composer-option-richText"]
        let camera = optionsPanel.buttons["composer-option-camera"]
        XCTAssertTrue(scroll.exists, "The narrow accessibility viewport needs a scrollable menu.")
        XCTAssertTrue(rich.isHittable)
        capture("109-narrow-menu-top")
        scroll.swipeUp()
        XCTAssertTrue(camera.isHittable)
        assertMenuAnchored(to: anchor)
        capture("109-narrow-menu-scrolled")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.25)).tap()
        XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.exists)
        clearComposerFixtureIfNeeded(draft)
    }

    func testClient109ToolbarAndPickerRoundTrip() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104", appearance: "dark")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let hasRestoredAttachment = app.buttons["Send entry"].firstMatch.exists
        tap(draft)
        draft.typeText("Field notes")
        openRichText()

        let keyboard = app.keyboards.firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        let preview = app.buttons["Remove photo"].firstMatch
        if hasRestoredAttachment {
            XCTAssertTrue(preview.waitForExistence(timeout: 6))
            tap(preview)
            XCTAssertTrue(preview.waitForNonExistence(timeout: 6))
        }
        let rail = app.descendants(matching: .any)["composer-formatting-bar"].firstMatch
        let plus = rail.buttons["full-screen-attachments-toggle"]
        let checklist = rail.buttons["Checklist"]
        XCTAssertTrue(plus.exists)
        XCTAssertEqual(plus.label, "Attachments")
        XCTAssertEqual(plus.value as? String, "Collapsed")
        XCTAssertEqual(app.buttons.matching(identifier: "full-screen-attachments-toggle").count, 1)
        XCTAssertTrue(rail.frame.contains(plus.frame))
        XCTAssertGreaterThanOrEqual(plus.frame.width, 44)
        XCTAssertGreaterThanOrEqual(plus.frame.height, 44)
        XCTAssertEqual(plus.frame.midY, checklist.frame.midY, accuracy: 1)
        XCTAssertLessThan(plus.frame.midX, checklist.frame.midX)
        XCTAssertFalse(app.buttons["Expand composer"].exists)
        XCTAssertFalse(app.buttons["More formatting"].exists)
        tap(checklist)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in checklist.isSelected }, object: checklist)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed)
        capture("109-editor-glass-toolbar")
        let leading = plus.frame.minX - rail.frame.minX
        rail.scrollViews.firstMatch.swipeLeft()
        XCTAssertEqual(plus.frame.minX - rail.frame.minX, leading, accuracy: 1)
        XCTAssertEqual(plus.frame.midY, rail.frame.midY, accuracy: 1)
        XCTAssertTrue(plus.isHittable)
        XCTAssertTrue(rail.frame.intersects(rail.buttons["Outdent"].frame))
        capture("109-editor-scrolled-toolbar")

        let railFrame = rail.frame
        tap(plus)
        assertMenuAnchored(to: railFrame)
        XCTAssertEqual(optionsPanel.buttons.allElementsBoundByIndex.map(\.label), ["Files", "Photos", "Camera"])
        XCTAssertTrue(keyboard.exists)
        capture("109-editor-attachment-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.12, dy: 0.22)).tap()
        XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 5))

        editor.typeKey("a", modifierFlags: .command)
        // The simulator can switch its software keyboard during a hardware
        // shortcut. Let the rail and menu finish following the keyboard.
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        let selectedRailFrame = rail.frame
        tap(plus)
        assertMenuAnchored(to: selectedRailFrame)
        tap(optionsPanel.buttons["composer-option-files"])
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 6))
        tap(cancel)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        XCTAssertEqual(editor.value as? String, "Field notes")

        tap(plus)
        let camera = optionsPanel.buttons["composer-option-camera"]
        XCTAssertTrue(camera.waitForExistence(timeout: 6))
        tap(camera)
        let dismissCamera = app.buttons["DismissImagePickerButton"].firstMatch
        if dismissCamera.waitForExistence(timeout: 6) {
            tap(dismissCamera)
            XCTAssertTrue(dismissCamera.waitForNonExistence(timeout: 6))
        } else {
            XCTAssertTrue(app.staticTexts["Camera is unavailable on this device."].exists)
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))

        tap(plus)
        selectComposerPhoto()
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        // XCTest sends a separate native edit for each typed character.
        editor.typeText("X")
        XCTAssertEqual(editor.value as? String, "X")
        editor.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "Field notes")
        rail.scrollViews.firstMatch.swipeRight()
        XCTAssertTrue(checklist.isSelected)
        XCTAssertTrue(preview.exists)
        capture("109-editor-after-pickers")
        editor.typeKey("z", modifierFlags: .command)
        XCTAssertEqual(editor.value as? String, "Field notes")
        XCTAssertFalse(checklist.isSelected, "Undo history should include the formatting applied before opening the pickers.")
        tap(preview)
        tap(app.buttons["Close editor"])
        XCTAssertTrue(draft.waitForExistence(timeout: 6))
        clearComposerFixtureIfNeeded(draft)
    }

    private var attachmentPreviews: XCUIElement {
        app.scrollViews["composer-attachment-previews"].firstMatch
    }

    private func assertPhotoPreviews(_ count: Int) {
        XCTAssertTrue(attachmentPreviews.waitForExistence(timeout: 8))
        let photoButtons = attachmentPreviews.buttons.matching(NSPredicate(format: "label == %@", "Remove photo"))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in photoButtons.count == count }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed)
        XCTAssertEqual(photoButtons.count, count)
        XCTAssertGreaterThanOrEqual(photoButtons.firstMatch.frame.width, 44)
        XCTAssertGreaterThanOrEqual(photoButtons.firstMatch.frame.height, 44)
        XCTAssertTrue(attachmentPreviews.descendants(matching: .any)["Selected photo 1"].firstMatch.exists)
    }

    private func assertTile(_ tile: XCUIElement, alignedTo body: XCUIElement, below lastLine: XCUIElement? = nil) {
        let bodyFrame = (lastLine ?? body).frame
        let tileFrame = tile.frame
        // A collapsed rich body can end in its disclosure control.
        let disclosures = app.buttons.matching(NSPredicate(format: "label IN %@", ["Show more", "Show less"]))
        let bodyBottom = disclosures.allElementsBoundByIndex.map(\.frame).reduce(bodyFrame.maxY) { bottom, frame in
            guard frame.minY >= bodyFrame.maxY - 1, frame.maxY <= tileFrame.minY else { return bottom }
            return max(bottom, frame.maxY)
        }
        XCTAssertEqual(tileFrame.minX, body.frame.minX, accuracy: 1)
        XCTAssertEqual(tileFrame.minY - bodyBottom, 8, accuracy: 1)
        XCTAssertEqual(tileFrame.width, 221, accuracy: 1)
        XCTAssertEqual(tileFrame.height, 175, accuracy: 1)
    }

    private func assertSinglePhoto(alignedTo body: XCUIElement, below lastLine: XCUIElement? = nil,
                                   screenshot: String) throws -> XCUIElement {
        let tiles = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label == %@",
                                                      "posted-image-0", "Photo 1 of 1"))
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 12))
        let bottom = (lastLine ?? body).frame.maxY
        let tile = try XCTUnwrap(tiles.allElementsBoundByIndex.min {
            abs($0.frame.minY - bottom) < abs($1.frame.minY - bottom)
        })
        assertTile(tile, alignedTo: body, below: lastLine)
        XCTAssertFalse(app.scrollViews.matching(identifier: "posted-image-gallery")
            .containing(.button, identifier: "Photo 1 of 1").firstMatch.exists)
        capture(screenshot)
        return tile
    }

    private func moreAction(above body: XCUIElement) -> XCUIElement? {
        let bodyTop = body.frame.minY
        return app.buttons.matching(NSPredicate(format: "label IN %@", ["ellipsis", "More comment actions"]))
            .allElementsBoundByIndex.filter { !$0.frame.isEmpty && $0.frame.midY < bodyTop }
            .max { $0.frame.midY < $1.frame.midY }
    }

    private func assertScrollingGallery(alignedTo body: XCUIElement, below lastLine: XCUIElement? = nil,
                                        count: Int, screenshot: String) throws -> XCUIElement {
        let galleries = app.scrollViews.matching(identifier: "posted-image-gallery")
            .containing(.button, identifier: "Photo 1 of \(count)")
        XCTAssertTrue(galleries.firstMatch.waitForExistence(timeout: 12))
        let bottom = (lastLine ?? body).frame.maxY
        let gallery = try XCTUnwrap(galleries.allElementsBoundByIndex.min {
            abs($0.frame.minY - bottom) < abs($1.frame.minY - bottom)
        })
        let visibleBottom = app.frame.maxY - 86
        for _ in 0..<3 where gallery.frame.maxY > visibleBottom + 1 {
            let travel = min(gallery.frame.maxY - visibleBottom + 8, 160)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.78))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -travel)),
                        withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        let first = gallery.buttons["posted-image-0"]
        let last = gallery.buttons["posted-image-\(count - 1)"]
        XCTAssertEqual(gallery.frame.minX, app.frame.minX, accuracy: 1)
        XCTAssertEqual(gallery.frame.maxX, app.frame.maxX, accuracy: 1)
        assertTile(first, alignedTo: body, below: lastLine)
        XCTAssertEqual(first.label, "Photo 1 of \(count)")
        capture(screenshot + "-initial")

        let gutter = first.frame.minX - gallery.frame.minX
        let start = gallery.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.4))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: -gutter - 24, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.25)
        XCTAssertLessThanOrEqual(first.frame.minX, app.frame.minX + 2)
        XCTAssertGreaterThan(first.frame.maxX, app.frame.minX + 44)
        capture(screenshot + "-leading")
        // The outer dot's ink ends 6 pt past the glyph center, inside the
        // expanded hit region. Measure the owning row's actual action frame.
        let action = try XCTUnwrap(moreAction(above: body))
        let opticalEdge = action.frame.midX + 6
        XCTAssertEqual(app.frame.maxX - opticalEdge, 22, accuracy: 2)
        gallery.swipeLeft()
        for _ in 0..<2 where last.frame.maxX > opticalEdge + 2 { gallery.swipeLeft() }
        XCTAssertEqual(last.frame.maxX, opticalEdge, accuracy: 2)
        XCTAssertGreaterThan(app.frame.maxX - last.frame.maxX, 0)
        capture(screenshot + "-trailing")
        return gallery
    }

    func testClient110CompactPhotoRemovalAndHandoff() throws {
        try launch(as: "blake", gateway: 55560, fixture: "visual-104", appearance: "dark")
        let draft = app.textViews["composer-editor"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let mic = app.buttons["Start dictation"]
        let send = app.buttons["Send entry"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        XCTAssertFalse(send.exists)
        let bottom = plus.frame.midY
        tap(plus)
        selectComposerPhoto(count: 3)
        assertPhotoPreviews(3)
        XCTAssertLessThan(attachmentPreviews.frame.maxY, draft.frame.minY + 2)
        XCTAssertEqual(plus.frame.midY, bottom, accuracy: 2)
        XCTAssertEqual(mic.frame.midY, bottom, accuracy: 2)
        XCTAssertTrue(send.isEnabled)
        XCTAssertEqual(send.frame.midY, bottom, accuracy: 2)
        capture("110-compact-image-only")

        tap(attachmentPreviews.buttons["composer-remove-photo-2"])
        assertPhotoPreviews(2)
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        assertPhotoPreviews(1)
        XCTAssertTrue(send.isEnabled)
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        XCTAssertTrue(attachmentPreviews.waitForNonExistence(timeout: 6))
        XCTAssertTrue(send.waitForNonExistence(timeout: 6))

        tap(draft)
        draft.typeText("A draft with photos")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        let keyboardBottom = plus.frame.midY
        tap(plus)
        selectComposerPhoto(count: 2)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        assertPhotoPreviews(2)
        XCTAssertEqual(plus.frame.midY, keyboardBottom, accuracy: 2)
        XCTAssertLessThan(attachmentPreviews.frame.maxY, draft.frame.minY + 2)
        capture("110-compact-text-and-photos")
        openRichText()
        assertPhotoPreviews(2)
        XCTAssertLessThan(attachmentPreviews.frame.maxY, app.textViews["full-screen-text-editor"].frame.minY)
        capture("110-editor-selected-photos")
        tap(app.buttons["Close editor"])
        XCTAssertTrue(draft.waitForExistence(timeout: 6))
        assertPhotoPreviews(2)
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        XCTAssertTrue(attachmentPreviews.waitForNonExistence(timeout: 6))
        XCTAssertTrue(send.isEnabled)
        clearComposerFixtureIfNeeded(draft)
    }

    func testClient111OfflinePhotoDraftAndGallery() throws {
        try launch(as: "blake", gateway: 55564, fixture: "visual-104", appearance: "dark")
        defer { try? setVisual103("network/up", port: 55564) }
        let draft = app.textViews["composer-editor"].firstMatch
        let plus = app.buttons["composer-options-toggle"].firstMatch
        let send = app.buttons["Send entry"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        // A previous interrupted run can leave ready attachments in this draft.
        for _ in 0..<4 {
            let remove = attachmentPreviews.buttons["composer-remove-photo-1"]
            guard remove.exists else { break }
            tap(remove)
        }
        let title = "Kebab gallery " + UUID().uuidString.prefix(6)
        tap(draft)
        draft.typeText(String(title))
        tap(plus)
        selectComposerPhoto(count: 3)
        assertPhotoPreviews(3)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in send.isEnabled }, object: send)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 12), .completed)
        try setVisual103("network/down", port: 55564)
        app.terminate()
        app.launch()
        XCTAssertTrue(draft.waitForExistence(timeout: 12))
        XCTAssertEqual(draft.value as? String, String(title))
        assertPhotoPreviews(3)
        XCTAssertTrue(send.isEnabled)
        capture("111-offline-draft-restored")
        tap(send)
        let titleRow = app.staticTexts[String(title)]
        XCTAssertTrue(titleRow.waitForExistence(timeout: 12))
        _ = try assertScrollingGallery(alignedTo: titleRow, count: 3, screenshot: "112-feed-gallery")
        try setVisual103("network/up", port: 55564)
        app.terminate()
        app.launch()
        XCTAssertTrue(titleRow.waitForExistence(timeout: 12))
        tap(titleRow)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        let gallery = try assertScrollingGallery(alignedTo: titleRow, count: 3, screenshot: "112-entry-detail-gallery")
        tap(gallery.buttons["posted-image-2"])
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 6))
        XCTAssertTrue(app.pageIndicators.firstMatch.exists)
        capture("111-posted-photo-pager")
        tap(app.buttons["Close"])
    }

    func testClient111SharedGalleryAtAccessibilitySize() throws {
        try launch(as: "blake", gateway: 55562, fixture: "visual-104", appearance: "light")
        let title = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Gallery notes")).firstMatch
        let checklist = app.buttons["Pack a pen"].firstMatch
        scrollToBody(checklist)
        XCTAssertGreaterThan(title.frame.minX, app.frame.minX + 16)
        let gallery = try assertScrollingGallery(alignedTo: title, below: checklist, count: 3,
                                                 screenshot: "112-shared-large-text-gallery")
        tap(gallery.buttons["posted-image-2"])
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 6))
        capture("111-shared-large-text-pager")
        tap(app.buttons["Close"])
    }

    func testClient111RichCommentGallerySpacing() throws {
        try launch(as: "blake", gateway: 55562, fixture: "visual-104", appearance: "light")
        let title = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Gallery notes")).firstMatch
        scrollToBody(title)
        tap(title)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        let heading = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Gallery reply notes")).firstMatch
        let lastLine = app.buttons["Stow the bottle"].firstMatch
        scrollToBody(lastLine)
        XCTAssertTrue(heading.label.contains("Then refill."))
        _ = try assertSinglePhoto(alignedTo: heading, below: lastLine, screenshot: "111-rich-comment-checklist")
    }

    func testClient111SharedSinglePhotoAtAccessibilitySize() throws {
        try launch(as: "blake", gateway: 55562, fixture: "visual-104", appearance: "light")
        let body = app.staticTexts["Shared single photo"].firstMatch
        scrollToBody(body)
        let tile = try assertSinglePhoto(alignedTo: body, screenshot: "111-shared-single-tile")
        tap(tile)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.pageIndicators.firstMatch.exists)
        tap(app.buttons["Close"])
    }

    func testClient111ThreadPhotoPreviewsAndEditDraft() throws {
        try launch(as: "avery", gateway: 55562, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        let compactPlus = app.buttons["composer-options-toggle"].firstMatch
        let editor = app.textViews["full-screen-text-editor"]
        let editorPlus = app.buttons["full-screen-attachments-toggle"]
        let close = app.buttons["Close editor"]
        let title = "Photo thread " + UUID().uuidString.prefix(6)
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        draft.typeText(String(title))
        tap(compactPlus)
        selectComposerPhoto()
        assertPhotoPreviews(1)
        let rootSend = app.buttons["Send entry"].firstMatch
        let rootReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in rootSend.isEnabled },
                                                   object: rootSend)
        XCTAssertEqual(XCTWaiter.wait(for: [rootReady], timeout: 8), .completed)
        tap(rootSend)
        let root = app.staticTexts[String(title)].firstMatch
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        let single = try assertSinglePhoto(alignedTo: root, screenshot: "111-entry-single-photo")
        tap(single)
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.pageIndicators.firstMatch.exists)
        tap(app.buttons["Close"])
        tap(root)
        if !app.staticTexts["Entry"].waitForExistence(timeout: 3) {
            tap(commentAction("Add comment"))
        }
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 6))
        _ = try assertSinglePhoto(alignedTo: root, screenshot: "111-detail-single-photo")

        let comment = "Photo comment " + UUID().uuidString.prefix(6)
        tap(draft)
        draft.typeText(String(comment))
        tap(compactPlus)
        selectComposerPhoto(count: 2)
        assertPhotoPreviews(2)
        capture("112-comment-draft")
        tap(app.buttons["Send comment"])
        let commentText = app.staticTexts[String(comment)]
        XCTAssertTrue(commentText.waitForExistence(timeout: 12))
        XCTAssertTrue(commentAction("Open comment").waitForExistence(timeout: 15))
        if app.keyboards.firstMatch.exists {
            // The compact reply composer retains focus after Send.
            tap(try XCTUnwrap(moreAction(above: commentText)))
            let edit = app.buttons["Edit comment"].firstMatch
            XCTAssertTrue(edit.waitForExistence(timeout: 6))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18)).tap()
            XCTAssertTrue(edit.waitForNonExistence(timeout: 6))
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 6))
        }
        _ = try assertScrollingGallery(alignedTo: commentText, count: 2, screenshot: "112-comment-gallery")
        tap(commentText)
        XCTAssertTrue(app.staticTexts["Comment"].waitForExistence(timeout: 6))
        _ = try assertScrollingGallery(alignedTo: commentText, count: 2, screenshot: "112-focused-comment-gallery")

        openRichText()
        XCTAssertTrue(app.staticTexts["Reply"].exists)
        let reply = "Photo reply " + UUID().uuidString.prefix(6)
        editor.typeText(String(reply))
        tap(editorPlus)
        selectComposerPhoto(count: 2)
        assertPhotoPreviews(2)
        XCTAssertLessThan(attachmentPreviews.frame.maxY, editor.frame.minY)
        capture("112-reply-draft")
        tap(app.buttons["full-screen-editor-submit"])
        let replyText = app.staticTexts[String(reply)]
        XCTAssertTrue(replyText.waitForExistence(timeout: 12))
        scrollToBody(replyText)
        _ = try assertScrollingGallery(alignedTo: replyText, count: 2, screenshot: "112-reply-gallery")
        tap(replyText)
        XCTAssertTrue(app.staticTexts[String(reply)].exists)
        scrollToBody(replyText)
        _ = try assertScrollingGallery(alignedTo: replyText, count: 2, screenshot: "112-focused-reply-gallery")
        let more = try XCTUnwrap(moreAction(above: replyText))
        tap(more)
        let edit = app.buttons["Edit comment"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(edit)
        assertPhotoPreviews(2)
        editor.typeText(" revised")
        tap(editorPlus)
        selectComposerPhoto()
        assertPhotoPreviews(3)
        tap(close)
        XCTAssertTrue(close.waitForNonExistence(timeout: 6))
        XCTAssertTrue(replyText.exists)
        tap(more)
        XCTAssertTrue(edit.waitForExistence(timeout: 6))
        tap(edit)
        assertPhotoPreviews(3)
        XCTAssertEqual(editor.value as? String, String(reply) + " revised")
        capture("112-reopened-photo-edit")
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        tap(attachmentPreviews.buttons["composer-remove-photo-1"])
        assertPhotoPreviews(1)
        tap(app.buttons["full-screen-editor-submit"])
        let editedReply = app.staticTexts[String(reply) + " revised"]
        XCTAssertTrue(editedReply.waitForExistence(timeout: 15))
        _ = try assertSinglePhoto(alignedTo: editedReply, screenshot: "111-edited-reply-single-photo")
    }

    func testClient112ActiveReminderEditing() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        let title = "Reminder editing " + UUID().uuidString.prefix(6)
        tap(draft)
        draft.typeText(String(title))
        tap(app.buttons["Send entry"].firstMatch)
        let body = app.staticTexts[String(title)]
        scrollToBody(body)
        tap(try XCTUnwrap(moreAction(above: body)))
        let remind = app.buttons["Remind me"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 6))
        tap(remind)
        let tomorrow = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Tomorrow")).firstMatch
        XCTAssertTrue(tomorrow.waitForExistence(timeout: 6))
        tap(tomorrow)

        let next = app.buttons["Next"]
        let set = app.buttons["Set reminder"]
        let note = app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR value == %@",
                                                        "Add a note for later", "Keep this note")).firstMatch
        let time = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Time")).firstMatch
        let date = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Date")).firstMatch
        let editChoice = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Edit current reminder")).firstMatch
        let remove = app.buttons["Remove reminder"]
        let backdrop = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.18))
        XCTAssertTrue(next.waitForExistence(timeout: 6))
        let originalDate = date.label
        let originalTime = time.label
        tap(next)
        XCTAssertTrue(note.waitForExistence(timeout: 6))
        tap(note)
        note.typeText("Keep this note")
        tap(set)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        XCTAssertTrue(set.waitForNonExistence(timeout: 10))

        let reminder = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reminder, Tomorrow")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 6))
        let originalLabel = reminder.label

        func assertDirectEdit(date expectedDate: String, time expectedTime: String) {
            XCTAssertTrue(next.waitForExistence(timeout: 6))
            XCTAssertFalse(editChoice.exists)
            XCTAssertTrue(remove.exists)
            XCTAssertEqual(date.label, expectedDate)
            XCTAssertEqual(time.label, expectedTime)
        }

        func changeTime() {
            tap(time)
            let minutes = app.pickerWheels.element(boundBy: 1)
            XCTAssertTrue(minutes.waitForExistence(timeout: 6))
            minutes.swipeUp(velocity: .slow)
            tap(time)
            XCTAssertNotEqual(time.label, originalTime)
        }

        tap(reminder)
        assertDirectEdit(date: originalDate, time: originalTime)
        capture("112-reminder-direct-edit-feed")
        changeTime()
        backdrop.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 6))
        XCTAssertEqual(reminder.label, originalLabel)

        tap(reminder)
        assertDirectEdit(date: originalDate, time: originalTime)
        tap(next)
        XCTAssertTrue(note.waitForExistence(timeout: 6))
        XCTAssertEqual(note.value as? String, "Keep this note")
        tap(note)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8))
        capture("116-edit-reminder-keyboard-light")
        let sheetTitle = app.staticTexts["Reminder"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        sheetTitle.press(forDuration: 0.05, thenDragTo: sheetTitle.withOffset(CGVector(dx: 0, dy: 150)),
                         withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(set.waitForNonExistence(timeout: 6))
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        XCTAssertEqual(reminder.label, originalLabel)

        tap(body)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        tap(reminder)
        assertDirectEdit(date: originalDate, time: originalTime)
        changeTime()
        let updatedTime = time.label
        tap(next)
        XCTAssertTrue(note.waitForExistence(timeout: 6))
        XCTAssertEqual(note.value as? String, "Keep this note")
        tap(set)
        XCTAssertTrue(set.waitForNonExistence(timeout: 8))
        XCTAssertNotEqual(reminder.label, originalLabel)
        let updatedLabel = reminder.label
        capture("112-reminder-updated-detail")

        try setVisual103("network/down", port: 55560)
        defer { try? setVisual103("network/up", port: 55560) }
        app.terminate()
        app.launch()
        scrollToBody(body)
        XCTAssertEqual(reminder.label, updatedLabel)
        tap(reminder)
        assertDirectEdit(date: originalDate, time: updatedTime)
        backdrop.tap()
        XCTAssertTrue(next.waitForNonExistence(timeout: 6))
        try setVisual103("network/up", port: 55560)

        tap(body)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        tap(draft)
        draft.typeText("Check this reminder in thread context")
        tap(app.buttons["Send comment"])
        let comment = app.staticTexts["Check this reminder in thread context"]
        let openComment = commentAction("Open comment")
        XCTAssertTrue(openComment.waitForExistence(timeout: 15))
        if app.keyboards.firstMatch.exists {
            tap(try XCTUnwrap(moreAction(above: comment)))
            let edit = app.buttons["Edit comment"].firstMatch
            XCTAssertTrue(edit.waitForExistence(timeout: 6))
            backdrop.tap()
            XCTAssertTrue(edit.waitForNonExistence(timeout: 6))
        }
        scrollToBody(comment)
        tap(openComment)
        XCTAssertTrue(app.staticTexts["Comment"].waitForExistence(timeout: 8))
        tap(reminder)
        assertDirectEdit(date: originalDate, time: updatedTime)
        capture("112-reminder-direct-edit-thread")
        tap(remove)
        XCTAssertTrue(reminder.waitForNonExistence(timeout: 8))
        XCTAssertTrue(comment.exists)
    }

    func testClient104FocusedPathAndBack() throws {
        try setVisual103("avatars/fail", port: 55560)
        defer { try? setVisual103("avatars/normal", port: 55560) }
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        let shared = app.staticTexts["Build 104 shared checklist"]
        let child = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Blake’s long comment")).firstMatch
        let sibling = app.staticTexts["Avery’s top-level sibling"]
        let grandchild = app.staticTexts["Avery’s nested reply"]
        let nestedSibling = app.staticTexts["Blake’s nested sibling"]
        let third = app.staticTexts["Blake’s third level reply"]
        let heading = app.staticTexts["thread-replies-heading"]
        scrollToBody(shared)
        tap(shared)
        XCTAssertTrue(sibling.waitForExistence(timeout: 8))
        XCTAssertTrue(heading.exists)
        XCTAssertFalse(grandchild.exists)
        XCTAssertLessThan(heading.frame.midY, child.frame.midY)
        XCTAssertEqual(child.frame.minX, sibling.frame.minX, accuracy: 1)
        capture("104-root-with-direct-replies")
        tap(commentAction("Open comment", value: "5 comments"))
        XCTAssertTrue(nestedSibling.waitForExistence(timeout: 8))
        XCTAssertTrue(shared.exists)
        XCTAssertFalse(sibling.exists)
        XCTAssertFalse(third.exists)
        XCTAssertLessThan(child.frame.midY, heading.frame.midY)
        XCTAssertLessThan(heading.frame.midY, grandchild.frame.midY)
        XCTAssertEqual(child.frame.minX, grandchild.frame.minX, accuracy: 1)
        let focusedY = child.frame.minY
        capture("104-child-initials")

        try setVisual103("avatars/normal", port: 55560)
        app.terminate()
        app.launch()
        scrollToBody(shared, timeout: 10)
        tap(shared)
        tap(commentAction("Open comment", value: "5 comments"))
        XCTAssertTrue(grandchild.waitForExistence(timeout: 8))
        XCTAssertEqual(child.frame.minY, focusedY, accuracy: 1)
        capture("104-child-mixed-avatars")

        let grandchildAction = commentAction("Open comment", value: "3 comments")
        scrollToBody(grandchildAction)
        let previousPosition = child.frame.minY
        tap(grandchildAction)
        XCTAssertTrue(third.waitForExistence(timeout: 8))
        XCTAssertTrue(child.exists)
        XCTAssertFalse(nestedSibling.exists)
        XCTAssertLessThan(grandchild.frame.midY, heading.frame.midY)
        XCTAssertLessThan(heading.frame.midY, third.frame.midY)
        XCTAssertEqual(grandchild.frame.minX, third.frame.minX, accuracy: 1)
        capture("104-grandchild-focus")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(nestedSibling.waitForExistence(timeout: 8))
        XCTAssertEqual(child.frame.minY, previousPosition, accuracy: 3)
        XCTAssertFalse(third.exists)
        capture("104-previous-focus-restored")
    }

    func testClient104OfflineReplyToSelectedComment() throws {
        defer { try? setVisual103("network/up", port: 55560) }
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        let root = app.staticTexts["Build 104 shared checklist"]
        let selected = app.staticTexts["Avery’s top-level sibling"]
        let heading = app.staticTexts["thread-replies-heading"]
        XCTAssertTrue(root.waitForExistence(timeout: 10))
        tap(root)
        scrollToBody(selected)
        tap(selected)
        XCTAssertTrue(app.staticTexts["No replies yet"].waitForExistence(timeout: 8))
        try setVisual103("network/down", port: 55560)
        tap(commentAction("Add comment"))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        let content = "Offline focused reply " + UUID().uuidString.prefix(6)
        app.textViews.firstMatch.typeText(String(content))
        tap(app.buttons["Send comment"])
        let draft = app.staticTexts[String(content)]
        XCTAssertTrue(draft.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Saved on this device"].waitForExistence(timeout: 12))
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.31))
            let finish = app.coordinate(withNormalizedOffset: CGVector(dx: 0.83, dy: 0.89))
            start.press(forDuration: 0.05, thenDragTo: finish, withVelocity: .slow, thenHoldForDuration: 0.1)
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 6))
        }
        scrollToBody(draft)
        XCTAssertLessThan(heading.frame.midY, draft.frame.midY)
        let column = draft.frame.minX
        capture("104-offline-focused-reply")

        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Build 104 initials post"].waitForExistence(timeout: 12))
        XCTAssertFalse(root.exists)
        try setVisual103("network/up", port: 55560)
        XCTAssertTrue(root.waitForExistence(timeout: 25))
        tap(root)
        XCTAssertTrue(selected.waitForExistence(timeout: 8))
        XCTAssertFalse(draft.exists)
        scrollToBody(selected)
        tap(selected)
        scrollToBody(draft, timeout: 15)
        XCTAssertEqual(draft.frame.minX, column, accuracy: 1)
        XCTAssertLessThan(heading.frame.midY, draft.frame.midY)
        XCTAssertTrue(app.staticTexts["Saved on this device"].waitForNonExistence(timeout: 12))
        XCTAssertEqual(app.staticTexts.matching(identifier: String(content)).count, 1)
        capture("104-confirmed-focused-reply")
    }

    func testClient104ChecklistKeepsTheFocusInPlace() throws {
        defer { try? setVisual103("checklists/normal", port: 55560) }
        try launch(as: "blake", gateway: 55560, fixture: "visual-104")
        let root = app.staticTexts["Build 104 shared checklist"]
        XCTAssertTrue(root.waitForExistence(timeout: 8))
        tap(root)
        let action = commentAction("Open comment", value: "5 comments")
        XCTAssertTrue(action.waitForExistence(timeout: 8))
        tap(action)
        let heading = app.staticTexts["thread-replies-heading"]
        let focus = app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Blake’s long comment")).firstMatch
        let water = app.buttons["Water"].firstMatch
        XCTAssertTrue(water.waitForExistence(timeout: 8))
        let before = try visual103(port: 55560)
        let headingY = heading.frame.minY
        let focusY = focus.frame.minY
        let desired = (water.value as? String) == "Checked" ? "Unchecked" : "Checked"

        try setVisual103("checklists/delay", port: 55560)
        tap(water)
        waitFor(water, value: desired)
        XCTAssertEqual(try visual103(port: 55560)["checklistReceipts"], before["checklistReceipts"])
        XCTAssertEqual(focus.frame.minY, focusY, accuracy: 1)
        let receipt = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? self.visual103(port: 55560)["checklistReceipts"]) != before["checklistReceipts"]
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [receipt], timeout: 10), .completed)
        XCTAssertEqual(try visual103(port: 55560)["entryReads"], before["entryReads"])
        XCTAssertEqual(heading.frame.minY, headingY, accuracy: 1)
        XCTAssertTrue(commentAction("Add comment", value: "5 comments").exists)
        capture("104-checklist-in-stable-history")

        for title in ["Avery’s nested reply", "Blake’s third level reply",
                      "Avery’s fourth level reply", "Blake’s fifth level reply"] {
            let next = app.staticTexts[title]
            scrollToBody(next)
            tap(next)
            XCTAssertTrue(heading.waitForExistence(timeout: 8))
            XCTAssertLessThan(next.frame.midY, heading.frame.midY)
        }
        XCTAssertTrue(app.staticTexts["No replies yet"].exists)
        XCTAssertTrue(app.staticTexts["Avery’s nested reply"].exists)
        XCTAssertFalse(app.staticTexts["Blake’s nested sibling"].exists)
        capture("104-fifth-level-focus")
        app.swipeDown(velocity: .fast)
        capture("104-deep-ancestor-history")
    }

    func testClient104NarrowHistoryAndMedia() throws {
        try launch(as: "avery", gateway: 55560, fixture: "visual-104", appearance: "light")
        let reminder = app.buttons.containing(NSPredicate(format: "label BEGINSWITH %@", "Reminder,")).firstMatch
        XCTAssertTrue(reminder.waitForExistence(timeout: 8))
        let standalone = app.staticTexts["Build 104 personal post"]
        tap(standalone)
        XCTAssertTrue(app.staticTexts["No replies yet"].waitForExistence(timeout: 8))
        XCTAssertTrue(reminder.exists)
        capture("104-narrow-root-reminder")
        tap(app.buttons["Back"].firstMatch)

        let media = app.staticTexts["Build 104 media context"]
        scrollToBody(media)
        tap(media)
        let child = app.staticTexts["A reply to the private photo"]
        let heading = app.staticTexts["thread-replies-heading"]
        scrollToBody(child)
        XCTAssertLessThan(heading.frame.midY, child.frame.midY)
        capture("104-narrow-media-replies")
        tap(child)
        XCTAssertTrue(app.staticTexts["No replies yet"].waitForExistence(timeout: 8))
        XCTAssertTrue(media.exists)
        XCTAssertLessThan(child.frame.midY, heading.frame.midY)
        let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            heading.frame.midY < self.app.frame.maxY - 66
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed)
        capture("104-narrow-focused-media")
        app.swipeDown(velocity: .slow)
        capture("104-narrow-media-history")
    }

    func testHostedClient104RealtimeInFocusedReplies() throws {
        continueAfterFailure = false
        let fixture = URL(string: "http://127.0.0.1:55591")!
        let session = try JSONDecoder().decode(FocusSession.self, from: Data(contentsOf: fixture.appendingPathComponent("session")))
        func signal(_ path: String) async throws {
            var request = URLRequest(url: fixture.appendingPathComponent(path), timeoutInterval: 15)
            request.httpMethod = "POST"
            let (_, reply) = try await URLSession.shared.data(for: request)
            XCTAssertEqual((reply as? HTTPURLResponse)?.statusCode, 200)
        }

        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-multiplayer_production_qa", "YES",
                               "-multiplayer_realtime_v1", "YES", "-kebab.appearance", "dark"]
        app.launchEnvironment = [
            "KEBAB_MULTIPLAYER_SUPABASE_URL": session.origin,
            "KEBAB_MULTIPLAYER_SUPABASE_KEY": session.publishable,
            "KEBAB_MULTIPLAYER_QA_EMAIL": session.email,
            "KEBAB_MULTIPLAYER_QA_OTP": session.otp
        ]
        app.launch()
        let root = app.staticTexts["Hosted focused-thread fixture"]
        XCTAssertTrue(root.waitForExistence(timeout: 30))
        tap(root)
        let selected = app.staticTexts["A comment to focus"]
        XCTAssertTrue(selected.waitForExistence(timeout: 10))
        tap(selected)
        XCTAssertTrue(app.staticTexts["No replies yet"].waitForExistence(timeout: 6))
        let reply = app.staticTexts["A reply delivered live"]
        let heading = app.staticTexts["thread-replies-heading"]
        let y = heading.frame.minY
        let sent = expectation(description: "Second account posted a reply")
        Task { do { try await signal("reply"); sent.fulfill() } catch { XCTFail("Fixture reply request failed") } }
        wait(for: [sent], timeout: 20)
        let posted = ContinuousClock.now
        XCTAssertTrue(reply.waitForExistence(timeout: 6))
        XCTAssertLessThan(posted.duration(to: .now), .seconds(7))
        XCTAssertEqual(heading.frame.minY, y, accuracy: 1)
        XCTAssertLessThan(heading.frame.midY, reply.frame.midY)
        XCTAssertEqual(app.staticTexts.matching(identifier: "A reply delivered live").count, 1)
        capture("104-hosted-realtime-focused-reply")
        let done = expectation(description: "Retire hosted fixtures")
        Task { do { try await signal("finish"); done.fulfill() } catch { XCTFail("Fixture cleanup signal failed") } }
        wait(for: [done], timeout: 10)
    }

    func testClient125ActivityCenterLight() throws {
        try exerciseActivity125(appearance: "light", fixture: "light", exerciseOffline: true)
    }

    func testClient125ActivityCenterDarkReduceMotion() throws {
        try withReduceMotion { try exerciseActivity125(appearance: "dark", fixture: "dark", exerciseOffline: false) }
    }

    func testClient125ActivityCenterAccessibilityLarge() throws {
        try exerciseActivity125(appearance: "dark", fixture: "large", exerciseOffline: false)
    }

    private func exerciseActivity125(appearance: String, fixture: String, exerciseOffline: Bool) throws {
        try launch(as: "viewer", gateway: 55576, fixture: "activity-125-\(fixture)", appearance: appearance)
        let cue = app.staticTexts["shared-entry-activity-overline"].firstMatch
        XCTAssertTrue(cue.waitForExistence(timeout: 15))
        func cueIsOnscreen() -> Bool {
            let frame = cue.frame
            let viewport = app.frame.insetBy(dx: 0, dy: 100)
            return !frame.isEmpty && viewport.contains(CGPoint(x: frame.midX, y: frame.midY))
        }
        for _ in 0..<6 where !cueIsOnscreen() { app.swipeUp() }
        XCTAssertTrue(cueIsOnscreen())
        XCTAssertEqual(cue.label, "New activity · 2")
        capture("125-\(fixture)-feed-cue")
        let nested = app.staticTexts["Activity 125 nested reply"].firstMatch
        let bell = app.buttons["notifications-bell"]
        XCTAssertTrue(bell.waitForExistence(timeout: 10))
        tap(bell)

        let center = app.staticTexts["Activity Center"]
        let priority = app.staticTexts["Needs a decision"]
        let replyGroup = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@", "2 replies on a shared entry")).firstMatch
        XCTAssertTrue(center.waitForExistence(timeout: 8))
        XCTAssertTrue(priority.waitForExistence(timeout: 8))
        capture("125-\(fixture)-activity-priority")
        for _ in 0..<5 where !replyGroup.isHittable { app.swipeUp() }
        XCTAssertTrue(replyGroup.waitForExistence(timeout: 10))
        XCTAssertEqual(replyGroup.value as? String, "Unread")
        tap(replyGroup)
        let child = app.buttons.matching(identifier: "activity-group-item").firstMatch
        for _ in 0..<4 where !child.isHittable { app.swipeUp() }
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        capture("125-\(fixture)-expanded-replies")
        let before = child.frame
        tap(child)
        XCTAssertTrue(nested.waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(center.waitForExistence(timeout: 8))
        XCTAssertTrue(child.exists)
        XCTAssertEqual(child.frame.minY, before.minY, accuracy: 4)

        XCTAssertEqual(child.value as? String, "Read")
        assertQuietActivity()
        capture("125-\(fixture)-after-reading-exact-reply")

        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(bell.waitForExistence(timeout: 8))
        XCTAssertFalse(cue.exists)
        guard exerciseOffline else { return }

        let bridge = URL(string: "http://127.0.0.1:55576/__test/network")!
        func setNetwork(_ value: String) throws {
            let response = try String(contentsOf: bridge.appendingPathComponent(value), encoding: .utf8)
            XCTAssertEqual(response, "OK")
        }
        try setNetwork("down")
        defer { try? setNetwork("up") }
        app.terminate()
        app.launch()
        XCTAssertTrue(bell.waitForExistence(timeout: 15))
        tap(bell)
        XCTAssertTrue(app.staticTexts["activity-load-failed"].waitForExistence(timeout: 12))
        XCTAssertTrue(replyGroup.waitForExistence(timeout: 8))
        capture("125-\(fixture)-offline-relaunch")
        try setNetwork("up")
        pullActivity()
        XCTAssertTrue(priority.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["activity-load-failed"].waitForNonExistence(timeout: 10))
    }

    func testHostedActivityRevocationClearsOpenEntryAndInbox() throws {
        continueAfterFailure = false
        let fixture = URL(string: "http://127.0.0.1:55574")!
        let session = try JSONDecoder().decode(FocusSession.self, from: Data(contentsOf: fixture.appendingPathComponent("session")))
        func signal(_ action: String) {
            let finished = expectation(description: action)
            Task {
                defer { finished.fulfill() }
                var request = URLRequest(url: fixture.appendingPathComponent(action), timeoutInterval: 10)
                request.httpMethod = "POST"
                do {
                    let (_, response) = try await URLSession.shared.data(for: request)
                    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
                } catch {
                    XCTFail("Fixture action failed")
                }
            }
            wait(for: [finished], timeout: 12)
        }

        app = XCUIApplication(bundleIdentifier: "com.sean.kebab")
        app.launchArguments = ["-multiplayer_v1", "YES", "-multiplayer_production_qa", "YES",
                               "-multiplayer_realtime_v1", "YES", "-kebab.appearance", "dark"]
        app.launchEnvironment = [
            "KEBAB_MULTIPLAYER_SUPABASE_URL": session.origin,
            "KEBAB_MULTIPLAYER_SUPABASE_KEY": session.publishable,
            "KEBAB_MULTIPLAYER_QA_EMAIL": session.email,
            "KEBAB_MULTIPLAYER_QA_OTP": session.otp
        ]
        app.launch()
        let bell = app.buttons["notifications-bell"]
        XCTAssertTrue(bell.waitForExistence(timeout: 30))
        tap(bell)
        let notice = app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        capture("125-hosted-revocation-inbox-before")
        tap(notice)
        let entry = app.staticTexts["Synthetic Activity Center authorization entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        capture("125-hosted-revocation-entry-open")

        signal("revoke")
        let center = app.staticTexts["Activity Center"]
        XCTAssertTrue(center.waitForExistence(timeout: 6))
        XCTAssertTrue(notice.waitForNonExistence(timeout: 4))
        XCTAssertFalse(entry.exists)
        capture("125-hosted-revocation-inbox-after")
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(bell.waitForExistence(timeout: 8))
        XCTAssertFalse(entry.exists)
        signal("finish")
    }

    private struct FocusSession: Decodable {
        let email: String
        let otp: String
        let origin: String
        let publishable: String
    }

    private func setVisual103(_ action: String, port: Int) throws {
        let url = URL(string: "http://127.0.0.1:\(port)/__test/\(action)")!
        XCTAssertEqual(String(decoding: try Data(contentsOf: url), as: UTF8.self), "OK")
    }

    private func visual103(port: Int) throws -> [String: Int] {
        let url = URL(string: "http://127.0.0.1:\(port)/__test/stats")!
        return try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: url))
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
        tap(commentAction("Open comment", value: "1 comment"))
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
        let anchor = compactCapsuleFrame()
        tap(app.buttons["composer-options-toggle"].firstMatch)
        assertMenuAnchored(to: anchor)
        capture("109-composer-reduce-motion")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.10)).tap()
        XCTAssertTrue(optionsPanel.waitForNonExistence(timeout: 5))
    }

}

extension NativeProbeTests {
    func testMotion145Activity() throws {
        XCTAssertFalse(UIAccessibility.isReduceMotionEnabled)
        try verifyMotion145Activity(appearance: "light")
    }

    func testMotion145ActivityDarkLarge() throws {
        try verifyMotion145Activity(appearance: "dark")
    }

    func testMotion145ActivityReduceMotion() throws {
        try withReduceMotion { try verifyMotion145Activity(appearance: "dark") }
    }

    private func verifyMotion145Activity(appearance: String) throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: appearance)
        tap(app.buttons["notifications-bell"])
        let group = app.buttons.matching(identifier: "multiplayer-activity-row")
            .matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "replies", "141 Harbor planning")).firstMatch
        scrollToBody(group, scrollWhileOffscreen: true)
        let anchor = group.frame.minY
        let member = app.buttons.matching(identifier: "activity-group-item").firstMatch
        XCTAssertFalse(member.exists)
        capture("145-activity-collapsed")
        tap(group)
        XCTAssertTrue(member.waitForExistence(timeout: 6))
        XCTAssertEqual(group.frame.minY, anchor, accuracy: 2)
        capture("145-activity-expanded")
        tap(group)
        XCTAssertTrue(member.waitForNonExistence(timeout: 6))
        XCTAssertEqual(group.frame.minY, anchor, accuracy: 2)
        capture("145-activity-recollapsed")
    }

    func testMotion145Reference() throws {
        try setVisual103("reminder/rearm", port: 55593)
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let entry = app.staticTexts["145 Motion reference entry"]
        scrollToBody(entry, scrollWhileOffscreen: true)
        tap(entry)
        let dismiss = app.buttons["Dismiss reminder note"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 12))
        let replies = app.staticTexts["Replies"].firstMatch
        XCTAssertTrue(replies.exists)
        let before = replies.frame.minY
        capture("145-reminder-before")
        tap(dismiss)
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        XCTAssertLessThan(replies.frame.minY, before - 25)
        capture("145-reminder-after")
    }

    func testReliability145BeforeEvidence() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        if !app.scrollViews["collection-navigation"].buttons["Research 141"].exists {
            tap(app.buttons["Settings"])
            tap(app.buttons["Manage account"])
            tap(app.buttons["Sign out"])
            XCTAssertTrue(app.buttons["Continue with email"].waitForExistence(timeout: 12))
            try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        }
        capture("145-before-all-without-reminder-cue")
        try setVisual103("activity/delay-previews?ms=1800", port: 55593)
        defer { try? setVisual103("activity/delay-previews?ms=0", port: 55593) }
        let started = ProcessInfo.processInfo.systemUptime
        tap(app.buttons["notifications-bell"])
        let row = app.buttons.matching(identifier: "multiplayer-activity-row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        print("145-before-activity first_query_ms=\(Int((ProcessInfo.processInfo.systemUptime - started) * 1000))")
        capture("145-before-activity")
        tap(app.buttons["Back"].firstMatch)

        let field = openSearch141()
        search141("146 Legacy image to reattach", field: field)
        let found = match141("146 Legacy image to reattach")
        XCTAssertTrue(found.waitForExistence(timeout: 12))
        tap(found)
        tapVisible146(app.buttons["Share entry"].firstMatch)
        tapVisible146(app.buttons["Copy Link"].firstMatch)
        if app.buttons["Skip"].waitForExistence(timeout: 4) {
            tapVisible146(app.buttons["Skip"])
            tapVisible146(app.buttons["Copy Link"].firstMatch)
        }
        let failure = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "reattach"))
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "try sharing")).firstMatch
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        capture("145-before-copy-link-failure")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.2)).tap()
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["search-back"])

        let leaf = app.staticTexts["146 Text-only link fixture"]
        scrollToBody(leaf, scrollWhileOffscreen: true)
        tap(try XCTUnwrap(moreAction(above: leaf)))
        tapVisible146(app.buttons["Add to collection"])
        let originalPicker = app.staticTexts["Add to collection"].firstMatch
        XCTAssertTrue(originalPicker.waitForExistence(timeout: 8))
        capture("145-before-collection-picker")
    }

    func testDevice147Before() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "light")
        try captureDevice147Activity(name: "147-before-activity")
        try openDevice147Share("147 Public link with a preview")
        let failure = app.staticTexts["share-attachment-block"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10))
        XCTAssertTrue(failure.label.contains("older attachment"))
        capture("147-before-link-failure")
    }

    func testDevice147BeforeReminder() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "light")
        let root = app.staticTexts["147 Older reminded entry"]
        scrollToBody(root, scrollWhileOffscreen: true)
        let cue = app.descendants(matching: .any).matching(identifier: "reminder-feed-overline").firstMatch
        XCTAssertTrue(cue.exists)
        XCTAssertEqual(cue.label, "Reminder due")
        capture("147-before-reminder")
        tap(root)
        tapVisible146(app.buttons["Dismiss reminder note"])
        tap(app.buttons["Back"].firstMatch)
        XCTAssertEqual(try device147Fixture("reminder/147-state"), "unacknowledged")
        app.terminate()
        app.launch()
        scrollToBody(root, scrollWhileOffscreen: true)
        tap(root)
        XCTAssertTrue(app.buttons["Dismiss reminder note"].waitForExistence(timeout: 10))
        capture("147-before-note-resurrected")
    }

    func testDevice147ActivityLight() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "light")
        try setVisual103("activity/delay-previews?ms=1800", port: 55593)
        defer { try? setVisual103("activity/delay-previews?ms=0", port: 55593) }
        try captureDevice147Activity(name: "147-activity-light", verifyHeight: true)
    }

    func testDevice147ActivityDarkLarge() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "dark")
        try captureDevice147Activity(name: "147-activity-dark-large")
    }

    func testDevice147UnavailableAttachment() throws {
        try verifyDevice147UnavailableAttachment(appearance: "light")
    }

    func testDevice147UnavailableAttachmentDark() throws {
        try verifyDevice147UnavailableAttachment(appearance: "dark")
    }

    private func verifyDevice147UnavailableAttachment(appearance: String) throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: appearance)
        try openDevice147Share("146 Legacy image to reattach")
        let heading = app.staticTexts["Entry can’t be shared"]
        XCTAssertTrue(heading.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Copy Link"].exists)
        XCTAssertFalse(app.staticTexts["share-attachment-block"].exists)
        XCTAssertFalse(app.staticTexts["Link copied"].exists)
        capture("147-unavailable-done-only-" + appearance)
        tapVisible146(app.buttons["Done"])
        XCTAssertTrue(heading.waitForNonExistence(timeout: 8))
    }

    func testDevice147ZCopyLinkAndRecipient() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "light")
        try openDevice147Share("147 Public link with a preview")
        XCTAssertTrue(app.staticTexts["Link copied"].waitForExistence(timeout: 10))
        capture("147-sender-link-copied")
        let token = try device147Fixture("share/147-capability")
        XCTAssertEqual(token.count, 43)
        app.terminate()
        app.launch()
        tap(app.buttons["Settings"])
        tap(app.buttons["Manage account"])
        tap(app.buttons["Sign out"])
        XCTAssertTrue(app.buttons["Continue with email"].waitForExistence(timeout: 10))
        try launch(as: "blake", gateway: 55593, fixture: "device-147", appearance: "light")
        XCTAssertFalse(app.staticTexts["147 Public link with a preview"].exists)
        app.open(try XCTUnwrap(URL(string: "kebab-multiplayer://invite/" + token)))
        let accept = app.buttons["invitation-accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 12))
        capture("147-invitation-before-access")
        tap(accept)
        XCTAssertTrue(app.staticTexts["147 Public link with a preview"].waitForExistence(timeout: 12))
        let card = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "Garden archive field guide"
        )).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        capture("147-recipient-web-preview")
    }

    func testDevice147ReminderOfflineReconnectAndNewOccurrence() throws {
        try launch(as: "avery", gateway: 55593, fixture: "device-147", appearance: "light")
        let root = app.staticTexts["147 Older reminded entry"]
        scrollToBody(root, scrollWhileOffscreen: true)
        let cue = app.descendants(matching: .any).matching(identifier: "reminder-feed-overline").firstMatch
        XCTAssertEqual(cue.label, "Reminded")
        let dot = app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@", "Came back for you")).firstMatch
        XCTAssertTrue(dot.exists)
        capture("147-old-reminded-unread")

        try setVisual103("network/down", port: 55593)
        defer { try? setVisual103("network/up", port: 55593) }
        tap(root)
        let dismiss = app.buttons["Dismiss reminder note"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 10))
        capture("147-note-before-dismissal")
        tapVisible146(dismiss)
        XCTAssertTrue(dismiss.waitForNonExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertFalse(dot.exists)
        XCTAssertEqual(cue.label, "Reminded")
        capture("147-acknowledged-overline")

        app.terminate()
        app.launch()
        scrollToBody(root, scrollWhileOffscreen: true)
        XCTAssertFalse(dot.exists)
        tap(root)
        XCTAssertFalse(dismiss.exists)
        capture("147-offline-no-returning-note")
        try setVisual103("network/up", port: 55593)
        app.terminate()
        app.launch()
        let synced = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (try? self.device147Fixture("reminder/147-state")) == "acknowledged"
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [synced], timeout: 16), .completed)
        scrollToBody(root, scrollWhileOffscreen: true)
        XCTAssertFalse(dot.exists)
        tap(root)
        XCTAssertFalse(dismiss.exists)
        tap(app.buttons["Back"].firstMatch)

        try setVisual103("reminder/147-renew", port: 55593)
        app.terminate()
        app.launch()
        scrollToBody(root, scrollWhileOffscreen: true)
        XCTAssertTrue(dot.waitForExistence(timeout: 12))
        tap(root)
        XCTAssertTrue(app.staticTexts["147 A different reminder occurrence."].waitForExistence(timeout: 8))
        capture("147-new-occurrence")
    }

    private func device147Fixture(_ action: String) throws -> String {
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:55593/__test/" + action))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func captureDevice147Activity(name: String, verifyHeight: Bool = false) throws {
        tap(app.buttons["notifications-bell"])
        let rows = app.buttons.matching(identifier: "multiplayer-activity-row")
        let short = rows.matching(NSPredicate(format: "label CONTAINS %@", "147 Short reply.")).firstMatch
        let long = rows.matching(NSPredicate(format: "label CONTAINS %@", "147 The garden opens")).firstMatch
        XCTAssertTrue(short.waitForExistence(timeout: 10))
        XCTAssertTrue(long.waitForExistence(timeout: 10))
        if verifyHeight { XCTAssertLessThan(short.frame.height, long.frame.height) }
        print("\(name): single-line row height \(short.frame.height), multiline row height \(long.frame.height)")
        capture(name)
        let group = rows.matching(NSPredicate(format: "label CONTAINS %@", "replies on a shared entry")).firstMatch
        if !group.isHittable { app.swipeUp() }
        tapVisible146(group)
        XCTAssertTrue(app.buttons.matching(identifier: "activity-group-item").firstMatch.waitForExistence(timeout: 8))
        capture(name + "-expanded")
        tap(app.buttons["Back"].firstMatch)
    }

    private func openDevice147Share(_ title: String) throws {
        let field = openSearch141()
        search141(title, field: field)
        let result = match141(title)
        XCTAssertTrue(result.waitForExistence(timeout: 12))
        tap(result)
        tapVisible146(app.buttons["Share entry"].firstMatch)
        tapVisible146(app.buttons["Copy Link"].firstMatch)
        if app.buttons["Skip"].waitForExistence(timeout: 4) {
            tapVisible146(app.buttons["Skip"])
            tapVisible146(app.buttons["Copy Link"].firstMatch)
        }
    }

    func testReliability146ReminderWhileOpenAndAfterOfflineRelaunch() throws {
        try setVisual103("reminder/arm", port: 55593)
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let title = app.staticTexts["146 Return to this route"]
        let reminderCue = app.descendants(matching: .any).matching(identifier: "reminder-feed-overline")
        let targetVisible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            title.exists && title.isHittable && reminderCue.allElementsBoundByIndex.contains {
                $0.frame.maxY <= title.frame.minY && title.frame.minY - $0.frame.maxY < 100
            }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [targetVisible], timeout: 28), .completed)
        capture("146-reminder-resurfaced")
        try setVisual103("network/down", port: 55593)
        defer { try? setVisual103("network/up", port: 55593) }
        app.terminate()
        app.launch()
        XCTAssertTrue(title.waitForExistence(timeout: 12))
        XCTAssertTrue(reminderCue.firstMatch.waitForExistence(timeout: 12))
        capture("146-reminder-offline-relaunch")
    }

    func testReliability146PrivateLeafAndThreadDeletion() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let leaf = app.staticTexts["146 Private leaf to remove"]
        scrollToBody(leaf, scrollWhileOffscreen: true)
        tap(leaf)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 10))
        tap(try XCTUnwrap(moreAction(above: leaf)))
        tapVisible146(app.buttons["Delete entry"])
        XCTAssertTrue(leaf.waitForNonExistence(timeout: 10))
        capture("146-leaf-removed")
        let threaded = app.staticTexts["146 Threaded entry to redact"]
        scrollToBody(threaded, scrollWhileOffscreen: true)
        tap(threaded)
        let reply = app.staticTexts["146 The surviving private reply"]
        XCTAssertTrue(reply.waitForExistence(timeout: 10))
        tap(try XCTUnwrap(moreAction(above: threaded)))
        tapVisible146(app.buttons["Delete entry"])
        XCTAssertTrue(threaded.waitForNonExistence(timeout: 12))
        XCTAssertTrue(reply.exists)
        capture("146-thread-tombstone")
    }

    func testReliability146SharedTombstoneKeepsAuthorizedReply() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let shared = app.staticTexts["146 Shared deletion check"]
        scrollToBody(shared, scrollWhileOffscreen: true)
        tap(shared)
        let reply = app.staticTexts["146 Shared reply remains readable"]
        XCTAssertTrue(reply.waitForExistence(timeout: 12))
        capture("146-shared-before-deletion")
        tap(try XCTUnwrap(moreAction(above: shared)))
        tapVisible146(app.buttons["Delete entry"])
        XCTAssertTrue(shared.waitForNonExistence(timeout: 12))
        let tombstone = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Entry deleted")).firstMatch
        XCTAssertTrue(tombstone.waitForExistence(timeout: 8))
        XCTAssertTrue(reply.exists)
        capture("146-shared-after-deletion")
    }

    func testReliability146CopyLinkAttachmentRecovery() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let field = openSearch141()
        search141("146 Legacy image to reattach", field: field)
        let found = match141("146 Legacy image to reattach")
        XCTAssertTrue(found.waitForExistence(timeout: 12))
        tap(found)
        tapVisible146(app.buttons["Share entry"].firstMatch)
        tapVisible146(app.buttons["Copy Link"].firstMatch)
        if app.buttons["Skip"].waitForExistence(timeout: 4) {
            tap(app.buttons["Skip"])
            tapVisible146(app.buttons["Copy Link"].firstMatch)
        }
        let recovery = app.staticTexts["share-attachment-block"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Copy Link"].exists)
        XCTAssertFalse(app.staticTexts["Link copied"].exists)
        capture("146-copy-link-recovery")
        tapVisible146(app.buttons["Done"])
        XCTAssertTrue(recovery.waitForNonExistence(timeout: 8))
    }

    func testReliability146CollectionAndRichTextSurface() throws {
        try verifyReliability146Collection()
    }

    func testReliability146CollectionWithSystemReduceMotion() throws {
        XCTAssertTrue(UIAccessibility.isReduceMotionEnabled)
        try verifyReliability146Collection()
    }

    private func verifyReliability146Collection() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "dark")
        tap(app.buttons["composer-options-toggle"].firstMatch)
        tap(app.buttons["Rich text"].firstMatch)
        let editor = app.textViews["full-screen-text-editor"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        capture("146-rich-text-reference")
        tap(app.buttons["Close editor"].firstMatch)
        let body = app.staticTexts["146 Text-only link fixture"]
        scrollToBody(body, scrollWhileOffscreen: true)
        tap(try XCTUnwrap(moreAction(above: body)))
        tapVisible146(app.buttons["Add to collection"])
        let close = app.buttons["Close collection picker"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        capture("146-collection-rest")
        let parentRow = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "Research 141", "item"
        )).firstMatch
        tapVisible146(parentRow)
        let childRow = app.buttons.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", "Team Notes 141", "item"
        )).firstMatch
        XCTAssertTrue(childRow.waitForExistence(timeout: 8))
        capture("146-collection-child-reveal")
        let top = app.staticTexts["Add to collection"].firstMatch
        let start = top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 140)))
        XCTAssertTrue(close.waitForNonExistence(timeout: 8))
        XCTAssertTrue(close.waitForNonExistence(timeout: 8))
    }

    func testReliability146ActivityWarmColdOfflineAndSwitch() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        try setVisual103("activity/delay-previews?ms=1800", port: 55593)
        defer { try? setVisual103("activity/delay-previews?ms=0", port: 55593) }
        let bell = app.buttons["notifications-bell"]
        let groups = app.buttons.matching(identifier: "multiplayer-activity-row")
        func open(_ name: String) {
            let start = ProcessInfo.processInfo.systemUptime
            tap(bell)
            XCTAssertTrue(app.staticTexts["Activity Center"].waitForExistence(timeout: 8))
            XCTAssertTrue(groups.firstMatch.waitForExistence(timeout: 8))
            print("146-activity-\(name) query_ms=\(Int((ProcessInfo.processInfo.systemUptime - start) * 1000))")
            capture("146-activity-" + name)
        }
        open("cold")
        tap(app.buttons["Back"].firstMatch)
        open("warm")
        tap(app.buttons["Back"].firstMatch)
        try setVisual103("network/down", port: 55593)
        defer { try? setVisual103("network/up", port: 55593) }
        app.terminate()
        app.launch()
        XCTAssertTrue(bell.waitForExistence(timeout: 10))
        open("offline")
        try setVisual103("network/up", port: 55593)
        tap(app.buttons["Back"].firstMatch)
        tap(app.buttons["Settings"])
        tap(app.buttons["Manage account"])
        tap(app.buttons["Sign out"])
        XCTAssertTrue(app.buttons["Continue with email"].waitForExistence(timeout: 12))
        try launch(as: "blake", gateway: 55593, fixture: "motion-145", appearance: "light")
        open("switched")
        XCTAssertFalse(app.staticTexts["146 Return to this route"].exists)

    }

    private func tapVisible146(_ element: XCUIElement) {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            element.exists && element.isHittable &&
            self.app.frame.contains(CGPoint(x: element.frame.midX, y: element.frame.midY))
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, "Timed out waiting for the context control")
        tap(element)
    }

    func testSearch146ParentOnlyFacetsAndSession() throws {
        try verifySearch145FacetsAndSession(appearance: "light", parentOnly: true)
    }

    func testSearch146ParentOnlyFacetsAndSessionDark() throws {
        try verifySearch145FacetsAndSession(appearance: "dark", parentOnly: true)
    }

    func testSearch146RecentsUseOrdinaryDetail() throws {
        try verifySearchRecentsAndPaging(gateway: 55593, fixture: "motion-145", pagesEntries: false)
    }

    func testSearch145FacetsAndSession() throws {
        try verifySearch145FacetsAndSession(appearance: "light")
    }

    func testSearch145FacetsAndSessionDark() throws {
        try verifySearch145FacetsAndSession(appearance: "dark")
    }

    private func verifySearch145FacetsAndSession(appearance: String, parentOnly: Bool = false) throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: appearance)
        let tabs = app.scrollViews["collection-navigation"]
        let parent = tabs.buttons["Research 141"]
        XCTAssertTrue(parent.waitForExistence(timeout: 8))
        if !parent.isSelected { tap(parent) }

        var field = openSearch141()
        XCTAssertTrue(app.buttons["search-recent-images"].exists)
        XCTAssertFalse(app.buttons["search-scope"].exists)
        search141("snowy evening", field: field)
        XCTAssertTrue(match141("first snowy evening").waitForExistence(timeout: 12))
        let scope = app.buttons["search-scope"]
        XCTAssertTrue(scope.label.contains("All"))
        XCTAssertFalse(scope.isSelected)
        let chips = app.scrollViews["search-filter-chips"]
        let apply = app.buttons["apply-search-filters"]

        let facets: [(key: String, title: String, defaultOption: String)] = [
            ("collection", "Collection", "All collections"), ("content", "Content", "Any content"),
            ("results", "Results", "Entries and comments"), ("access", "Access", "Personal and shared"),
            ("person", "Person", "Anyone"), ("date", "Date", "Choose from date"),
            ("sort", "Sort", "Best match")
        ]
        func openFacet(_ facet: (key: String, title: String, defaultOption: String),
                       towardEnd: Bool = true, record: Bool = false) {
            let chip = facet.key == "collection" ? scope : app.buttons["search-filter-" + facet.key]
            revealFacet145(chip, in: chips, towardEnd: towardEnd)
            tap(chip)
            XCTAssertTrue(apply.waitForExistence(timeout: 8))
            XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
            XCTAssertLessThan(apply.frame.height, 140)
            XCTAssertTrue(app.staticTexts[facet.title].exists)
            XCTAssertTrue(app.buttons[facet.defaultOption].exists)
            for other in facets where other.key != facet.key {
                XCTAssertFalse(app.buttons[other.defaultOption].exists)
            }
            if record { capture("145-facet-" + facet.key) }
        }
        func applyFacet() {
            tap(apply)
            XCTAssertTrue(apply.waitForNonExistence(timeout: 8))
        }

        for facet in facets {
            openFacet(facet, record: true)
            switch facet.key {
            case "results": tap(app.buttons["Entries"])
            case "access": tap(app.buttons["Personal"])
            case "sort": tap(app.buttons["Oldest"])
            default: break
            }
            applyFacet()
        }
        let sort = app.buttons["search-filter-sort"]
        XCTAssertTrue(sort.isSelected)
        XCTAssertEqual(sort.value as? String, "Oldest")
        let resultType = app.buttons["search-filter-results"]
        let audience = app.buttons["search-filter-access"]
        XCTAssertTrue(resultType.isSelected)
        XCTAssertEqual(resultType.value as? String, "Entries")
        XCTAssertTrue(audience.isSelected)
        XCTAssertEqual(audience.value as? String, "Personal")

        openFacet(facets[0], towardEnd: false)
        if parentOnly {
            XCTAssertFalse(app.buttons["Research 141 / Team Notes 141"].exists)
            XCTAssertFalse(app.buttons["Team Notes 141"].exists)
            XCTAssertEqual(app.buttons["Research 141"].frame.height, app.buttons["All collections"].frame.height, accuracy: 1)
            XCTAssertGreaterThanOrEqual(app.buttons["Research 141"].frame.height, 44)
            tap(app.buttons["Research 141"])
        } else {
            tap(app.buttons["Research 141 / Team Notes 141"])
        }
        applyFacet()
        XCTAssertTrue(scope.isSelected)
        XCTAssertTrue(scope.label.contains(parentOnly ? "Research 141" : "Team Notes 141"))
        search141("Foxen", field: field)
        let result = match141("Foxen workflow")
        XCTAssertTrue(result.waitForExistence(timeout: 12))
        let anchor = result.frame.minY
        tap(result)
        XCTAssertTrue(app.staticTexts["Entry"].waitForExistence(timeout: 8))
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "Foxen")
        XCTAssertEqual(result.frame.minY, anchor, accuracy: 12)
        XCTAssertTrue(scope.isSelected)
        XCTAssertEqual(sort.value as? String, "Oldest")
        capture("145-search-restored")

        openFacet(facets[0], towardEnd: false)
        tap(app.buttons["All collections"])
        let sheetTop = app.buttons["sheet-grabber"].frame.minY
        XCTAssertGreaterThan(sheetTop, app.frame.height * 0.30)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: (sheetTop - 22) / app.frame.height)).tap()
        XCTAssertTrue(apply.waitForNonExistence(timeout: 8))
        XCTAssertTrue(scope.isSelected)
        openFacet(facets[0], towardEnd: false)
        tap(app.buttons["All collections"])
        applyFacet()
        XCTAssertFalse(scope.isSelected)
        XCTAssertTrue(sort.isSelected)

        tap(app.buttons["search-back"])
        XCTAssertTrue(parent.waitForExistence(timeout: 8))
        XCTAssertTrue(parent.isSelected)
        tap(parent)
        let child = app.buttons["Team Notes 141"].firstMatch
        XCTAssertTrue(child.waitForExistence(timeout: 8))
        tap(child)
        let childBreadcrumb = tabs.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Team Notes 141")).firstMatch
        XCTAssertTrue(childBreadcrumb.waitForExistence(timeout: 8))
        XCTAssertTrue(childBreadcrumb.isSelected)
        XCTAssertTrue(app.buttons["sheet-grabber"].waitForNonExistence(timeout: 8))
        field = openSearch141()
        XCTAssertTrue(app.buttons["search-recent-files"].exists)
        XCTAssertFalse(app.buttons["search-scope"].exists)
        search141("snowy evening", field: field)
        XCTAssertTrue(match141("first snowy evening").waitForExistence(timeout: 12))
        XCTAssertTrue(scope.label.contains("All"))
        XCTAssertFalse(resultType.isSelected)
        XCTAssertFalse(audience.isSelected)
        XCTAssertFalse(sort.isSelected)
        capture("145-search-fresh-from-child")
    }

    private func revealFacet145(_ chip: XCUIElement, in strip: XCUIElement, towardEnd: Bool) {
        for _ in 0..<14 {
            let viewport = strip.frame
            let target = chip.exists ? chip.frame : .zero
            if !target.isEmpty && viewport.contains(CGPoint(x: target.midX, y: target.midY)) { return }
            let forward = target.isEmpty ? towardEnd : target.midX > viewport.midX
            let from = strip.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.68 : 0.32, dy: 0.5))
            let to = strip.coordinate(withNormalizedOffset: CGVector(dx: forward ? 0.33 : 0.67, dy: 0.5))
            from.press(forDuration: 0.04, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.08)
        }
        XCTFail("Could not bring \(chip.identifier) into the visible filter strip")
    }

    func testSearch145SpacingDark() throws {
        try verifySearch145Spacing(appearance: "dark")
    }

    func testSearch145SpacingLight() throws {
        try verifySearch145Spacing(appearance: "light")
    }

    private func verifySearch145Spacing(appearance: String) throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: appearance)
        let field = openSearch141()
        search141("Foxen", field: field)
        let result = match141("Foxen workflow")
        XCTAssertTrue(result.waitForExistence(timeout: 12))
        tap(result)
        tap(app.buttons["Back"].firstMatch)
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        tap(app.buttons["Clear search"])
        XCTAssertTrue(app.buttons["Clear recent searches"].waitForExistence(timeout: 8))
        let random = app.buttons["search-random"]
        let collections = app.buttons["search-collections"]
        let history = app.staticTexts["Recent searches"]
        XCTAssertEqual(collections.frame.minY - random.frame.maxY, 16, accuracy: 1)
        XCTAssertGreaterThan(history.frame.minY - collections.frame.maxY, 16)
        capture("145-landing-spacing")
        tap(collections)
        let parent = app.buttons["Research 141"]
        let child = app.buttons["Team Notes 141"]
        XCTAssertTrue(parent.waitForExistence(timeout: 8))
        XCTAssertTrue(child.exists)
        XCTAssertGreaterThanOrEqual(parent.frame.height, 47.5)
        XCTAssertEqual(parent.frame.height, child.frame.height, accuracy: 1)
        XCTAssertEqual(parent.frame.maxY, child.frame.minY, accuracy: 1)
        XCTAssertEqual(child.frame.minX - parent.frame.minX, 16, accuracy: 1)
        capture("145-collection-spacing")
        tap(child)
        XCTAssertTrue(app.scrollViews["collection-navigation"].buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "Team Notes 141")).firstMatch.waitForExistence(timeout: 8))
    }

    func testSearch145RecentsAndPaging() throws {
        try verifySearchRecentsAndPaging(gateway: 55593, fixture: "motion-145")
    }

    func testSearch145RecentsOfflineRelaunch() throws {
        try verifySearchRecentsOfflineRelaunch(gateway: 55593, fixture: "motion-145")
    }

    func testMotion145ShareAndKeyboard() throws {
        try verifyCompactShareAndKeyboard(gateway: 55593, fixture: "motion-145")
    }

    func testMotion145LongFeedAnchor() throws {
        try verifyFeedViewport(appearance: "light", lineCount: 42, gateway: 55593, fixture: "motion-145")
    }

    func testMotion145RichFeedAnchor() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let title = "Rich motion " + UUID().uuidString.prefix(6)
        let steps = (1...12).map { "Step \($0) in the checklist" }.joined(separator: "\n")
        let draft = app.textViews["composer-editor"].firstMatch
        clearComposerFixtureIfNeeded(draft)
        tap(draft)
        draft.typeText(String(title))
        openRichText()
        let editor = app.textViews["full-screen-text-editor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        editor.typeText("\n")
        let checklist = app.buttons["Checklist"]
        tap(checklist)
        XCTAssertTrue(checklist.isSelected)
        editor.typeText(steps)
        tap(app.buttons["full-screen-editor-submit"])
        let top = app.staticTexts[String(title)].firstMatch
        let jump = app.buttons["Jump to newest entry"]
        if !top.waitForExistence(timeout: 3), jump.isHittable { tap(jump) }
        XCTAssertTrue(top.waitForExistence(timeout: 10))
        app.terminate()
        app.launch()
        scrollToBody(top, scrollWhileOffscreen: true)
        let firstItem = app.buttons["Step 1 in the checklist"].firstMatch
        let more = app.buttons["Show more"].firstMatch
        XCTAssertTrue(firstItem.waitForExistence(timeout: 8))
        scrollToBody(more, scrollWhileOffscreen: true)
        let topY = top.frame.minY
        capture("145-rich-collapsed")
        tap(more)
        let pill = app.buttons["collapse-expanded-entry"]
        XCTAssertTrue(pill.waitForExistence(timeout: 8))
        XCTAssertEqual(top.frame.minY, topY, accuracy: 1)
        let lastItem = app.buttons["Step 12 in the checklist"].firstMatch
        XCTAssertTrue(lastItem.waitForExistence(timeout: 8))
        capture("145-rich-expanded")
        tap(pill)
        XCTAssertTrue(pill.waitForNonExistence(timeout: 8))
        XCTAssertTrue(firstItem.exists)
        XCTAssertFalse(lastItem.exists)
        XCTAssertEqual(top.frame.minY, topY, accuracy: 1)
        capture("145-rich-recollapsed")
    }

    func testSearch145GroupedMatches() throws {
        try launch(as: "avery", gateway: 55593, fixture: "motion-145", appearance: "light")
        let field = openSearch141()
        search141("Baltimore marina", field: field)
        let group = app.buttons["search-group-matches"].firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 12))
        if app.keyboards.firstMatch.exists { field.typeText("\n") }
        let list = app.scrollViews["search-result-list"]
        func revealToggle() {
            for _ in 0..<4 where !group.isHittable { list.swipeUp(velocity: .slow) }
            XCTAssertTrue(group.isHittable)
        }
        let alternate = match141("tide chart")
        let primary = match141("footbridge plan")
        XCTAssertNotEqual(alternate.exists, primary.exists)
        let concealed = alternate.exists ? primary : alternate
        revealToggle()
        capture("145-match-group-collapsed")
        tap(group)
        XCTAssertTrue(concealed.waitForExistence(timeout: 8))
        XCTAssertTrue(alternate.exists && primary.exists)
        revealToggle()
        capture("145-match-group-expanded")
        tap(group)
        XCTAssertTrue(concealed.waitForNonExistence(timeout: 8))
        capture("145-match-group-recollapsed")
    }
}
