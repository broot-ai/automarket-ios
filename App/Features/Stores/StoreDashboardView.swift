import SwiftUI
import Charts

/// Кабинет владельца/сотрудника магазина
struct StoreDashboardView: View {
    let storeId: String
    @Environment(AppState.self) private var app
    @State private var section = 0
    @State private var period = "week"
    @State private var state: Loadable<Dashboard> = .idle

    private let sections = ["Обзор", "Автомобили", "Заявки", "Аналитика", "Настройки"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(sections.indices, id: \.self) { i in Chip(title: sections[i], selected: section == i) { section = i } } }
                        .padding(.horizontal, 20)
                }
                LoadableView(state: state, retry: { Task { await load() } }) {
                    LazyVGrid(columns: [GridItem(), GridItem()], spacing: 10) { ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 20).fill(.quaternary).frame(height: 100).shimmer() } }.padding(.horizontal, 20)
                } content: { d in
                    switch section {
                    case 0: overview(d)
                    case 1: StoreListingsManager(storeId: storeId, dash: d)
                    case 2: StoreRequests(storeId: storeId, dash: d)
                    case 3: analytics(d)
                    default: settings(d)
                    }
                }
            }
            .padding(.top, 8).padding(.bottom, 40)
        }
        .refreshable { await load() }
        .appBackground()
        .navigationTitle(state.value?.store.name ?? "Кабинет")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { storeSwitcher }
        }
        .task(id: "\(storeId)-\(period)") { await load() }
    }

    /// Переключение между магазинами одного аккаунта
    @ViewBuilder private var storeSwitcher: some View {
        if let stores = app.me?.stores, stores.count > 1 {
            Menu {
                ForEach(stores) { s in
                    Button { app.selectStore(s.id); var p = app.paths[app.tab] ?? []; if !p.isEmpty { p[p.count - 1] = .dashboard(s.id) }; app.paths[app.tab] = p } label: {
                        Label(s.name, systemImage: s.id == storeId ? "checkmark" : "storefront")
                    }
                }
            } label: { Image(systemName: "arrow.left.arrow.right.circle") }
            .accessibilityLabel("Сменить магазин")
        }
    }

    // MARK: Обзор

    private func overview(_ d: Dashboard) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { app.push(.store(d.store.id)) } label: {
                HStack(spacing: 12) {
                    Avatar(path: d.store.logo, name: d.store.name, size: 52, isStore: true)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) { Text(d.store.name).font(.headline); if d.store.verified == true { VerifiedMark() } }
                        Text("Вы — \(Dict.label(Dict.roles, d.store.myRole).lowercased()) · тариф «\(planTitle(d.store.plan))»").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("Витрина").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
                }
                .padding(14).glassCard(20, interactive: true)
            }
            .buttonStyle(.plain).padding(.horizontal, 20)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StatTile(title: "Активные объявления", value: "\(d.counts.active)", icon: "car.fill")
                StatTile(title: "Продано всего", value: "\(d.counts.sold)", icon: "checkmark.seal.fill", tint: Theme.success)
                if d.can("can_stats") {
                    StatTile(title: "Просмотры за \(periodTitle)", value: Fmt.number(d.period.views), icon: "eye.fill", tint: .blue)
                    StatTile(title: "Обращения за \(periodTitle)", value: Fmt.number(d.period.contacts), icon: "phone.fill", tint: .teal)
                }
                StatTile(title: "В избранном у покупателей", value: "\(d.counts.favorites)", icon: "heart.fill", tint: .pink)
                StatTile(title: "Новые сообщения", value: "\(d.counts.unreadMessages)", icon: "message.fill", tint: .indigo)
                StatTile(title: "Предложения цены", value: "\(d.counts.pendingOffers)", icon: "rublesign.circle.fill", tint: .orange)
                StatTile(title: "Черновики и проверка", value: "\(d.counts.drafts + d.counts.moderation)", icon: "doc.badge.clock", tint: .gray)
            }
            .padding(.horizontal, 20)
            periodPicker
            if d.can("can_stats") && !d.chart.isEmpty { chart(d.chart).padding(.horizontal, 20) }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    if d.can("can_create") { GlassButton(title: "Добавить авто", icon: "plus", style: .prominent) { app.selectStore(storeId); app.tab = .sell } }
                    if d.can("can_chat") { GlassButton(title: "Сообщения", icon: "message") { app.push(.chats(storeId: storeId)) } }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private var periodTitle: String { ["day": "день", "week": "неделю", "month": "месяц"][period] ?? "" }
    private func planTitle(_ p: String?) -> String { ["store": "Автомобильный магазин", "showroom": "Автосалон"][p ?? ""] ?? "Бесплатный" }

    private var periodPicker: some View {
        Picker("Период", selection: $period) { Text("День").tag("day"); Text("Неделя").tag("week"); Text("Месяц").tag("month") }
            .pickerStyle(.segmented).padding(.horizontal, 20)
    }

    private func chart(_ days: [DayStat]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Динамика просмотров и обращений").font(.headline)
                Chart {
                    ForEach(days) { s in
                        BarMark(x: .value("День", s.day), y: .value("Просмотры", s.views)).foregroundStyle(by: .value("Тип", "Просмотры"))
                        LineMark(x: .value("День", s.day), y: .value("Обращения", s.contacts)).foregroundStyle(by: .value("Тип", "Обращения")).symbol(.circle)
                    }
                }
                .chartForegroundStyleScale(["Просмотры": Theme.accent.opacity(0.7), "Обращения": Color.teal])
                .chartXAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { Text(String(s.suffix(5))) } } } }
                .frame(height: 200)
            }
        }
    }

    // MARK: Аналитика

    @ViewBuilder private func analytics(_ d: Dashboard) -> some View {
        if !d.can("can_stats") {
            EmptyStateView(icon: "lock.fill", title: "Нет доступа к статистике", message: "Ваша роль в магазине не позволяет смотреть аналитику. Обратитесь к владельцу.")
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ProfitCard(storeId: storeId).padding(.horizontal, 20)
                periodPicker
                HStack(spacing: 10) {
                    StatTile(title: "Просмотры", value: Fmt.number(d.period.views), icon: "eye.fill", tint: .blue)
                    StatTile(title: "Обращения", value: Fmt.number(d.period.contacts), icon: "phone.fill", tint: .teal)
                    StatTile(title: "Конверсия", value: String(format: "%.1f%%", d.period.conversion), icon: "percent", tint: Theme.success)
                }
                .padding(.horizontal, 20)
                if d.chart.isEmpty {
                    EmptyStateView(icon: "chart.xyaxis.line", title: "Пока нет данных", message: "Статистика появится, когда покупатели начнут смотреть ваши автомобили.")
                } else { chart(d.chart).padding(.horizontal, 20) }
                if !d.top.isEmpty {
                    Text("Самые популярные объявления").font(.headline).padding(.horizontal, 20)
                    VStack(spacing: 8) {
                        ForEach(d.top) { c in
                            Button { app.push(.listing(c.id)) } label: {
                                HStack(spacing: 12) {
                                    VehiclePhoto(path: c.cover).frame(width: 70, height: 52).clipShape(.rect(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(c.title), \(String(c.year))").font(.subheadline.weight(.semibold)).lineLimit(1)
                                        Text(Fmt.price(c.price)).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Label("\(c.views ?? 0)", systemImage: "eye").font(.caption)
                                        let conv = (c.views ?? 0) > 0 ? Double(c.contacts ?? 0) / Double(c.views ?? 1) * 100 : 0
                                        Text(String(format: "%.1f%% обращений", conv)).font(.caption2).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(12).glassCard(16, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Эффективность продвижения", systemImage: "flame.fill").font(.headline)
                        Text("Продвигаемые объявления показываются выше в выдаче. Платное продвижение подключается после настройки приёма оплаты на сервере.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: Настройки

    private func settings(_ d: Dashboard) -> some View {
        VStack(spacing: 10) {
            group {
                if d.can("can_manage_store") { row("Информация о магазине", "info.circle.fill") { app.push(.storeSettings(storeId)) } }
                row("Сотрудники и роли", "person.3.fill") { app.push(.members(storeId)) }
                if d.can("can_manage_members") { row("Журнал действий", "list.bullet.clipboard.fill") { app.push(.storeAudit(storeId)) } }
                if d.can("can_manage_store") { row("Автоответы и шаблоны", "text.bubble.fill") { app.push(.storeChatSettings(storeId)) } }
                if d.can("can_create") { row("Импорт объявлений (фид Авито, CSV)", "square.and.arrow.down.on.square.fill") { app.push(.storeImport(storeId)) } }
                row("Открыть витрину", "storefront.fill") { app.push(.store(storeId)) }
            }
            if d.can("can_manage_store") {
                group {
                    row(d.store.verified == true ? "Магазин проверен" : d.store.verification == "pending" ? "Проверка документов идёт" : "Пройти проверку документов", "checkmark.seal.fill") {
                        Task { await verify(d) }
                    }
                    row("Тариф: \(planTitle(d.store.plan))", "creditcard.fill") { app.flash("Смена тарифа станет доступна после подключения приёма оплаты") }
                    row("Уведомления", "bell.badge.fill") { app.push(.settings) }
                }
            }
            if d.store.myRole != "owner" {
                Button(role: .destructive) { Task { await leave() } } label: { Label("Покинуть магазин", systemImage: "rectangle.portrait.and.arrow.right").frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.glass).controlSize(.large)
            }
        }
        .padding(.horizontal, 20)
    }

    private func group<C: View>(@ViewBuilder _ c: () -> C) -> some View { VStack(spacing: 0) { c() }.glassCard(22) }
    private func row(_ t: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 26)
                Text(t).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16).padding(.vertical, 14).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Данные

    private func load() async {
        do {
            let d: Dashboard = try await API.shared.get("/v1/stores/\(storeId)/dashboard", [URLQueryItem(name: "period", value: period)])
            withAnimation(.smooth) { state = .loaded(d) }
        } catch { state = .failed(error.localizedDescription) }
    }
    private func verify(_ d: Dashboard) async {
        guard d.store.verified != true, d.store.verification != "pending" else { return }
        let kind = ["showroom", "dealer"].contains(d.store.kind) ? "showroom" : "company"
        do {
            let _: OK = try await API.shared.post("/v1/verification", ["kind": kind, "store_id": storeId])
            app.flash("Заявка на проверку отправлена. Модератор запросит документы в чате.")
            await load()
        } catch { app.flash(error.localizedDescription) }
    }
    private func leave() async {
        guard let me = app.me else { return }
        do {
            let _: OK = try await API.shared.delete("/v1/stores/\(storeId)/members/\(me.id)")
            try? await app.refreshMe()
            app.paths[app.tab] = []
            app.flash("Вы покинули магазин")
        } catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Управление автомобилями магазина

struct StoreListingsManager: View {
    let storeId: String
    let dash: Dashboard
    @Environment(AppState.self) private var app
    @State private var status = "active"
    @State private var items: [ListingCard] = []
    @State private var members: [Member] = []
    @State private var transferFor: ListingCard?
    @State private var assignFor: ListingCard?

    private let tabs = [("active", "Активные"), ("draft", "Черновики"), ("moderation", "Проверка"), ("unpublished", "Снятые"), ("sold", "Проданные"), ("archived", "Архив")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack { ForEach(tabs, id: \.0) { t in Chip(title: t.1, selected: status == t.0) { status = t.0 } } }.padding(.horizontal, 20)
            }
            if dash.can("can_create") {
                GlassButton(title: "Добавить автомобиль", icon: "plus", style: .prominent) { app.selectStore(storeId); app.tab = .sell }.padding(.horizontal, 20)
            }
            if items.isEmpty { EmptyStateView(icon: "car", title: "Пусто", message: "Здесь появятся автомобили магазина в этом статусе.") }
            ForEach(items) { c in
                VStack(alignment: .leading, spacing: 8) {
                    AnimatedVehicleCard(car: c, layout: .row)
                    HStack(spacing: 12) {
                        Label("\(c.views ?? 0)", systemImage: "eye"); Label("\(c.contacts ?? 0)", systemImage: "phone"); Label("\(c.favorites ?? 0)", systemImage: "heart")
                        Spacer()
                        if let a = c.authorName { Text("добавил: \(a)").lineLimit(1) }
                        Menu {
                            if c.status == "active" {
                                Button { Task { await act(c, "bump") } } label: { Label("Поднять", systemImage: "arrow.up.circle") }
                                Button { Task { await act(c, "sold") } } label: { Label("Пометить проданным", systemImage: "checkmark.circle") }
                                Button { Task { await act(c, "unpublish") } } label: { Label("Снять с публикации", systemImage: "pause.circle") }
                            }
                            if ["draft", "unpublished", "rejected"].contains(c.status ?? "") { Button { Task { await act(c, "publish") } } label: { Label("Опубликовать", systemImage: "paperplane") } }
                            if ["sold", "archived"].contains(c.status ?? "") { Button { Task { await act(c, "republish") } } label: { Label("Опубликовать снова", systemImage: "arrow.clockwise") } }
                            Button { app.push(.editListing(c.id)) } label: { Label("Редактировать", systemImage: "pencil") }
                            if dash.can("can_price") { Button { app.push(.costs(c.id, c.title)) } label: { Label("Учёт затрат", systemImage: "banknote") } }
                            if dash.can("can_edit") { Button { assignFor = c } label: { Label("Передать сотруднику", systemImage: "person.crop.circle.badge.arrow.forward") } }
                            if dash.can("can_manage_store") && (app.me?.stores.count ?? 0) > 1 { Button { transferFor = c } label: { Label("Перенести в другой магазин", systemImage: "arrow.left.arrow.right") } }
                            if c.status != "archived" { Button { Task { await act(c, "archive") } } label: { Label("В архив", systemImage: "archivebox") } }
                            if dash.can("can_manage_store") { Button(role: .destructive) { Task { await remove(c) } } label: { Label("Удалить", systemImage: "trash") } }
                        } label: { Image(systemName: "ellipsis.circle.fill").font(.title3).foregroundStyle(Theme.accent) }
                    }
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                }
                .padding(.horizontal, 20)
            }
        }
        .task(id: status) { await load() }
        .confirmationDialog("Перенести в магазин", isPresented: Binding(get: { transferFor != nil }, set: { if !$0 { transferFor = nil } })) {
            ForEach((app.me?.stores ?? []).filter { $0.id != storeId }) { s in Button(s.name) { Task { await transfer(s.id) } } }
            Button("В личный профиль") { Task { await transfer(nil) } }
        }
        .confirmationDialog("Передать сотруднику", isPresented: Binding(get: { assignFor != nil }, set: { if !$0 { assignFor = nil } })) {
            ForEach(members) { m in Button("\(m.name ?? "Сотрудник") · \(Dict.label(Dict.roles, m.role))") { Task { await assign(m.userId) } } }
        }
    }

    private func load() async {
        if let r: Items<ListingCard> = try? await API.shared.get("/v1/stores/\(storeId)/manage/listings", [URLQueryItem(name: "status", value: status)]) { withAnimation { items = r.items } }
        if members.isEmpty, let m: MembersBundle = try? await API.shared.get("/v1/stores/\(storeId)/members") { members = m.items }
    }
    private func act(_ c: ListingCard, _ a: String) async {
        do {
            if a == "bump" { let _: OK = try await API.shared.post("/v1/listings/\(c.id)/bump"); app.flash("Поднято") }
            else { let _: ListingCard = try await API.shared.post("/v1/listings/\(c.id)/status", ["action": a]); if a == "sold" { Haptics.celebrate() } }
            await load()
        } catch { app.flash(error.localizedDescription) }
    }
    private func remove(_ c: ListingCard) async {
        do { let _: OK = try await API.shared.delete("/v1/listings/\(c.id)"); await load() } catch { app.flash(error.localizedDescription) }
    }
    private func transfer(_ to: String?) async {
        guard let c = transferFor else { return }
        do { let _: ListingCard = try await API.shared.post("/v1/listings/\(c.id)/transfer", ["store_id": to as Any]); app.flash("Объявление перенесено"); await load() }
        catch { app.flash(error.localizedDescription) }
        transferFor = nil
    }
    private func assign(_ uid: String) async {
        guard let c = assignFor else { return }
        do { let _: OK = try await API.shared.post("/v1/listings/\(c.id)/assign", ["user_id": uid]); app.flash("Управление передано") }
        catch { app.flash(error.localizedDescription) }
        assignFor = nil
    }
}

// MARK: - Заявки: предложения цены и сообщения

struct StoreRequests: View {
    let storeId: String
    let dash: Dashboard
    @Environment(AppState.self) private var app
    @State private var offers: [Offer] = []
    @State private var loaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if dash.can("can_chat") {
                Button { app.push(.chats(storeId: storeId)) } label: {
                    HStack {
                        Image(systemName: "message.fill").foregroundStyle(Theme.accent)
                        Text("Сообщения покупателей").font(.headline)
                        Spacer()
                        if dash.counts.unreadMessages > 0 { Badge(text: "\(dash.counts.unreadMessages)", color: Theme.danger) }
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }
                    .padding(16).glassCard(20, interactive: true)
                }
                .buttonStyle(.plain)
                Text("Предложения цены").font(.title3.bold()).padding(.top, 6)
                if loaded && offers.isEmpty { Text("Предложений пока нет").foregroundStyle(.secondary) }
                ForEach(offers) { o in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(o.brand ?? "") \(o.model ?? ""), \(o.year.map(String.init) ?? "")").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(statusTitle(o.status)).font(.caption.weight(.bold)).foregroundStyle(o.status == "pending" ? Theme.accent : .secondary)
                        }
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.price(o.amount)).font(.title3.bold())
                            if let lp = o.listingPrice { Text("из \(Fmt.price(lp)) · −\(Int(Double(lp - o.amount) / Double(lp) * 100))%").font(.caption).foregroundStyle(.secondary) }
                        }
                        Text("\(o.buyerName ?? "Покупатель") · \(Fmt.relative(o.createdAt))").font(.caption).foregroundStyle(.secondary)
                        if o.status == "pending" && dash.can("can_price") {
                            HStack(spacing: 8) {
                                GlassButton(title: "Принять", icon: "checkmark", style: .prominent) { Task { await answer(o, "accepted") } }
                                GlassButton(title: "Отклонить", icon: "xmark") { Task { await answer(o, "declined") } }
                                if let chat = o.chatId { GlassIconButton(icon: "message") { app.push(.chat(chat)) } }
                            }
                        }
                    }
                    .padding(14).glassCard(18)
                }
            } else {
                EmptyStateView(icon: "lock.fill", title: "Нет доступа", message: "Ваша роль не позволяет общаться с покупателями.")
            }
        }
        .padding(.horizontal, 20)
        .task { await load() }
    }
    private func statusTitle(_ s: String) -> String { ["pending": "Ждёт ответа", "accepted": "Принято", "declined": "Отклонено", "withdrawn": "Отозвано", "expired": "Неактуально"][s] ?? s }
    private func load() async {
        if let r: Items<Offer> = try? await API.shared.get("/v1/stores/\(storeId)/offers") { offers = r.items }
        loaded = true
    }
    private func answer(_ o: Offer, _ a: String) async {
        do { let _: OK = try await API.shared.post("/v1/offers/\(o.id)/answer", ["answer": a]); Haptics.tap(.success); await load() }
        catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Сотрудники

struct MembersView: View {
    let storeId: String
    @Environment(AppState.self) private var app
    @State private var bundle: MembersBundle?
    @State private var invite: Invite?
    @State private var inviteRole = "seller"
    @State private var showInvite = false
    @State private var confirmRemove: Member?

    var body: some View {
        List {
            if let b = bundle {
                Section {
                    ForEach(b.items) { m in
                        HStack(spacing: 12) {
                            Avatar(path: m.avatar, name: m.name ?? "?", size: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name ?? "Сотрудник").font(.body.weight(.medium))
                                Text("\(Dict.label(Dict.roles, m.role)) · \(Fmt.plural(m.activeListings ?? 0, "объявление", "объявления", "объявлений"))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if b.canManage && m.role != "owner" && m.userId != app.me?.id {
                                Menu {
                                    ForEach(Dict.roles.filter { $0.0 != "owner" }, id: \.0) { r in
                                        Button { Task { await setRole(m, r.0) } } label: { Label(r.1, systemImage: m.role == r.0 ? "checkmark" : "person") }
                                    }
                                } label: { Image(systemName: "slider.horizontal.3") }
                            }
                        }
                        .swipeActions {
                            if b.canManage && m.role != "owner" && m.userId != app.me?.id {
                                Button("Уволить", role: .destructive) { confirmRemove = m }
                            }
                        }
                    }
                } header: { Text("Команда · \(b.items.count)") } footer: {
                    Text("Уволенный сотрудник сразу теряет доступ к магазину, а его объявления переходят владельцу.")
                }
                if b.canManage {
                    Section("Пригласить") {
                        Picker("Роль", selection: $inviteRole) {
                            Text("Продавец").tag("seller"); Text("Менеджер").tag("manager")
                            if b.myRole == "owner" { Text("Администратор").tag("admin") }
                        }
                        Button { Task { await createInvite() } } label: { Label("Создать ссылку-приглашение", systemImage: "link.badge.plus") }
                    }
                }
                Section("Права ролей") {
                    permRow("Добавление объявлений", "все роли")
                    permRow("Редактирование", "продавец — только свои")
                    permRow("Цены и предложения", "менеджер и выше")
                    permRow("Статистика", "менеджер и выше")
                    permRow("Настройки магазина", "администратор и владелец")
                    permRow("Сотрудники", "администратор и владелец")
                }
            } else { ProgressView() }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Сотрудники")
        .task { await load() }
        .sheet(isPresented: $showInvite) { if let invite { InviteSheet(invite: invite).presentationDetents([.medium]) } }
        .alert("Уволить сотрудника?", isPresented: Binding(get: { confirmRemove != nil }, set: { if !$0 { confirmRemove = nil } })) {
            Button("Уволить", role: .destructive) { if let m = confirmRemove { Task { await remove(m) } } }
            Button("Отмена", role: .cancel) {}
        } message: { Text("\(confirmRemove?.name ?? "Сотрудник") потеряет доступ к магазину. Действие попадёт в журнал.") }
    }

    private func permRow(_ a: String, _ b: String) -> some View { HStack { Text(a); Spacer(); Text(b).foregroundStyle(.secondary).font(.footnote) } }

    private func load() async { bundle = try? await API.shared.get("/v1/stores/\(storeId)/members") }
    private func createInvite() async {
        do { invite = try await API.shared.post("/v1/stores/\(storeId)/invites", ["role": inviteRole]); showInvite = true }
        catch { app.flash(error.localizedDescription) }
    }
    private func setRole(_ m: Member, _ r: String) async {
        do { let _: OK = try await API.shared.patch("/v1/stores/\(storeId)/members/\(m.userId)", ["role": r]); Haptics.tap(.success); await load() }
        catch { app.flash(error.localizedDescription) }
    }
    private func remove(_ m: Member) async {
        struct R: Decodable { let listingsReassigned: Int? }
        do {
            let r: R = try await API.shared.delete("/v1/stores/\(storeId)/members/\(m.userId)")
            app.flash("Доступ отозван. Передано объявлений: \(r.listingsReassigned ?? 0)")
            await load()
        } catch { app.flash(error.localizedDescription) }
    }
}

struct InviteSheet: View {
    let invite: Invite
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 44)).foregroundStyle(Theme.accent).padding(.top, 24)
            Text("Приглашение: \(Dict.label(Dict.roles, invite.role))").font(.title3.bold())
            Text("Отправьте ссылку сотруднику. Она действует 7 дней и сработает один раз.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text(invite.appLink).font(.footnote.monospaced()).textSelection(.enabled).padding(12).glassCard(14)
            if let u = URL(string: invite.appLink) {
                ShareLink(item: u, message: Text("Приглашаю в команду магазина в Автомаркете")) {
                    Label("Отправить", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).tint(Theme.accent).controlSize(.large)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Журнал действий магазина

struct StoreAuditView: View {
    let storeId: String
    @State private var items: [AuditEntry] = []
    @State private var error: String?
    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(Theme.danger) }
            ForEach(items) { a in
                VStack(alignment: .leading, spacing: 3) {
                    Text(title(a.action)).font(.subheadline.weight(.semibold))
                    Text("\(a.actorName ?? "—") · \(Dict.label(Dict.roles, a.actorRole)) · \(Fmt.date(a.createdAt)) \(Fmt.time(a.createdAt))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Журнал действий")
        .task {
            do { let r: Items<AuditEntry> = try await API.shared.get("/v1/stores/\(storeId)/audit"); items = r.items } catch { self.error = error.localizedDescription }
        }
    }
    private func title(_ a: String) -> String {
        ["store.create": "Магазин создан", "store.edit": "Изменена информация", "listing.create": "Добавлено объявление", "listing.edit": "Изменено объявление",
         "listing.sold": "Автомобиль продан", "listing.publish": "Опубликовано", "listing.republish": "Опубликовано снова", "listing.unpublish": "Снято с публикации",
         "listing.archive": "Перенесено в архив", "listing.delete": "Объявление удалено", "listing.bump": "Поднято", "listing.transfer": "Перенесено",
         "listing.assign": "Передано сотруднику", "member.invite": "Создано приглашение", "member.join": "Сотрудник присоединился",
         "member.role": "Изменена роль", "member.remove": "Сотрудник уволен", "member.leave": "Сотрудник ушёл", "offer.accepted": "Принято предложение цены",
         "offer.declined": "Отклонено предложение цены"][a] ?? a
    }
}
