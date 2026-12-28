import SwiftUI

enum LegalPolicy: String, Identifiable {
    case privacy, terms

    var id: Self { self }
    var title: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .terms: return "Terms of Service"
        }
    }
}

private struct PolicyBook: Decodable {
    struct Document: Decodable {
        struct Section: Decodable {
            let heading: String
            let paragraphs: [String]
        }

        let title: String
        let sections: [Section]
    }

    let notice: String
    let policies: [String: Document]

    static let bundled: Self? = {
        guard let url = Bundle.main.url(forResource: "LegalPolicies", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }()
}

struct LegalPolicyView: View {
    let policy: LegalPolicy
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let book = PolicyBook.bundled, let document = book.policies[policy.rawValue] {
                        Text(document.title)
                            .font(.custom("Inter-ExtraBold", size: 28, relativeTo: .title))
                            .accessibilityAddTraits(.isHeader)
                        Text(book.notice)
                        ForEach(document.sections, id: \.heading) { section in
                            Text(section.heading)
                                .font(.custom("Inter-SemiBold", size: 20, relativeTo: .headline))
                                .padding(.top, 8)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(section.paragraphs, id: \.self) { paragraph in
                                Text(paragraph)
                            }
                        }
                    } else {
                        Text("\(policy.title) couldn’t be loaded.")
                    }
                }
                .font(.custom("Inter-Regular", size: 17, relativeTo: .body))
                .foregroundStyle(Style.Color.primaryText)
                .frame(maxWidth: 640, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background(Style.Color.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Label("Back", systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
        }
        .tint(Style.Color.primaryText)
    }
}
