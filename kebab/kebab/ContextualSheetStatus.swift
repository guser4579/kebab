import SwiftUI

/// Visual lookup states for contextual sheets. The owner of the request
/// supplies copy, retry and the handling of denied access.
enum ContextualSheetStatus: View {
    case loading(String)
    case empty(String)
    case retry(String, action: () -> Void)

    var body: some View {
        switch self {
        case .loading(let title):
            ProgressView(title)
        case .empty(let title):
            Text(title).font(Style.Typography.meta())
        case .retry(let title, let action):
            Button(title, action: action).frame(minHeight: Style.Icon.actionHit)
        }
    }
}
