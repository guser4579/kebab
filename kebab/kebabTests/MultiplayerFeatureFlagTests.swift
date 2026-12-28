import Foundation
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
            named: "multiplayer_v1",
            arguments: [],
            environment: ["KEBAB_MULTIPLAYER_V1": "true"]
        ))
        #expect(!MultiplayerFeatureFlag.value(
            named: "multiplayer_v1",
            arguments: [],
            environment: ["MULTIPLAYER_V1": "true"]
        ))
    }

    @Test("Multiplayer requires a non-production backend and confines HTTP to loopback")
    func explicitBackend() {
        func backend(_ url: String) -> MultiplayerFeatureFlag.Backend? {
            .init(environment: ["KEBAB_MULTIPLAYER_SUPABASE_URL": url, "KEBAB_MULTIPLAYER_SUPABASE_KEY": "local-test"])
        }
        #expect(backend("http://127.0.0.1:55440") != nil)
        #expect(backend("https://staging.example") != nil)
        #expect(backend("http://staging.example") == nil)
        #expect(backend("https://bjhyaqjimicxtgulvnrl.supabase.co") == nil)
        #expect(backend("https://staging.example/path") == nil)
        #expect(MultiplayerFeatureFlag.Backend(environment: [:]) == nil)
    }

    @Test("Onboarding accepts only exact opaque links on the intended routes")
    func onboardingRoutes() throws {
        let link = MultiplayerLink.make()
        #expect(link.token.utf8.count == 43)
        #expect(MultiplayerLink(url: link.url) == link)
        #expect(MultiplayerLink(url: try #require(URL(string: "kebab-multiplayer://invite/\(link.token)"))) == link)
        for raw in [
            "https://other.example/invite/\(link.token)",
            "https://kebab.example/invite/\(link.token)?entry=private",
            "https://kebab.example/invite/\(link.token)/extra",
            "https://kebab.example/invite/\(link.token.dropLast())",
            "kebab-multiplayer://entry/\(link.token)"
        ] {
            #expect(MultiplayerLink(url: try #require(URL(string: raw))) == nil)
        }
    }
}
