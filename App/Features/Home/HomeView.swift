import SwiftUI

struct HomeView: View {
    @Environment(AppState.self) private var app
    @State private var state: Loadable<Home> = .idle
    @State private var search = ""
    @State private var showVoice = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                header
                GlassSearchBar(text: $search, placeholder: "Например: кроссовер до 2 млн, автомат", onSubmit: openSearch, trailing: { app.push(.map(SearchFilter())) }, trailingIcon: "map.fill", onMic: { showVoice = true })
                    .padding(.horizontal, 20)
                categories
                LoadableView(state: state, retry: { Task { await load() } }) {
                    skeleton
                } content: { home in
                    sections(home)
                }
            }
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load() }
        .tabBarInset()
        .appBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showVoice) { VoiceSearchSheet { t in search = t; openSearch() } }
        .task { if state.value == nil { await load() } }
        .onReceive(NotificationCenter.default.publisher(for: .amListingsChanged)) { _ in Task { await load() } }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(greeting).font(.subheadline).foregroundStyle(.secondary)
                Text(app.me?.name.map { "\($0.components(separatedBy: " ").first ?? $0)" } ?? "Найдём ваш автомобиль").font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer()
            GlassIconButton(icon: "message.fill") { if app.isSignedIn { app.push(.chats(storeId: nil)) } else { app.showLogin = true } }
                .overlay(alignment: .topTrailing) {
                    if app.badges.messages > 0 {
                        Text("\(min(app.badges.messages, 99))").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                            .frame(minWidth: 18, minHeight: 18).background(Theme.accent, in: .circle).offset(x: 4, y: -4)
                    }
                }
                .accessibilityLabel("Сообщения")
            GlassIconButton(icon: "bell.fill") { if app.isSignedIn { app.push(.notifications) } else { app.showLogin = true } }
                .overlay(alignment: .topTrailing) {
                    if app.badges.notifications > 0 { Circle().fill(Theme.danger).frame(width: 10, height: 10).offset(x: -6, y: 6) }
                }
        }
        .padding(.horizontal, 20)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 6 ? "Доброй ночи" : h < 12 ? "Доброе утро" : h < 18 ? "Добрый день" : "Добрый вечер"
    }

    private var categories: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Dict.body.prefix(11), id: \.0) { b in
                    Button {
                        var f = SearchFilter(); f.bodies = [b.0]
                        app.push(.catalog(f))
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: b.2).font(.system(size: 24)).foregroundStyle(Theme.accent).frame(height: 28)
                            Text(b.1).font(.caption.weight(.medium)).lineLimit(1)
                        }
                        .frame(width: 92, height: 82)
                        .glassCard(20, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                quickChip("Электро", "bolt.car.fill") { $0.engines = ["electric"] }
                quickChip("Гибриды", "leaf.fill") { $0.engines = ["hybrid"] }
            }
            .padding(.horizontal, 20).padding(.vertical, 4)
        }
    }
    private func quickChip(_ t: String, _ icon: String, _ apply: @escaping (inout SearchFilter) -> Void) -> some View {
        Button {
            var f = SearchFilter(); apply(&f); app.push(.catalog(f))
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.system(size: 24)).foregroundStyle(Theme.accent).frame(height: 28)
                Text(t).font(.caption.weight(.medium))
            }
            .frame(width: 92, height: 82).glassCard(20, interactive: true)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sections(_ h: Home) -> some View {
        let s = h.sections
        if s.fresh.isEmpty && s.recent.isEmpty {
            EmptyStateView(icon: "car.2.fill", title: "Пока нет объявлений",
                           message: "Площадка только запускается. Станьте первым продавцом — разместите автомобиль бесплатно.",
                           actionTitle: "Продать автомобиль") { app.tab = .sell }
        }
        if !s.recent.isEmpty { block("Вы недавно смотрели", nil, s.recent, nil) }
        if let ss = h.savedSearches, !ss.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Ваши поиски")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ss) { x in
                            Chip(title: x.title, icon: "clock.arrow.circlepath") { app.push(.catalog(SearchFilter(saved: x.filter ?? [:]))) }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        if !s.fresh.isEmpty { block("Новые объявления", "Только что опубликованы", s.fresh) { app.push(.catalog(SearchFilter())) } }
        if !h.brands.isEmpty { brands(h.brands) }
        if !s.nearby.isEmpty { block("Рядом с вами", h.city, s.nearby) { var f = SearchFilter(); f.city = h.city ?? ""; app.push(.catalog(f)) } }
        if !s.deals.isEmpty { block("Выгодные предложения", "Цена ниже рынка на 10% и больше", s.deals, nil) }
        if !s.premium.isEmpty { block("Премиум", "От 6 млн ₽", s.premium) { var f = SearchFilter(); f.priceFrom = 6_000_000; f.sort = "price_desc"; app.push(.catalog(f)) } }
        if !s.verified.isEmpty { block("От проверенных продавцов", "Документы проверены модерацией", s.verified) { var f = SearchFilter(); f.verifiedOnly = true; app.push(.catalog(f)) } }
        if !h.stores.isEmpty { stores(h.stores) }
        if !s.recommended.isEmpty { block("Рекомендуем", app.isSignedIn ? "На основе ваших просмотров" : "Самые просматриваемые", s.recommended, nil) }
    }

    private func block(_ title: String, _ sub: String?, _ cars: [ListingCard], _ all: (() -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title, subtitle: sub, action: all)
            CarCarousel(cars: cars) { app.push(.listing($0.id)) }
        }
    }

    private func brands(_ list: [Brand]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Популярные марки")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(list.prefix(12)) { b in
                    Button {
                        var f = SearchFilter(); f.brandIds = [b.id]; f.brandNames = [b.name]
                        app.push(.catalog(f))
                    } label: {
                        VStack(spacing: 4) {
                            Text(String(b.name.prefix(1))).font(.title2.bold()).foregroundStyle(Theme.accent)
                            Text(b.name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            Text(b.count.map { "\($0)" } ?? "").font(.caption2).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, minHeight: 78)
                        .glassCard(18, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func stores(_ list: [StoreBrief]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Популярные магазины", subtitle: "Автосалоны, площадки и перекупщики")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(list) { s in
                        Button { app.push(.store(s.id)) } label: { StoreTile(store: s) }.buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 4)
            }
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: 6).fill(.quaternary).frame(width: 180, height: 22).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) { ForEach(0..<3, id: \.self) { _ in SkeletonCard(compact: true) } }.padding(.horizontal, 20)
            }
            .disabled(true)
        }
    }

    private func load() async {
        if state.value == nil {
            if let cached = DiskCache.load("home", Home.self) { state = .loaded(cached) } else { state = .loading }
        }
        do {
            let h: Home = try await API.shared.get("/v1/home")
            withAnimation(.smooth) { state = .loaded(h) }
            DiskCache.save(h, "home")
            if AppSettings.launchScreen == "listing", let first = h.sections.fresh.first { app.push(.listing(first.id)) }
        } catch {
            if state.value == nil { state = .failed(error.localizedDescription) } else { app.flash("Показаны сохранённые данные: нет связи") }
        }
    }

    private func openSearch() {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        UserDefaults.standard.set(([q] + (UserDefaults.standard.stringArray(forKey: "am_search_history") ?? [])).uniqued().prefix(10).map { $0 }, forKey: "am_search_history")
        search = ""
        Task {
            let r = await QueryParser.resolve(q)
            UserDefaults.standard.set(r.understood, forKey: "am_last_understood")
            app.push(.catalog(r.filter))
        }
    }
}

struct StoreTile: View {
    var store: StoreBrief
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                RemoteImage(url: API.shared.media(store.cover)) { Theme.accentGradient.opacity(0.5) }
                    .frame(width: 220, height: 90).clipped()
                Avatar(path: store.logo, name: store.name, size: 46, isStore: true)
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.6), lineWidth: 2))
                    .offset(x: 12, y: 22)
            }
            .frame(width: 220, height: 90)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(store.name).font(.headline).lineLimit(1)
                    if store.verified == true { VerifiedMark() }
                }
                Text([Dict.kindLabel(store.kind), store.city].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 10) {
                    if let r = store.rating, r > 0 { Label(String(format: "%.1f", r), systemImage: "star.fill").foregroundStyle(.yellow) }
                    Label("\(store.active ?? 0) авто", systemImage: "car.fill").foregroundStyle(.secondary)
                }
                .font(.caption.weight(.medium))
            }
            .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 12)
        }
        .frame(width: 220)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.07)))
    }
}

extension Sequence where Element: Hashable {
    func uniqued() -> [Element] { var seen = Set<Element>(); return filter { seen.insert($0).inserted } }
}
