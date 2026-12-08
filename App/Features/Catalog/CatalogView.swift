import SwiftUI

/// Каталог: поиск, категории, сортировка, фильтры, бесконечная лента, сохранение поиска
struct CatalogView: View {
    @Environment(AppState.self) private var app
    @State private var filter: SearchFilter
    let isRoot: Bool
    @State private var items: [ListingCard] = []
    @State private var cursor: String?
    @State private var total: Int?
    @State private var phase: Phase = .idle
    @State private var showFilters = false
    @State private var grid = false
    @State private var loadTask: Task<Void, Never>?
    @State private var searchText = ""
    @State private var understood: [String] = []
    @State private var showVoice = false

    enum Phase: Equatable { case idle, loading, loaded, failed(String), more }

    init(initial: SearchFilter, isRoot: Bool) {
        _filter = State(initialValue: initial)
        self.isRoot = isRoot
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
                titleRow
                Section {
                    content
                } header: {
                    controls.padding(.bottom, 4)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await reload() }
        .modifier(BottomInset(isRoot: isRoot))
        .appBackground()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showFilters) {
            FilterPanel(filter: filter) { f in filter = f }
                .presentationDetents([.large])
                .presentationBackground(.thinMaterial)
        }
        .overlay(alignment: .bottom) {
            GlassFloatingActionButton(title: "На карте", icon: "map.fill") { app.push(.map(filter)) }
                .padding(.bottom, isRoot ? 92 : 24)
        }
        .sheet(isPresented: $showVoice) { VoiceSearchSheet { t in searchText = t; Task { await smartSearch(t) } } }
        .task {
            if phase == .idle {
                searchText = filter.query
                if !isRoot, let u = UserDefaults.standard.stringArray(forKey: "am_last_understood") { understood = u; UserDefaults.standard.removeObject(forKey: "am_last_understood") }
                await reload()
            }
        }
        .onChange(of: filter) { _, _ in
            loadTask?.cancel()
            loadTask = Task { try? await Task.sleep(nanoseconds: 300_000_000); if !Task.isCancelled { await reload() } }
        }
        .onAppear {
            if UserDefaults.standard.bool(forKey: "am_open_filters") {
                UserDefaults.standard.set(false, forKey: "am_open_filters")
                showFilters = true
            }
        }
    }

    /// Компактная шапка: назад, заголовок и действия в одну строку — без пустого места сверху
    private var titleRow: some View {
        HStack(spacing: 10) {
            if !isRoot {
                GlassIconButton(icon: "chevron.left", size: 40) {
                    var p = app.paths[app.tab] ?? []; if !p.isEmpty { p.removeLast() }; app.paths[app.tab] = p
                }
                .accessibilityLabel("Назад")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(isRoot ? "Каталог" : filter.title).font(isRoot ? .largeTitle.bold() : .title3.bold()).lineLimit(1).minimumScaleFactor(0.7)
                if !isRoot, let total { Text(Fmt.plural(total, "автомобиль", "автомобиля", "автомобилей")).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 4)
            GlassIconButton(icon: grid ? "list.bullet" : "square.grid.2x2", size: 40) { withAnimation(.snappy) { grid.toggle() } }
                .accessibilityLabel(grid ? "Список" : "Плитка")
            GlassIconButton(icon: "bell.badge", size: 40) { Task { await saveSearch() } }
                .accessibilityLabel("Сохранить поиск и получать уведомления")
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
    }

    private var controls: some View {
        VStack(spacing: 10) {
            GlassSearchBar(text: $searchText, placeholder: "Марка, модель или фраза", onSubmit: { Task { await smartSearch(searchText) } }, trailing: { showFilters = true }, badge: filter.activeCount, onMic: { showVoice = true })
                .padding(.horizontal, 20)
            if !understood.isEmpty { UnderstoodBar(items: understood).padding(.horizontal, 20).transition(.opacity) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Сортировка", selection: $filter.sort) {
                            ForEach(SearchFilter.sorts, id: \.0) { Text($0.1).tag($0.0) }
                        }
                    } label: {
                        Label(SearchFilter.sorts.first { $0.0 == filter.sort }?.1 ?? "Сортировка", systemImage: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9)
                            .glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .buttonStyle(.plain)
                    ForEach(Dict.body.prefix(12), id: \.0) { b in
                        Chip(title: b.1, selected: filter.bodies.contains(b.0)) {
                            if filter.bodies.contains(b.0) { filter.bodies.remove(b.0) } else { filter.bodies.insert(b.0) }
                        }
                    }
                    if filter.activeCount > 0 {
                        Chip(title: "Сбросить", icon: "xmark") { withAnimation { let q = filter.query; filter = SearchFilter(); filter.query = q } }
                    }
                }
                .padding(.horizontal, 20)
            }
            if let total {
                Text("Найдено: \(Fmt.plural(total, "автомобиль", "автомобиля", "автомобилей"))")
                    .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                    .contentTransition(.numericText())
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 6)
        .background(AppBackground().mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)))
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .idle, .loading where items.isEmpty:
            ForEach(0..<4, id: \.self) { _ in SkeletonCard().padding(.horizontal, 20) }
        case .failed(let m) where items.isEmpty:
            ErrorStateView(message: m) { Task { await reload() } }
        default:
            if items.isEmpty {
                EmptyStateView(icon: "magnifyingglass", title: "Ничего не нашлось",
                               message: "Попробуйте убрать часть фильтров или сохраните поиск — мы сообщим, когда появится подходящий автомобиль.",
                               actionTitle: "Сохранить поиск") { Task { await saveSearch() } }
            } else if grid {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(items) { car in cell(car, layout: .grid) }
                }
                .padding(.horizontal, 16)
            } else {
                ForEach(items) { car in cell(car, layout: .large).padding(.horizontal, 20) }
            }
            if cursor != nil {
                ProgressView().frame(maxWidth: .infinity).padding()
                    .task { await loadMore() }
            }
        }
    }

    private func cell(_ car: ListingCard, layout: AnimatedVehicleCard.Layout) -> some View {
        AnimatedVehicleCard(car: car, layout: layout)
    }

    /// Разбор фразы в фильтры; если ничего не понятно — обычный текстовый поиск
    private func smartSearch(_ text: String) async {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { understood = []; var f = filter; f.query = ""; filter = f; return }
        let r = await QueryParser.resolve(q)
        var f = r.filter; f.sort = filter.sort
        withAnimation(.snappy) { understood = r.understood; filter = f }
        if !r.understood.isEmpty { searchText = "" }
        UserDefaults.standard.set(([q] + (UserDefaults.standard.stringArray(forKey: "am_search_history") ?? [])).uniqued().prefix(10).map { $0 }, forKey: "am_search_history")
    }

    private func reload() async {
        phase = .loading
        do {
            var q = filter.queryItems
            q.append(URLQueryItem(name: "count", value: "1"))
            let p: Page<ListingCard> = try await API.shared.get("/v1/listings", q)
            withAnimation(.smooth) { items = p.items; cursor = p.nextCursor; total = p.total; phase = .loaded }
        } catch is CancellationError {
        } catch { phase = .failed(error.localizedDescription) }
    }

    private func loadMore() async {
        guard let c = cursor, phase != .more else { return }
        phase = .more
        var q = filter.queryItems
        q.append(URLQueryItem(name: "cursor", value: c))
        if let p: Page<ListingCard> = try? await API.shared.get("/v1/listings", q) {
            items += p.items.filter { n in !items.contains { $0.id == n.id } }
            cursor = p.nextCursor
        } else { cursor = nil }
        phase = .loaded
    }

    private func saveSearch() async {
        guard app.isSignedIn else { app.showLogin = true; return }
        do {
            let _: IDResponse = try await API.shared.post("/v1/saved-searches", ["title": filter.title, "filter": filter.savedPayload, "notify": true])
            Haptics.tap(.success)
            app.flash("Поиск сохранён. Пришлём уведомление о новых автомобилях")
        } catch { app.flash(error.localizedDescription) }
    }
}

private struct BottomInset: ViewModifier {
    let isRoot: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if isRoot { content.tabBarInset() } else { content.safeAreaInset(edge: .bottom) { Color.clear.frame(height: 60) } }
    }
}
