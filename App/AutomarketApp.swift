import SwiftUI

@main
struct AutomarketApp: App {
    @State private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .tint(Theme.accent)
                .task { await app.start() }
                .onOpenURL { app.open($0) }
                .onReceive(NotificationCenter.default.publisher(for: .amOpenURL)) { n in if let u = n.object as? URL { app.open(u) } }
                .onContinueUserActivity("ru.automarket.app.listing") { act in
                    if let id = act.userInfo?["id"] as? String { app.push(.listing(id), in: .home) }
                }
                .onChange(of: scenePhase) { _, p in
                    if p == .active { Task { await app.refreshBadges() } }
                    // Face ID: блокируем при уходе в фон
                    if p == .background && AppSettings.faceIDLock && app.isSignedIn { app.phase = .locked }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        ZStack {
            switch app.phase {
            case .launching: LaunchView()
            case .needsServer: ConnectServerView()
            case .locked: LockView()
            case .signedOut, .ready: MainTabView()
            }
        }
        .animation(.smooth, value: app.phase)
        .overlay(alignment: .top) {
            if let t = app.toast {
                ToastView(text: t).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { withAnimation { app.toast = nil } }
            }
        }
        .sheet(isPresented: $app.showLogin) { LoginView().presentationDetents([.large]) }
    }
}

struct LaunchView: View {
    @State private var pulse = false
    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 18) {
                Image(systemName: "car.side.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.accent.gradient)
                    .scaleEffect(pulse ? 1.06 : 0.96)
                Text("Автомаркет").font(.largeTitle.bold())
                ProgressView()
            }
        }
        .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever()) { pulse = true } }
    }
}

struct LockView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 20) {
                Image(systemName: "faceid").font(.system(size: 60)).foregroundStyle(Theme.accent)
                Text("Автомаркет заблокирован").font(.title2.bold())
                GlassButton(title: "Разблокировать", icon: "lock.open.fill", style: .prominent, fullWidth: false) { Task { await app.unlock() } }
            }
        }
        .task { await app.unlock() }
    }
}

// MARK: - Главная навигация: пять разделов, своё стеклянное меню, состояние каждой вкладки сохраняется

struct MainTabView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ZStack(alignment: .bottom) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                TabRoot(tab: tab)
                    .opacity(app.tab == tab ? 1 : 0)
                    .allowsHitTesting(app.tab == tab)
                    .accessibilityHidden(app.tab != tab)
            }
            // на вложенных экранах меню прячется — там свои нижние панели
            if (app.paths[app.tab] ?? []).isEmpty {
                GlassTabBar().transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: (app.paths[app.tab] ?? []).isEmpty)
        .ignoresSafeArea(.keyboard)
    }
}

/// Корень вкладки: свой NavigationStack, свой путь
struct TabRoot: View {
    let tab: AppTab
    @Environment(AppState.self) private var app

    var body: some View {
        NavigationStack(path: app.path(tab)) {
            Group {
                switch tab {
                case .home: HomeView()
                case .catalog: CatalogView(initial: SearchFilter(), isRoot: true)
                case .sell: SellRootView()
                case .favorites: FavoritesView()
                case .profile: ProfileView()
                }
            }
            .withRoutes()
        }
    }
}

struct GlassTabBar: View {
    @Environment(AppState.self) private var app
    @Namespace private var ns

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 4) {
                ForEach(AppTab.allCases, id: \.self) { tab in
                    if tab == .sell { sellButton } else { item(tab) }
                }
            }
            .padding(6)
            .glassEffect(.regular, in: .capsule)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 2)
    }

    private func item(_ tab: AppTab) -> some View {
        let on = app.tab == tab
        let badge = tab == .profile ? app.badges.messages + app.badges.notifications : 0
        return Button {
            if app.tab == tab { app.paths[tab] = [] } // повторное нажатие — к началу раздела
            Haptics.tap(.select)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { app.tab = tab }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon).font(.system(size: 19, weight: .semibold))
                    .symbolEffect(.bounce, value: on)
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text(badge > 99 ? "99+" : "\(badge)").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 4).frame(minWidth: 16, minHeight: 16).background(Theme.danger, in: .capsule).offset(x: 10, y: -6)
                        }
                    }
                Text(tab.title).font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(on ? Theme.accent : .secondary)
            .frame(maxWidth: .infinity).padding(.vertical, 7)
            .background {
                if on { Capsule().fill(Theme.accent.opacity(0.14)).matchedGeometryEffect(id: "sel", in: ns) }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// «Продать» — выделенная, но в той же стеклянной системе
    private var sellButton: some View {
        Button {
            Haptics.tap(.medium)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { app.tab = .sell }
        } label: {
            Image(systemName: "plus").font(.system(size: 22, weight: .bold)).foregroundStyle(.white)
                .frame(width: 54, height: 46)
                .background(Theme.accentGradient, in: .capsule)
                .shadow(color: Theme.accent.opacity(0.5), radius: app.tab == .sell ? 12 : 6, y: 3)
        }
        .buttonStyle(PressableStyle())
        .padding(.horizontal, 4)
        .accessibilityLabel("Продать автомобиль")
    }
}

// MARK: - Маршруты

extension View {
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { r in
            switch r {
            case .listing(let id): ListingDetailView(id: id)
            case .store(let id): StorePageView(id: id)
            case .dashboard(let id): StoreDashboardView(storeId: id)
            case .members(let id): MembersView(storeId: id)
            case .storeSettings(let id): StoreEditView(storeId: id)
            case .storeAudit(let id): StoreAuditView(storeId: id)
            case .catalog(let f): CatalogView(initial: f, isRoot: false)
            case .map(let f): MapSearchView(filter: f)
            case .chats(let s): ChatsListView(storeId: s)
            case .chat(let id): ChatView(chatId: id)
            case .notifications: NotificationsView()
            case .compare: CompareView()
            case .myListings: MyListingsView()
            case .settings: SettingsView()
            case .createStore: CreateStoreView()
            case .history: HistoryView()
            case .editListing(let id): EditListingView(id: id)
            }
        }
    }
}

/// Нижний отступ под стеклянное меню
extension View {
    func tabBarInset() -> some View { safeAreaInset(edge: .bottom) { Color.clear.frame(height: 72) } }
}
