import Foundation

nonisolated enum MultiplayerFeatureFlag {
    static var isEnabled: Bool {
#if DEBUG
        value(named: "multiplayer_v1")
#else
        false
#endif
    }

    static var backend: Backend? {
#if DEBUG
        guard isEnabled else { return nil }
        return Backend(environment: ProcessInfo.processInfo.environment)
#else
        nil
#endif
    }

    struct Backend: Equatable {
        let url: URL
        let publishableKey: String

        init?(environment: [String: String]) {
            guard let address = environment["KEBAB_MULTIPLAYER_SUPABASE_URL"],
                  let url = URL(string: address), let host = url.host?.lowercased(),
                  let key = environment["KEBAB_MULTIPLAYER_SUPABASE_KEY"], !key.isEmpty,
                  url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
                  url.path.isEmpty || url.path == "/",
                  host != "bjhyaqjimicxtgulvnrl.supabase.co",
                  url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host))
            else { return nil }
            self.url = url
            publishableKey = key
        }
    }

    static func value(
        named name: String,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> Bool {
        if let index = arguments.firstIndex(of: "-\(name)") {
            let next = arguments.index(after: index)
            if next == arguments.endIndex || arguments[next].hasPrefix("-") {
                return true
            }
            return truthy(arguments[next])
        }
        return environment["KEBAB_\(name.uppercased())"].map(truthy) ?? false
    }

    private static func truthy(_ value: String) -> Bool {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "on": true
        default: false
        }
    }
}
