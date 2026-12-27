import SwiftUI

struct PendingReplyRows: View {
    let replies: [Entry]
    let sending: Set<UUID>
    let retry: (Entry) -> Void

    var body: some View {
        ForEach(replies) { reply in
            VStack(alignment: .leading, spacing: 6) {
                Text(reply.content)
                    .font(Style.Typography.body())
                    .foregroundStyle(Style.Color.primaryText)
                HStack {
                    if sending.contains(reply.id) {
                        Text("Sending…")
                    } else {
                        Text("Saved on this device")
                        Button("Retry") { retry(reply) }
                            .accessibilityHint("Send this saved reply")
                    }
                }
                .font(Style.Typography.meta())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Style.Layout.entryContentPadding)
            .padding(.vertical, 8)
        }
    }
}
