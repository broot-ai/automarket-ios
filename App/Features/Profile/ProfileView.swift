import SwiftUI

struct ProfileView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if let me = app.me { header(me); modeSwitch(me); storesBlock(me); menu(me) }
                else {
                    SignInPrompt(title: "Профиль", message: "Войдите, чтобы продавать, общаться с продавцами и создать собственный автомагазин.")
                    settingsOnly
                }
            }
            .padding(.top, 8)
        }
        .tabBarInset()
        .appBackground()
        .navigationTitle("Профиль")
        .refreshable { try? await app.refreshMe(); await app.refreshBadges() }
    }

    private func header(_ me: Me) -> some View {
        HStack(spacing: 14) {
            Avatar(path: me.avatar, name: me.name ?? "?", size: 66)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(me.name ?? "Без имени").font(.title2.bold())
                    if me.identityVerified == true { VerifiedMark() }
                }
                Text([me.city, "на площадке с \(Fmt.date(me.createdAt))"].compactMap { $0 }.joined(separator: " · ")).font(.footnote).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Badge(text: planTitle(me.plan), color: .gray)
                    if let r = me.platformRole, r != "user" { Badge(text: r == "owner" ? "Владелец платформы" : r == "admin" ? "Администратор" : "Модератор", color: .purple) }
                }
            }
            Spacer()
        }
        .padding(18).glassCard()
        .padding(.horizontal, 20)
    }

    private func planTitle(_ p: String?) -> String { ["private": "Частный продавец", "pro": "Профессионал"][p ?? ""] ?? "Бесплатный тариф" }

    private func modeSwitch(_ me: Me) -> some View {
        Picker("Режим", selection: Binding(get: { me.mode ?? "buyer" }, set: { m in
            Task {
                if let u: Me = try? await API.shared.patch("/v1/me", ["mode": m]) { app.me = u }
                Haptics.tap(.select)
            }
        })) {
            Label("Покупаю", systemImage: "cart").tag("buyer")
            Label("Продаю", systemImage: "tag").tag("seller")
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 20)
    }

    @ViewBuilder private func storesBlock(_ me: Me) -> some View {
        if me.mode == "seller" || !me.stores.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Мои магазины").font(.title3.bold())
                    Spacer()
                    Button { app.push(.createStore) } label: { Label("Создать", systemImage: "plus") }.font(.subheadline.weight(.semibold))
                }
                if me.stores.isEmpty {
                    Button { app.push(.createStore) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "storefront.fill").font(.title).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Создайте свой автомагазин").font(.headline)
                                Text("Витрина, сотрудники, аналитика и заявки — для перекупщиков, площадок и салонов").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .padding(16).glassEffect(.regular.tint(Theme.accent.opacity(0.18)).interactive(), in: .rect(cornerRadius: 22))
                    }
                    .buttonStyle(.plain)
                }
                ForEach(me.stores) { s in
                    Button { app.selectStore(s.id); app.push(.dashboard(s.id)) } label: {
                        HStack(spacing: 12) {
                            Avatar(path: s.logo, name: s.name, size: 48, isStore: true)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 4) { Text(s.name).font(.headline); if s.verified == true { VerifiedMark() } }
                                Text("\(Dict.kindLabel(s.kind)) · \(Dict.label(Dict.roles, s.role))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if app.activeStoreId == s.id { Badge(text: "Активный", color: Theme.success) }
                            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                        }
                        .padding(14).glassCard(20, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func menu(_ me: Me) -> some View {
        VStack(spacing: 10) {
            group {
                item("Сообщения", "message.fill", badge: app.badges.messages) { app.push(.chats(storeId: nil)) }
                item("Уведомления", "bell.fill", badge: app.badges.notifications) { app.push(.notifications) }
                item("Настройки уведомлений", "bell.badge.fill") { app.push(.notificationSettings) }
                item("Мои объявления", "car.2.fill") { app.push(.myListings) }
                item("Избранное и поиски", "heart.fill") { app.tab = .favorites }
                item("История просмотров", "clock.fill") { app.push(.history) }
            }
            group {
                item("Личные данные и настройки", "gearshape.fill") { app.push(.settings) }
                item("Проверка личности", "person.text.rectangle.fill", trailing: me.identityVerified == true ? "Пройдена" : nil) { Task { await requestVerification() } }
                item("Поддержка", "questionmark.bubble.fill") { if let u = URL(string: "https://t.me/") { UIApplication.shared.open(u) } }
            }
            Button(role: .destructive) { Task { await app.logout() } } label: {
                Label("Выйти", systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.glass).controlSize(.large).padding(.top, 6)
        }
        .padding(.horizontal, 20)
    }

    private var settingsOnly: some View {
        group { item("Настройки", "gearshape.fill") { app.push(.settings) } }.padding(.horizontal, 20)
    }

    private func group<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(spacing: 0) { c() }.glassCard(22)
    }
    private func item(_ title: String, _ icon: String, badge: Int = 0, trailing: String? = nil, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(.light); action() } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 26)
                Text(title).foregroundStyle(.primary)
                Spacer()
                if badge > 0 { Text("\(badge)").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Theme.danger, in: .capsule) }
                if let trailing { Text(trailing).font(.caption).foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func requestVerification() async {
        guard app.me?.identityVerified != true else { return }
        do {
            let _: OK = try await API.shared.post("/v1/verification", ["kind": "identity"])
            app.flash("Заявка отправлена. Модератор свяжется с вами в чате.")
        } catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Мои объявления

struct MyListingsView: View {
    @Environment(AppState.self) private var app
    @State private var status = "active"
    @State private var state: Loadable<[ListingCard]> = .idle
    private let tabs = [("active", "Активные"), ("draft", "Черновики"), ("moderation", "Проверка"), ("unpublished", "Снятые"), ("sold", "Проданные"), ("archived", "Архив")]

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack { ForEach(tabs, id: \.0) { t in Chip(title: t.1, selected: status == t.0) { status = t.0 } } }.padding(.horizontal, 20)
                }
                LoadableView(state: state, retry: { Task { await load() } }) {
                    ForEach(0..<3, id: \.self) { _ in SkeletonCard().padding(.horizontal, 20) }
                } content: { items in
                    if items.isEmpty {
                        EmptyStateView(icon: "car", title: "Здесь пусто", message: "Объявления в этом статусе появятся здесь.", actionTitle: "Разместить автомобиль") { app.tab = .sell }
                    }
                    LazyVStack(spacing: 10) {
                        ForEach(items) { c in
                            VStack(alignment: .leading, spacing: 8) {
                                AnimatedVehicleCard(car: c, layout: .row)
                                HStack(spacing: 16) {
                                    Label("\(c.views ?? 0)", systemImage: "eye")
                                    Label("\(c.contacts ?? 0)", systemImage: "phone")
                                    Label("\(c.favorites ?? 0)", systemImage: "heart")
                                }
                                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 10)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
            .padding(.top, 8)
        }
        .appBackground()
        .navigationTitle("Мои объявления")
        .task(id: status) { await load() }
        .refreshable { await load() }
    }
    private func load() async {
        state = .loading
        do { let r: Items<ListingCard> = try await API.shared.get("/v1/me/listings", [URLQueryItem(name: "status", value: status)]); state = .loaded(r.items) }
        catch { state = .failed(error.localizedDescription) }
    }
}

// MARK: - Редактирование объявления

struct EditListingView: View {
    let id: String
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var l: ListingDetail?
    @State private var price: Int?
    @State private var mileage: Int?
    @State private var descr = ""
    @State private var city = ""
    @State private var phone = ""
    @State private var condition = "used"
    @State private var saving = false

    var body: some View {
        Form {
            if l != nil {
                Section("Цена и пробег") {
                    TextField("Цена, ₽", value: $price, format: .number).keyboardType(.numberPad)
                    TextField("Пробег, км", value: $mileage, format: .number).keyboardType(.numberPad)
                }
                Section("Состояние") { Picker("Состояние", selection: $condition) { ForEach(Dict.condition, id: \.0) { Text($0.1).tag($0.0) } } }
                Section("Описание") { TextField("Описание", text: $descr, axis: .vertical).lineLimit(4...12) }
                Section("Контакты") { TextField("Город", text: $city); TextField("Телефон", text: $phone).keyboardType(.phonePad) }
                Section { Text("Снижение цены — повод для уведомления: все, у кого автомобиль в избранном, получат push.").font(.footnote).foregroundStyle(.secondary) }
            } else { ProgressView() }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Редактирование")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { if saving { ProgressView() } else { Text("Сохранить") } }.disabled(l == nil || saving)
            }
        }
        .task {
            guard let d: ListingDetail = try? await API.shared.get("/v1/listings/\(id)") else { return }
            l = d; price = d.price; mileage = d.mileage; descr = d.description ?? ""; city = d.city; phone = d.contactPhone ?? ""; condition = d.condition ?? "used"
        }
    }
    private func save() async {
        guard let l else { return }
        saving = true; defer { saving = false }
        var body: [String: Any] = ["mileage": mileage ?? l.mileage, "description": descr, "city": city, "condition": condition, "contact_phone": phone]
        if let p = price, p != l.price { body["price"] = p }
        do {
            let _: ListingCard = try await API.shared.patch("/v1/listings/\(id)", body)
            Haptics.tap(.success); app.flash("Изменения сохранены")
            NotificationCenter.default.post(name: .amListingsChanged, object: nil)
            dismiss()
        } catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Уведомления

struct NotificationsView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<NotificationsBundle> = .idle
    var body: some View {
        ScrollView {
            LoadableView(state: state, retry: { Task { await load() } }) {
                ProgressView().padding(40)
            } content: { b in
                if b.items.isEmpty { EmptyStateView(icon: "bell.slash", title: "Уведомлений нет", message: "Здесь будут ответы продавцов, снижения цен и новые автомобили по вашим поискам.") }
                LazyVStack(spacing: 8) {
                    ForEach(b.items) { n in
                        Button { open(n) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: icon(n.kind)).font(.title3).foregroundStyle(Theme.accent).frame(width: 30)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(n.title).font(.subheadline.weight(.semibold))
                                    Text(n.body).font(.subheadline).foregroundStyle(.secondary)
                                    Text(Fmt.relative(n.createdAt)).font(.caption2).foregroundStyle(.tertiary)
                                }
                                Spacer()
                                if n.readAt == nil { Circle().fill(Theme.accent).frame(width: 8, height: 8) }
                            }
                            .padding(14).glassCard(18, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .appBackground()
        .navigationTitle("Уведомления")
        .task { await load() }
        .refreshable { await load() }
    }
    private func icon(_ k: String) -> String {
        ["message": "message.fill", "offer": "rublesign.circle.fill", "price_drop": "arrow.down.circle.fill", "saved_search": "sparkle.magnifyingglass", "moderation": "checkmark.shield.fill"][k] ?? "bell.fill"
    }
    private func open(_ n: AppNotification) {
        switch n.refType {
        case "listing": if let id = n.refId { app.push(.listing(id)) }
        case "chat": if let id = n.refId { app.push(.chat(id)) }
        case "store": if let id = n.refId { app.push(.store(id)) }
        case "search": app.tab = .favorites
        default: break
        }
    }
    private func load() async {
        do {
            let b: NotificationsBundle = try await API.shared.get("/v1/notifications")
            state = .loaded(b)
            let _: OK? = try? await API.shared.post("/v1/notifications/read", idem: false)
            await app.refreshBadges()
        } catch { state = .failed(error.localizedDescription) }
    }
}

// MARK: - Настройки

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @State private var name = ""
    @State private var city = ""
    @State private var about = ""
    @State private var faceID = AppSettings.faceIDLock
    @State private var server = AppSettings.serverURL?.absoluteString ?? ""
    @AppStorage("am_theme") private var theme = "system"

    var body: some View {
        Form {
            if app.me != nil {
                Section("Личные данные") {
                    TextField("Имя", text: $name)
                    TextField("Город", text: $city)
                    TextField("О себе", text: $about, axis: .vertical).lineLimit(2...5)
                    Button("Сохранить") { Task { await save() } }
                }
            }
            Section {
                Picker(selection: $theme) {
                    Text("Как в системе").tag("system"); Text("Тёмная").tag("dark"); Text("Светлая").tag("light")
                } label: { Label("Оформление", systemImage: "circle.lefthalf.filled") }
                Button { app.push(.notificationSettings) } label: { Label("Уведомления и Dynamic Island", systemImage: "bell.badge") }
            }
            Section("Безопасность") {
                Toggle(isOn: $faceID) { Label("Вход по Face ID", systemImage: "faceid") }
                    .disabled(!Biometrics.available)
                    .onChange(of: faceID) { _, v in AppSettings.faceIDLock = v }
                if app.me != nil {
                    Button("Выйти на всех устройствах", role: .destructive) { Task { await app.logout() } }
                }
            }
            Section {
                TextField("https://…", text: $server).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Применить адрес") {
                    if let u = URL(string: server.trimmingCharacters(in: .whitespaces)), u.scheme != nil {
                        AppSettings.serverURL = u; app.signedOut(); Task { await app.start() }
                    }
                }
            } header: { Text("Сервер") } footer: { Text("Меняйте, только если переносите площадку на другой адрес. После смены нужно войти заново.") }
            Section("О приложении") {
                InfoRow(title: "Версия", value: (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") + ")")
                Button("Очистить кэш") { DiskCache.clear(); ImageLoader.cache.removeAllObjects(); app.flash("Кэш очищен") }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Настройки")
        .onAppear { name = app.me?.name ?? ""; city = app.me?.city ?? ""; about = app.me?.about ?? "" }
    }
    private func save() async {
        do {
            let m: Me = try await API.shared.patch("/v1/me", ["name": name, "city": city, "about": about])
            app.me = m; Haptics.tap(.success); app.flash("Сохранено")
        } catch { app.flash(error.localizedDescription) }
    }
}
