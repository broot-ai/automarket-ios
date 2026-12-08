import SwiftUI
import Observation

enum AppTab: String, CaseIterable, Hashable {
    case home, catalog, sell, favorites, profile
    var title: String { ["home": "Главная", "catalog": "Каталог", "sell": "Продать", "favorites": "Избранное", "profile": "Профиль"][rawValue]! }
    var icon: String { ["home": "house.fill", "catalog": "square.grid.2x2.fill", "sell": "plus", "favorites": "heart.fill", "profile": "person.crop.circle.fill"][rawValue]! }
}

/// Все экраны, на которые можно перейти внутри вкладки
enum Route: Hashable {
    case listing(String)
    case store(String)
    case dashboard(String)
    case members(String)
    case storeSettings(String)
    case storeAudit(String)
    case catalog(SearchFilter)
    case map(SearchFilter)
    case chats(storeId: String?)
    case chat(String)
    case notifications
    case compare
    case myListings
    case settings
    case createStore
    case history
    case editListing(String)
    case notificationSettings
    case checklist(String, String)
    case costs(String, String)
    case storeChatSettings(String)
    case storeImport(String)
}

@MainActor
@Observable
final class AppState {
    enum Phase: Equatable { case launching, needsServer, signedOut, ready, locked }

    var phase: Phase = .launching
    var me: Me?
    var tab: AppTab = .home
    var paths: [AppTab: [Route]] = [:]
    var badges = Badges(notifications: 0, messages: 0)
    var toast: String?
    var favoriteIds: Set<String> = []
    private(set) var compareIds: [String] = UserDefaults.standard.stringArray(forKey: "am_compare") ?? []
    /// Магазин, от имени которого сейчас работает продавец (переключатель магазинов)
    private(set) var activeStoreId: String? = UserDefaults.standard.string(forKey: "am_active_store")

    func selectStore(_ id: String?) {
        activeStoreId = id
        UserDefaults.standard.set(id, forKey: "am_active_store")
    }
    func setCompare(_ ids: [String]) {
        compareIds = ids
        UserDefaults.standard.set(ids, forKey: "am_compare")
    }
    var showLogin = false

    var isSignedIn: Bool { me != nil }
    var activeStore: StoreBrief? { me?.stores.first { $0.id == activeStoreId } ?? me?.stores.first }

    func path(_ t: AppTab) -> Binding<[Route]> {
        Binding(get: { self.paths[t] ?? [] }, set: { self.paths[t] = $0 })
    }
    func push(_ r: Route, in t: AppTab? = nil) {
        let target = t ?? tab
        if t != nil { tab = target }
        paths[target, default: []].append(r)
    }

    // MARK: запуск

    private var observing = false

    @MainActor
    func start() async {
        if !observing { observing = true; observeUnauthorized() }
        guard AppSettings.serverURL != nil else { phase = .needsServer; return }
        if let tg = AppSettings.devLoginTgId, API.shared.token == nil { await devLogin(tg) }
        if API.shared.token != nil {
            if let cached = DiskCache.load("me", Me.self) { me = cached }
            do { try await refreshMe() } catch let e as APIError where e.isOffline { /* работаем из кэша */ } catch {}
        }
        if AppSettings.faceIDLock && me != nil { phase = .locked } else { phase = isSignedIn ? .ready : .signedOut }
        if phase == .ready || phase == .signedOut { applyLaunchScreen() }
        Task { await refreshBadges() }
    }

