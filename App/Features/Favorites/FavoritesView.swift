import SwiftUI

struct FavoritesView: View {
    @Environment(AppState.self) private var app
    @State private var tab = 0
    @State private var state: Loadable<FavoritesBundle> = .idle
    @State private var history: [ListingCard] = []

    var body: some View {
        Group {
            if !app.isSignedIn {
                SignInPrompt(title: "Избранное", message: "Сохраняйте автомобили, магазины и поиски — мы сообщим о снижении цены и новых предложениях.", icon: "heart.text.square")
                    .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        Picker("Раздел", selection: $tab) {
                            Text("Автомобили").tag(0); Text("Магазины").tag(1); Text("Поиски").tag(2); Text("История").tag(3)
                        }
                        .pickerStyle(.segmented).padding(.horizontal, 20)
                        if !app.compareIds.isEmpty {
                            Button { app.push(.compare) } label: {
                                HStack {
                                    Image(systemName: "square.split.2x1.fill").foregroundStyle(Theme.accent)
                                    Text("Сравнение · \(Fmt.plural(app.compareIds.count, "автомобиль", "автомобиля", "автомобилей"))").font(.subheadline.weight(.semibold))
                                    Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .padding(14).glassCard(18, interactive: true)
                            }
                            .buttonStyle(.plain).padding(.horizontal, 20)
                        }
                        LoadableView(state: state, retry: { Task { await load() } }) {
                            VStack(spacing: 12) { ForEach(0..<3, id: \.self) { _ in SkeletonCard().padding(.horizontal, 20) } }
                        } content: { b in
                            switch tab {
                            case 0: cars(b.listings)
                            case 1: stores(b.stores)
                            case 2: searches(b.searches)
                            default: historyList
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .refreshable { await load() }
            }
        }
        .tabBarInset()
        .appBackground()
        .navigationTitle("Избранное")
        .task(id: app.isSignedIn) { if app.isSignedIn { await load() } }
        .onReceive(NotificationCenter.default.publisher(for: .amFavoritesChanged)) { _ in Task { await load() } }
        .onChange(of: tab) { _, t in if t == 3 { Task { await loadHistory() } } }
    }

    @ViewBuilder private func cars(_ list: [ListingCard]) -> some View {
        if list.isEmpty {
            EmptyStateView(icon: "heart", title: "Пока пусто", message: "Нажмите ♡ на карточке автомобиля, чтобы следить за ценой.", actionTitle: "Перейти в каталог") { app.tab = .catalog }
        } else {
            LazyVStack(spacing: 12) {
                ForEach(list) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        Button { app.push(.listing(c.id)) } label: { AnimatedVehicleCard(car: c, layout: .row) }.buttonStyle(PressableStyle())
                        if let was = c.priceAtAdd, was != c.price {
                            Label(was > c.price ? "Цена снизилась на \(Fmt.price(was - c.price))" : "Цена выросла на \(Fmt.price(c.price - was))",
                                  systemImage: was > c.price ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                                .font(.caption.weight(.semibold)).foregroundStyle(was > c.price ? Theme.success : Theme.warning).padding(.leading, 8)
                        }
                    }
                    .swipeActions { Button("Удалить", role: .destructive) { Task { await app.toggleFavorite(c.id) } } }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder private func stores(_ list: [StoreBrief]) -> some View {
        if list.isEmpty {
            EmptyStateView(icon: "storefront", title: "Нет подписок", message: "Подписывайтесь на магазины, чтобы первым видеть новые поступления.")
        } else {
            LazyVStack(spacing: 10) {
                ForEach(list) { s in
                    Button { app.push(.store(s.id)) } label: {
                        HStack(spacing: 12) {
                            Avatar(path: s.logo, name: s.name, size: 50, isStore: true)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) { Text(s.name).font(.headline); if s.verified == true { VerifiedMark() } }
                                Text(s.city ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let r = s.rating, r > 0 { Label(String(format: "%.1f", r), systemImage: "star.fill").font(.caption.weight(.bold)).foregroundStyle(.yellow) }
                        }
                        .padding(14).glassCard(20, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder private func searches(_ list: [SavedSearch]) -> some View {
        if list.isEmpty {
            EmptyStateView(icon: "bell.badge", title: "Нет сохранённых поисков", message: "В каталоге нажмите 🔔 — пришлём уведомление, когда появится подходящий автомобиль.")
        } else {
            LazyVStack(spacing: 10) {
                ForEach(list) { s in
                    SavedSearchRow(search: s) { Task { await load() } }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    @ViewBuilder private var historyList: some View {
        if history.isEmpty {
            EmptyStateView(icon: "clock", title: "История пуста", message: "Здесь появятся автомобили, которые вы смотрели.")
        } else {
            LazyVStack(spacing: 10) {
                ForEach(history) { c in Button { app.push(.listing(c.id)) } label: { AnimatedVehicleCard(car: c, layout: .row) }.buttonStyle(PressableStyle()) }
                Button("Очистить историю", role: .destructive) {
                    Task { let _: OK? = try? await API.shared.delete("/v1/history"); history = [] }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
        }
    }

    private func load() async {
        if state.value == nil { if let c = DiskCache.load("favorites", FavoritesBundle.self) { state = .loaded(c) } else { state = .loading } }
        do {
            let b: FavoritesBundle = try await API.shared.get("/v1/favorites")
            withAnimation { state = .loaded(b) }
            app.favoriteIds = Set(b.listings.map(\.id))
            DiskCache.save(b, "favorites")
        } catch { if state.value == nil { state = .failed(error.localizedDescription) } }
    }
    private func loadHistory() async {
        if let r: Items<ListingCard> = try? await API.shared.get("/v1/history") { history = r.items }
    }
}

struct SavedSearchRow: View {
    var search: SavedSearch
    var changed: () -> Void
    @Environment(AppState.self) private var app
    @State private var notify: Bool
    init(search: SavedSearch, changed: @escaping () -> Void) {
        self.search = search; self.changed = changed
        _notify = State(initialValue: search.notify ?? true)
    }
    var body: some View {
        HStack(spacing: 12) {
            Button { app.push(.catalog(SearchFilter(saved: search.filter ?? [:]))) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(search.title).font(.subheadline.weight(.semibold)).lineLimit(2).foregroundStyle(.primary)
                    Text("Сохранён \(Fmt.date(search.createdAt))").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Toggle("", isOn: $notify).labelsHidden().tint(Theme.accent)
                .onChange(of: notify) { _, v in Task { let _: OK? = try? await API.shared.patch("/v1/saved-searches/\(search.id)", ["notify": v]) } }
                .accessibilityLabel("Уведомления")
            Button { Task { let _: OK? = try? await API.shared.delete("/v1/saved-searches/\(search.id)"); changed() } } label: { Image(systemName: "trash").foregroundStyle(Theme.danger) }
                .buttonStyle(.plain).accessibilityLabel("Удалить поиск")
        }
        .padding(14).glassCard(18)
    }
}

struct HistoryView: View {
    @Environment(AppState.self) private var app
    @State private var items: [ListingCard] = []
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if items.isEmpty { EmptyStateView(icon: "clock", title: "История пуста", message: "Здесь появятся автомобили, которые вы смотрели.") }
                ForEach(items) { c in Button { app.push(.listing(c.id)) } label: { AnimatedVehicleCard(car: c, layout: .row) }.buttonStyle(PressableStyle()) }
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle("История просмотров")
        .task { if let r: Items<ListingCard> = try? await API.shared.get("/v1/history") { items = r.items } }
    }
}

// MARK: - Сравнение

struct CompareView: View {
    @Environment(AppState.self) private var app
    @State private var cars: [ListingDetail] = []
    @State private var loading = true
    @State private var onlyDiff = false

    private struct Row: Identifiable { let id: String; let title: String; let values: [String]; var differs: Bool { Set(values).count > 1 } }

    var body: some View {
        Group {
            if loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if cars.isEmpty {
                EmptyStateView(icon: "square.split.2x1", title: "Нечего сравнивать", message: "Добавьте автомобили через меню «⋯» на странице объявления.", actionTitle: "В каталог") { app.tab = .catalog }
            } else { table }
        }
        .appBackground()
        .navigationTitle("Сравнение")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Toggle(isOn: $onlyDiff) { Text("Различия") }.toggleStyle(.button).tint(Theme.accent)
            }
        }
        .task { await load() }
    }

    private var rows: [Row] {
        let r: [Row] = [
            Row(id: "price", title: "Цена", values: cars.map { Fmt.price($0.price) }),
            Row(id: "year", title: "Год", values: cars.map { String($0.year) }),
            Row(id: "km", title: "Пробег", values: cars.map { Fmt.km($0.mileage) }),
            Row(id: "eng", title: "Двигатель", values: cars.map { Dict.label(Dict.engine, $0.engineType) }),
            Row(id: "vol", title: "Объём", values: cars.map { Fmt.volume($0.engineVolume) ?? "—" }),
            Row(id: "hp", title: "Мощность", values: cars.map { $0.powerHp.map { "\($0) л.с." } ?? "—" }),
            Row(id: "tr", title: "Коробка", values: cars.map { Dict.label(Dict.transmission, $0.transmission) }),
            Row(id: "dr", title: "Привод", values: cars.map { Dict.label(Dict.drive, $0.drive) }),
            Row(id: "body", title: "Кузов", values: cars.map { Dict.bodyLabel($0.bodyType) }),
            Row(id: "acc", title: "0–100", values: cars.map { $0.acceleration.map { String(format: "%.1f с", $0) } ?? "—" }),
            Row(id: "fuel", title: "Расход", values: cars.map { $0.fuelConsumption.map { String(format: "%.1f л", $0) } ?? "—" }),
            Row(id: "own", title: "Владельцев", values: cars.map { $0.ownersCount.map(String.init) ?? "—" }),
            Row(id: "trim", title: "Комплектация", values: cars.map { $0.trim ?? "—" }),
            Row(id: "opt", title: "Опций", values: cars.map { "\($0.options?.count ?? 0)" }),
            Row(id: "city", title: "Город", values: cars.map { $0.city }),
            Row(id: "seller", title: "Продавец", values: cars.map { $0.seller.isStore ? $0.seller.name : "Частник" }),
        ]
        return onlyDiff ? r.filter(\.differs) : r
    }

    private var table: some View {
        ScrollView([.horizontal, .vertical]) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    Color.clear.frame(width: 110, height: 1)
                    ForEach(cars) { c in
                        VStack(alignment: .leading, spacing: 6) {
                            VehiclePhoto(path: c.photos?.first?.url ?? c.cover, title: "").frame(width: 160, height: 100).clipShape(.rect(cornerRadius: 14))
                            Text(c.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                            HStack {
                                Button("Открыть") { app.push(.listing(c.id)) }.font(.caption)
                                Spacer()
                                Button { app.setCompare(app.compareIds.filter { $0 != c.id }); cars.removeAll { $0.id == c.id } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                    .accessibilityLabel("Убрать")
                            }
                        }
                        .frame(width: 160)
                    }
                }
                .padding(.bottom, 12)
                ForEach(rows) { r in
                    HStack(spacing: 10) {
                        Text(r.title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).frame(width: 110, alignment: .leading)
                        ForEach(Array(r.values.enumerated()), id: \.offset) { i, v in
                            Text(v).font(.subheadline.weight(best(r, i) ? .bold : .regular))
                                .foregroundStyle(best(r, i) ? Theme.success : .primary)
                                .frame(width: 160, alignment: .leading)
                        }
                    }
                    .padding(.vertical, 10)
                    .background(r.differs ? Theme.accent.opacity(0.08) : .clear)
                    Divider()
                }
            }
            .padding(20)
        }
    }

    /// Подсветка лучшего значения: минимальная цена/пробег, максимальный год/мощность
    private func best(_ r: Row, _ i: Int) -> Bool {
        guard r.differs, cars.count > 1 else { return false }
        switch r.id {
        case "price": return cars[i].price == cars.map(\.price).min()
        case "km": return cars[i].mileage == cars.map(\.mileage).min()
        case "year": return cars[i].year == cars.map(\.year).max()
        case "hp": return cars[i].powerHp != nil && cars[i].powerHp == cars.compactMap(\.powerHp).max()
        default: return false
        }
    }

    private func load() async {
        var out: [ListingDetail] = []
        for id in app.compareIds {
            if let l: ListingDetail = try? await API.shared.get("/v1/listings/\(id)") { out.append(l) }
        }
        cars = out; loading = false
    }
}
