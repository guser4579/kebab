import Foundation
import Testing
@testable import kebab

@Suite("Multiplayer feature flag")
struct MultiplayerFeatureFlagTests {
    @Test("The feature is off when no configuration is present")
    func defaultOff() {
        #expect(!MultiplayerFeatureFlag.value(named: "multiplayer_v1", arguments: [], environment: [:]))
    }

    @Test("The packaged release enables hosted multiplayer without a Debug backend override")
    func hostedRelease() {
#if DEBUG
        #expect(!MultiplayerFeatureFlag.usesHostedRelease)
#else
        #expect(MultiplayerFeatureFlag.usesHostedRelease)
        #expect(MultiplayerFeatureFlag.isEnabled)
        #expect(MultiplayerFeatureFlag.usesRealtimeInvalidation)
        #expect(MultiplayerFeatureFlag.usesHostedBackend)
        #expect(MultiplayerFeatureFlag.backend == nil)
#endif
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

    @Test("Realtime requires its own namespaced launch opt-in")
    func realtimeOptIn() {
        #expect(!MultiplayerFeatureFlag.value(
            named: "multiplayer_realtime_v1",
            arguments: [],
            environment: [:]
        ))
        #expect(MultiplayerFeatureFlag.value(
            named: "multiplayer_realtime_v1",
            arguments: ["kebab", "-multiplayer_realtime_v1", "YES"],
            environment: [:]
        ))
        #expect(MultiplayerFeatureFlag.value(
            named: "multiplayer_realtime_v1",
            arguments: [],
            environment: ["KEBAB_MULTIPLAYER_REALTIME_V1": "true"]
        ))
    }

    @Test("Multiplayer confines HTTP to loopback and rejects production by default")
    func explicitBackend() {
        func backend(_ url: String) -> MultiplayerFeatureFlag.Backend? {
            .init(
                environment: [
                    "KEBAB_MULTIPLAYER_SUPABASE_URL": url,
                    "KEBAB_MULTIPLAYER_SUPABASE_KEY": "local-test"
                ],
                arguments: []
            )
        }
        #expect(backend("http://127.0.0.1:55440") != nil)
        #expect(backend("https://staging.example") != nil)
        #expect(backend("http://staging.example") == nil)
        #expect(backend("https://bjhyaqjimicxtgulvnrl.supabase.co") == nil)
        #expect(backend("https://staging.example/path") == nil)
        #expect(MultiplayerFeatureFlag.Backend(environment: [:]) == nil)
    }

    @Test("Production QA requires an explicit launch opt-in and a publishable key")
    func productionQA() {
        let host = "https://bjhyaqjimicxtgulvnrl.supabase.co"
        func backend(key: String, arguments: [String] = [], environmentFlag: String? = nil) -> MultiplayerFeatureFlag.Backend? {
            var environment = [
                "KEBAB_MULTIPLAYER_SUPABASE_URL": host,
                "KEBAB_MULTIPLAYER_SUPABASE_KEY": key
            ]
            if let environmentFlag { environment["KEBAB_MULTIPLAYER_PRODUCTION_QA"] = environmentFlag }
            return .init(environment: environment, arguments: arguments)
        }

        #expect(backend(key: "sb_publishable_test") == nil)
#if DEBUG
        #expect(backend(
            key: "sb_publishable_test",
            arguments: ["kebab", "-multiplayer_production_qa", "YES"]
        ) != nil)
        #expect(backend(key: "sb_publishable_test", environmentFlag: "true") != nil)
#else
        #expect(backend(key: "sb_publishable_test", environmentFlag: "true") == nil)
#endif
        #expect(backend(
            key: "service-role-secret",
            arguments: ["kebab", "-multiplayer_production_qa", "YES"]
        ) == nil)
    }

#if DEBUG
    @Test("Synthetic QA bootstrap accepts only the exact private test domain and a six-digit OTP")
    func syntheticQABootstrapInput() {
        func credentials(email: String, otp: String = "123456") -> MultiplayerQABootstrapCredentials? {
            MultiplayerQABootstrapCredentials(environment: [
                MultiplayerQABootstrapCredentials.emailEnvironmentKey: email,
                MultiplayerQABootstrapCredentials.otpEnvironmentKey: otp
            ])
        }

        #expect(credentials(email: "alice@kebab.example") != nil)
        #expect(credentials(email: "alice@qa.kebab.example") == nil)
        #expect(credentials(email: "alice@kebab.example.invalid") == nil)
        #expect(credentials(email: "alice@@kebab.example") == nil)
        #expect(credentials(email: "@kebab.example") == nil)
        #expect(credentials(email: " alice@kebab.example") == nil)
        #expect(credentials(email: "alice@kebab.example", otp: "12345") == nil)
        #expect(credentials(email: "alice@kebab.example", otp: "12345x") == nil)
    }
#endif

    @Test("Onboarding accepts only exact opaque links on the intended routes")
    func onboardingRoutes() throws {
        let link = MultiplayerLink.make()
        #expect(link.token.utf8.count == 43)
        #expect(MultiplayerLink(url: link.url) == link)
        #expect(link.url.host == "guser4579.github.io")
        #expect(link.url.path == "/kebab")
        #expect(link.url.query == nil)
        let old = try #require(URL(string: "https://kebab.example/invite/\(link.token)"))
        #expect(MultiplayerLink(url: old) == link)
        let malformed = try #require(URL(string: "https://guser4579.github.io/kebab/#invalid"))
        #expect(PendingInvitation(url: malformed)?.proof == nil)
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
