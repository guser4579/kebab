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
