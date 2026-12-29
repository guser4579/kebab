import Foundation
import SwiftUI
import Testing
@testable import kebab

@Suite @MainActor
struct PartialSheetPresenterTests {
    @Test func duplicateOpenAndStaleDismissalLeaveCurrentSheetInPlace() {
        let presenter = PartialSheetPresenter()
        presenter.reduceMotion = true
        let first = UUID()
        let second = UUID()
        var closed = 0

        presenter.present(id: first, onDismiss: { closed += 1 }) { _ in EmptyView() }
        presenter.present(id: first) { _ in EmptyView() }
        #expect(presenter.isDisplaying(first))
        #expect(closed == 0)

        presenter.present(id: second) { _ in EmptyView() }
        #expect(presenter.isDisplaying(second))
        #expect(closed == 1)
        presenter.dismiss(first)
        #expect(presenter.isDisplaying(second))
    }

    @Test func entranceWaitsForTheCurrentSheetsMeasuredGeometry() {
        let presenter = PartialSheetPresenter()
        let canceled = UUID()
        let replacement = UUID()

        presenter.present(id: canceled) { _ in EmptyView() }
        #expect(presenter.isDisplaying(canceled))
        #expect(!presenter.isAtRest)

        presenter.present(id: replacement) { _ in EmptyView() }
        presenter.beginEntrance(canceled, height: 240)
        presenter.beginEntrance(replacement, height: 0)
        #expect(presenter.isDisplaying(replacement))
        #expect(!presenter.isAtRest)

        presenter.beginEntrance(replacement, height: 280)
        #expect(presenter.isAtRest)
        presenter.dismiss(replacement)
        #expect(!presenter.isAtRest)
        #expect(!presenter.isPresented)
    }

    @Test func dismissalRunsItsHandoffOnceAfterTheSlotIsCleared() {
        let presenter = PartialSheetPresenter()
        presenter.reduceMotion = true
        let id = UUID()
        var didClose = false
        var handoffs = 0

        presenter.present(id: id, onDismiss: { didClose = true }) { _ in EmptyView() }
        presenter.dismiss(id) {
            #expect(didClose)
            #expect(!presenter.isPresented)
            handoffs += 1
        }
        presenter.dismiss(id) { handoffs += 1 }
        #expect(handoffs == 1)
    }
}