    private func observeUnauthorized() {
        NotificationCenter.default.addObserver(forName: .amUnauthorized, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.me != nil else { return }
                self.signedOut()
                self.flash("Сессия истекла. Войдите снова.")
            }
        }
    }

    @MainActor
    func unlock() async {
        if await Biometrics.unlock("Вход в Автомаркет") { phase = .ready }
    }

    @MainActor
    func refreshMe() async throws {
        let m: Me = try await API.shared.get("/v1/me")
        me = m
        DiskCache.save(m, "me")
        if activeStoreId == nil || !m.stores.contains(where: { $0.id == activeStoreId }) { selectStore(m.stores.first?.id) }
        let favs: FavoritesBundle = try await API.shared.get("/v1/favorites")
        favoriteIds = Set(favs.listings.map(\.id))
    }

    @MainActor
    func refreshBadges() async {
        guard me != nil, let b: Badges = try? await API.shared.get("/v1/badges") else { WidgetBridge.publish(self); return }
        badges = b
        WidgetBridge.publish(self)
    }

    @MainActor
    func signedIn(token: String, user: Me) async {
        API.shared.token = token
        me = user
        try? await refreshMe()
        phase = .ready
        showLogin = false
        flash("Добро пожаловать, \(user.name ?? "")!")
    }

    @MainActor
    func devLogin(_ tg: Int) async {
        struct R: Decodable { let token: String; let user: Me }
        if let r: R = try? await API.shared.post("/v1/auth/dev", ["tg_id": tg, "name": "Алексей"]) {
            API.shared.token = r.token
            me = r.user
        }
    }

    @MainActor
    func logout() async {
        let _: OK? = try? await API.shared.post("/v1/auth/logout", idem: false)
        signedOut()
    }
    @MainActor
    func signedOut() {
        API.shared.token = nil
        me = nil
        favoriteIds = []
        DiskCache.clear()
        phase = .signedOut
    }

    // MARK: избранное и сравнение

    @MainActor
    func toggleFavorite(_ id: String) async {
        guard isSignedIn else { showLogin = true; return }
        let was = favoriteIds.contains(id)
        if was { favoriteIds.remove(id) } else { favoriteIds.insert(id) }
        Haptics.tap(was ? .light : .success)
        do {
            if was { let _: OK = try await API.shared.delete("/v1/favorites/\(id)") }
            else { let _: OK = try await API.shared.put("/v1/favorites/\(id)") }
            NotificationCenter.default.post(name: .amFavoritesChanged, object: nil)
        } catch {
            if was { favoriteIds.insert(id) } else { favoriteIds.remove(id) }
            flash(error.localizedDescription)
        }
    }
    func toggleCompare(_ id: String) {
        var ids = compareIds
        if let i = ids.firstIndex(of: id) { ids.remove(at: i); flash("Убрано из сравнения") }
        else if ids.count >= 5 { flash("Сравнить можно до 5 автомобилей"); return }
        else { ids.append(id); flash("Добавлено в сравнение · \(ids.count)") }
        setCompare(ids)
        Haptics.tap(.light)
    }

    func flash(_ text: String) {
        withAnimation(.snappy) { toast = text }
        let t = text
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if self?.toast == t { withAnimation(.snappy) { self?.toast = nil } }
        }
    }

    // MARK: глубокие ссылки: automarket://listing/<id>, automarket://store/<slug>, automarket://invite/<code>, automarket://favorites

    @MainActor
    func open(_ url: URL) {
        let parts = [url.host].compactMap { $0 } + url.pathComponents.filter { $0 != "/" }
        guard let kind = parts.first else { return }
        let arg = parts.count > 1 ? parts[1] : nil
        switch kind {
        case "listing": if let arg { push(.listing(arg), in: .home) }
        case "store", "s": if let arg { push(.store(arg), in: .home) }
        case "favorites": tab = .favorites
        case "sell": tab = .sell
        case "catalog", "search":
            var f = SearchFilter()
            f.query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value ?? ""
            tab = .catalog
            paths[.catalog] = f.query.isEmpty ? [] : [.catalog(f)]
        case "invite": if let arg { Task { await acceptInvite(arg) } }
        case "chat": if let arg { push(.chat(arg), in: .profile) }
        case "chats": tab = .profile; paths[.profile] = [.chats(storeId: nil)]
        default: break
        }
    }

    @MainActor
    func acceptInvite(_ code: String) async {
        guard isSignedIn else { showLogin = true; flash("Войдите, чтобы принять приглашение"); return }
        struct R: Decodable { let storeId: String; let role: String }
        do {
            let r: R = try await API.shared.post("/v1/invites/\(code)/accept")
            try? await refreshMe()
            selectStore(r.storeId)
            flash("Вы в команде магазина: \(Dict.label(Dict.roles, r.role))")
            push(.dashboard(r.storeId), in: .profile)
        } catch { flash(error.localizedDescription) }
    }

    /// Для автоматических скриншотов: открыть нужный раздел сразу при запуске
    @MainActor
    private func applyLaunchScreen() {
        guard let s = AppSettings.launchScreen else { return }
        let store = me?.stores.first?.id ?? ""
        switch s {
        case "catalog": tab = .catalog
        case "filters": tab = .catalog; UserDefaults.standard.set(true, forKey: "am_open_filters")
        case "sell": tab = .sell
        case "favorites": tab = .favorites
        case "profile": tab = .profile
        case "compare": tab = .favorites; paths[.favorites] = [.compare]
        case "map": tab = .catalog; paths[.catalog] = [.map(SearchFilter())]
        case "store": tab = .home; paths[.home] = [.store(store)]
        case "dashboard": tab = .profile; paths[.profile] = [.dashboard(store)]
        case "members": tab = .profile; paths[.profile] = [.dashboard(store), .members(store)]
        case "createstore": tab = .profile; paths[.profile] = [.createStore]
        case "chats": tab = .profile; paths[.profile] = [.chats(storeId: nil)]
        case "notifications": tab = .profile; paths[.profile] = [.notifications]
        case "settings": tab = .profile; paths[.profile] = [.settings]
        case "notifsettings": tab = .profile; paths[.profile] = [.notificationSettings]
        case "category": var f = SearchFilter(); f.bodies = ["crossover"]; tab = .home; paths[.home] = [.catalog(f)]
        case "capture": UserDefaults.standard.set(true, forKey: "am_open_capture"); tab = .sell
        case "checklist": tab = .home; paths[.home] = [.checklist("demo", "Toyota Camry, 2021")]
        case "mylistings": tab = .profile; paths[.profile] = [.myListings]
        default: tab = .home
        }
    }
}
