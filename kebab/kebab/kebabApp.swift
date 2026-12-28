import SwiftUI
import Supabase

private struct SupabaseKey: EnvironmentKey {
    static let defaultValue: SupabaseClient? = nil
}

extension EnvironmentValues {
    var supabase: SupabaseClient? {
        get { self[SupabaseKey.self] }
        set { self[SupabaseKey.self] = newValue }
    }
}

@main
struct kebabApp: App {

    /// User-selected appearance; defaults to dark (the app's original look).
    @AppStorage("kebab.appearance") private var appearance = "dark"

    init() {
        // Installed before the first frame so a reminder tap that cold-
        // launched the app is captured and replayed once the reminder store
        // attaches — the deep link is never dropped.
        ReminderNotificationDelegate.install()
        // Generous shared URL cache so link-preview and entry images persist
        // across scrolling sessions and app launches instead of refetching.
        URLCache.shared = URLCache(
            memoryCapacity: 64 * 1024 * 1024,
            diskCapacity: 256 * 1024 * 1024
        )
    }

    private static let multiplayerBackend = MultiplayerFeatureFlag.backend
    private static var hostedProductionQABootstrapEnabled: Bool {
#if DEBUG
        MultiplayerFeatureFlag.isEnabled &&
            MultiplayerFeatureFlag.value(named: "multiplayer_production_qa") &&
            multiplayerBackend?.url.host?.lowercased() == "bjhyaqjimicxtgulvnrl.supabase.co"
#else
        false
#endif
    }
    let supabase = multiplayerBackend.map {
        SupabaseClient(supabaseURL: $0.url, supabaseKey: $0.publishableKey)
    } ?? SupabaseClient(
        supabaseURL: URL(string: "https://bjhyaqjimicxtgulvnrl.supabase.co")!,
        supabaseKey: "sb_publishable_J7aGdl5L9Fi_cHzK9sfbdA_dkjtBReV"
    )

    var body: some Scene {
        WindowGroup {
            Group {
                if MultiplayerFeatureFlag.isEnabled && !MultiplayerFeatureFlag.usesHostedRelease &&
                    Self.multiplayerBackend == nil {
                    ContentUnavailableView("Multiplayer backend unavailable", systemImage: "network.slash",
                                           description: Text("Set a local or staging Supabase URL and publishable key."))
                } else {
                    RootView(
                        supabase: supabase,
                        multiplayerEnabled: MultiplayerFeatureFlag.usesHostedRelease || Self.multiplayerBackend != nil,
                        hostedProductionQABootstrapEnabled: Self.hostedProductionQABootstrapEnabled
                    )
                        .environment(\.supabase, supabase)
                }
            }
                // Dynamic Style.Color tokens resolve app-wide from this.
                // "system" (nil) follows the device appearance.
                .preferredColorScheme(
                    appearance == "system" ? nil : (appearance == "light" ? .light : .dark)
                )
        }
    }
}

struct RootView: View {
    let supabase: SupabaseClient
    let multiplayerEnabled: Bool
    let hostedProductionQABootstrapEnabled: Bool
    @StateObject private var authViewModel: AuthViewModel
    @State private var onboarding: MultiplayerLink?
    @State private var sharedLink: SharedEntryLink?

    init(
        supabase: SupabaseClient,
        multiplayerEnabled: Bool = false,
        hostedProductionQABootstrapEnabled: Bool = false
    ) {
        self.supabase = supabase
        self.multiplayerEnabled = multiplayerEnabled
        self.hostedProductionQABootstrapEnabled = hostedProductionQABootstrapEnabled
        _authViewModel = StateObject(wrappedValue: AuthViewModel(supabase: supabase))
    }

    var body: some View {
        Group {
            if !authViewModel.hasResolvedInitialSession {
                InitialSessionLoadingView()
            } else if authViewModel.isAuthenticated {
                MainAppView(supabase: supabase, authViewModel: authViewModel,
                            multiplayerEnabled: multiplayerEnabled, onboarding: $onboarding, sharedLink: $sharedLink)
                    .id(authViewModel.currentUserId)
            } else {
                AuthView(viewModel: authViewModel)
                    .safeAreaInset(edge: .top) {
                        if sharedLink != nil {
                            Text("Sign in to open the shared entry")
                                .font(Style.Typography.meta())
                                .foregroundStyle(Style.Color.primaryText)
                                .padding(Style.Spacing.x3)
                        }
                    }
            }
        }
        .onOpenURL { url in
            guard multiplayerEnabled else { return }
            if let link = SharedEntryLink(url: url) { sharedLink = link }
            else if let link = MultiplayerLink(url: url) { onboarding = link }
        }
        .task(id: authViewModel.hasResolvedInitialSession) {
#if DEBUG
            await authViewModel.bootstrapMultiplayerQAIfNeeded(
                hostedProductionQAEnabled: hostedProductionQABootstrapEnabled
            )
#endif
        }
    }
}

private struct InitialSessionLoadingView: View {
    var body: some View {
        ZStack {
            Style.Color.background
                .ignoresSafeArea()
            // One quiet piece of the lava field while kebab wakes up —
            // leaves the hierarchy (and stops rendering) the moment the
            // session resolves.
            MorphingBlob()
        }
    }
}
