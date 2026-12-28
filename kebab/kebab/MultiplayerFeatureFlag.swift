import Foundation

/// Multiplayer remains completely inert unless explicitly enabled. The demo
/// adapter requires its own second flag so an enabled production build never
/// falls through to mock data when live configuration is unavailable.
nonisolated enum MultiplayerFeatureFlag {
    static var isEnabled: Bool {
        value(named: "multiplayer_v1")
    }

    static var usesDemoAdapter: Bool {
#if DEBUG
        isEnabled && value(named: "multiplayer_demo")
#else
        false
#endif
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
