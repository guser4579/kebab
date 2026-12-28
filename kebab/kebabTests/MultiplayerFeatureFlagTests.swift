import Testing
@testable import kebab

@Suite("Multiplayer feature flag")
struct MultiplayerFeatureFlagTests {
    @Test("The feature is off when no configuration is present")
    func defaultOff() {
        #expect(!MultiplayerFeatureFlag.value(named: "multiplayer_v1", arguments: [], environment: [:]))
    }

    @Test("Launch arguments accept explicit and switch forms")
    func arguments() {
        #expect(MultiplayerFeatureFlag.value(
            named: "multiplayer_v1",
            arguments: ["kebab", "-multiplayer_v1", "YES"],
            environment: [:]
        ))
        #expect(MultiplayerFeatureFlag.value(
            named: "multiplayer_v1",
            arguments: ["kebab", "-multiplayer_v1"],
            environment: [:]
        ))
        #expect(!MultiplayerFeatureFlag.value(
            named: "multiplayer_v1",
            arguments: ["kebab", "-multiplayer_v1", "NO"],
            environment: [:]
        ))
    }

    @Test("Environment input uses a namespaced key")
    func environment() {
        #expect(MultiplayerFeatureFlag.value(
            named: "multiplayer_demo",
            arguments: [],
            environment: ["KEBAB_MULTIPLAYER_DEMO": "true"]
        ))
        #expect(!MultiplayerFeatureFlag.value(
            named: "multiplayer_demo",
            arguments: [],
            environment: ["MULTIPLAYER_DEMO": "true"]
        ))
    }
}
