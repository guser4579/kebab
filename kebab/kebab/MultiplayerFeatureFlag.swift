import Foundation

nonisolated enum MultiplayerFeatureFlag {
    static var usesHostedRelease: Bool {
#if DEBUG
        false
#else
        Bundle.main.object(forInfoDictionaryKey: "KebabHostedMultiplayer") as? Bool == true
#endif
    }

    static var usesHostedBackend: Bool {
        usesHostedRelease || backend?.url.host?.lowercased() == "bjhyaqjimicxtgulvnrl.supabase.co"
    }

    static var isEnabled: Bool {
#if DEBUG
        value(named: "multiplayer_v1")
#else
        usesHostedRelease
#endif
    }

    static var backend: Backend? {
#if DEBUG
        guard isEnabled else { return nil }
        return Backend(
            environment: ProcessInfo.processInfo.environment,
            arguments: ProcessInfo.processInfo.arguments
        )
#else
        nil
#endif
    }

    /// Realtime is independently gated until the signal table, its RLS policy,
    /// and publication membership have been verified on the selected backend.
    /// Polling remains the fallback when this is off or a subscription fails.
    static var usesRealtimeInvalidation: Bool {
#if DEBUG
        isEnabled && value(named: "multiplayer_realtime_v1")
#else
        usesHostedRelease
#endif
    }

    struct Backend: Equatable {
        let url: URL
        let publishableKey: String

        init?(
            environment: [String: String],
            arguments: [String] = ProcessInfo.processInfo.arguments
        ) {
            guard let address = environment["KEBAB_MULTIPLAYER_SUPABASE_URL"],
                  let url = URL(string: address), let host = url.host?.lowercased(),
                  let key = environment["KEBAB_MULTIPLAYER_SUPABASE_KEY"], !key.isEmpty,
                  url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
                  url.path.isEmpty || url.path == "/",
                  url.scheme == "https" || (url.scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host))
            else { return nil }

            if host == "bjhyaqjimicxtgulvnrl.supabase.co" {
#if DEBUG
                guard MultiplayerFeatureFlag.value(
                    named: "multiplayer_production_qa",
                    arguments: arguments,
                    environment: environment
                ), key.hasPrefix("sb_publishable_"), key.count > "sb_publishable_".count
                else { return nil }
#else
                return nil
#endif
            }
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
