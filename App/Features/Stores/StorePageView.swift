import SwiftUI
import CoreImage.CIFilterBuiltins

/// Публичная витрина магазина
struct StorePageView: View {
    let id: String
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var state: Loadable<Store> = .idle
    @State private var tab = "active"
    @State private var sort = "fresh"
    @State private var cars: [ListingCard] = []
    @State private var reviews: [Review] = []
    @State private var showQR = false
    @State private var showReviews = false
    @State private var brandFilter: String?

    private let tabs = [("all", "Все"), ("active", "В наличии"), ("new", "Новые"), ("sold", "Проданные")]

    var body: some View {
        LoadableView(state: state, retry: { Task { await load() } }) {
            VStack { Rectangle().fill(.quaternary).frame(height: 220).shimmer(); SkeletonCard().padding(20) }.frame(maxHeight: .infinity, alignment: .top)
        } content: { s in
            page(s)
        }
        .appBackground()
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func page(_ s: Store) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                cover(s)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(s.name).font(.title.bold())
                        if s.verified == true { VerifiedMark().font(.title3) }
                    }
                    Text([Dict.kindLabel(s.kind), s.city].joined(separator: " · ")).foregroundStyle(.secondary)
                    if s.verification != "verified" {
                        Text(s.verification == "pending" ? "Документы на проверке" : "Магазин не проходил проверку документов").font(.caption).foregroundStyle(.tertiary)
                    }
                    if let d = s.description, !d.isEmpty { Text(d).font(.subheadline).padding(.top, 4) }
                }
                .padding(.horizontal, 20)
                stats(s)
                actions(s)
                contacts(s)
                if (s.reviewsCount ?? 0) > 0 || !reviews.isEmpty { reviewsBlock(s) }
                catalog
            }
            .padding(.bottom, 40)
        }
        .ignoresSafeArea(edges: .top)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if s.myRole != nil {
                    Button { app.push(.dashboard(s.id)) } label: { Image(systemName: "chart.bar.doc.horizontal") }.accessibilityLabel("Кабинет")
                }
                Button { showQR = true } label: { Image(systemName: "qrcode") }.accessibilityLabel("QR-код магазина")
                if let u = s.shareUrl.flatMap(URL.init(string:)) { ShareLink(item: u, subject: Text(s.name)) { Image(systemName: "square.and.arrow.up") } }
            }
        }
        .sheet(isPresented: $showQR) { StoreQRSheet(store: s).presentationDetents([.medium, .large]) }
        .sheet(isPresented: $showReviews) { ReviewsSheet(store: s, reviews: reviews) { Task { await loadReviews(s.id) } } }
    }

    private func cover(_ s: Store) -> some View {
        ZStack(alignment: .bottomLeading) {
            RemoteImage(url: API.shared.media(s.cover)) {
                ZStack { Theme.accentGradient; Image(systemName: "storefront.fill").font(.system(size: 70)).foregroundStyle(.white.opacity(0.25)) }
            }
            .frame(height: 230).frame(maxWidth: .infinity).clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom).frame(height: 230)
            Avatar(path: s.logo, name: s.name, size: 84, isStore: true)
                .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(.white, lineWidth: 3))
                .shadow(radius: 10)
                .padding(20).offset(y: 30)
        }
        .padding(.bottom, 26)
    }

    private func stats(_ s: Store) -> some View {
        HStack(spacing: 10) {
            StatTile(title: "В наличии", value: "\(s.activeCount ?? 0)", icon: "car.fill")
            StatTile(title: "Продано", value: "\(s.soldCount ?? 0)", icon: "checkmark.circle.fill", tint: Theme.success)
            Button { showReviews = true } label: {
                StatTile(title: Fmt.plural(s.reviewsCount ?? 0, "отзыв", "отзыва", "отзывов"), value: (s.rating ?? 0) > 0 ? String(format: "%.1f", s.rating ?? 0) : "—", icon: "star.fill", tint: .yellow)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
    }

    private func actions(_ s: Store) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                GlassButton(title: s.isFollowing == true ? "Вы подписаны" : "Подписаться", icon: s.isFollowing == true ? "checkmark" : "plus", style: s.isFollowing == true ? .glass : .prominent) {
                    Task { await follow(s) }
                }
                if let p = s.phone {
                    GlassButton(title: "Позвонить", icon: "phone.fill") { if let u = URL(string: "tel://\(p.filter { $0.isNumber || $0 == "+" })") { openURL(u) } }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder private func contacts(_ s: Store) -> some View {
        let sched = (s.schedule ?? [:]).sorted { $0.key < $1.key }
        if s.address != nil || !sched.isEmpty || !(s.socials ?? [:]).isEmpty || s.website != nil {
            GlassCard {
                VStack(alignment: .leading, spacing: 4) {
                    if let a = s.address {
                        Button {
                            if let lat = s.lat, let lng = s.lng, let u = URL(string: "maps://?daddr=\(lat),\(lng)") { openURL(u) }
                        } label: { InfoRow(title: "Адрес", value: a) }.buttonStyle(.plain)
                    }
                    ForEach(sched, id: \.key) { e in InfoRow(title: e.key, value: e.value) }
                    if let w = s.website, let u = URL(string: w.hasPrefix("http") ? w : "https://\(w)") { Link(destination: u) { InfoRow(title: "Сайт", value: w) } }
                    ForEach((s.socials ?? [:]).sorted { $0.key < $1.key }, id: \.key) { e in
                        if let u = URL(string: e.value.hasPrefix("http") ? e.value : "https://\(e.value)") { Link(destination: u) { InfoRow(title: e.key, value: e.value) } }
                    }
                    if let e = s.extraInfo, !e.isEmpty { Text(e).font(.footnote).foregroundStyle(.secondary).padding(.top, 6) }
                    Text("На площадке с \(Fmt.date(s.createdAt))").font(.caption).foregroundStyle(.tertiary).padding(.top, 6)
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func reviewsBlock(_ s: Store) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Отзывы", subtitle: Fmt.plural(s.reviewsCount ?? reviews.count, "отзыв", "отзыва", "отзывов")) { showReviews = true }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(reviews.prefix(6)) { r in ReviewCard(review: r).frame(width: 260) }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var catalog: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Автомобили магазина").font(.title3.bold()).padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tabs, id: \.0) { t in Chip(title: t.1, selected: tab == t.0) { tab = t.0 } }
                    Menu {
                        Picker("Сортировка", selection: $sort) { ForEach(SearchFilter.sorts, id: \.0) { Text($0.1).tag($0.0) } }
                        if !brands.isEmpty {
                            Picker("Марка", selection: $brandFilter) {
                                Text("Все марки").tag(String?.none)
                                ForEach(brands, id: \.self) { Text($0).tag(String?.some($0)) }
                            }
                        }
                    } label: {
                        Label("Сортировка", systemImage: "line.3.horizontal.decrease").font(.subheadline.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9).glassEffect(.regular.interactive(), in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
            }
            let list = brandFilter.map { b in cars.filter { $0.brand == b } } ?? cars
            if list.isEmpty {
                EmptyStateView(icon: "car", title: "Нет автомобилей", message: tab == "sold" ? "Проданных пока нет" : "В этом разделе пока пусто")
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(list) { c in Button { app.push(.listing(c.id)) } label: { AnimatedVehicleCard(car: c, layout: .row) }.buttonStyle(PressableStyle()) }
                }
                .padding(.horizontal, 20)
            }
        }
        .task(id: "\(tab)-\(sort)") { await loadCars() }
    }
    private var brands: [String] { Array(Set(cars.map(\.brand))).sorted() }

    // MARK: данные

    private func load() async {
        do {
            let s: Store = try await API.shared.get("/v1/stores/\(id)")
            withAnimation { state = .loaded(s) }
            await loadReviews(s.id)
        } catch { if state.value == nil { state = .failed(error.localizedDescription) } }
    }
    private func loadCars() async {
        let q = [URLQueryItem(name: "tab", value: tab), URLQueryItem(name: "sort", value: sort), URLQueryItem(name: "limit", value: "50")]
        if let p: Page<ListingCard> = try? await API.shared.get("/v1/stores/\(id)/listings", q) { withAnimation { cars = p.items } }
    }
    private func loadReviews(_ sid: String) async {
        if let r: Items<Review> = try? await API.shared.get("/v1/stores/\(sid)/reviews") { reviews = r.items }
    }
    private func follow(_ s: Store) async {
        guard app.isSignedIn else { app.showLogin = true; return }
        struct F: Decodable { let isFollowing: Bool }
        do {
            let f: F
            if s.isFollowing == true { f = try await API.shared.delete("/v1/stores/\(s.id)/follow") }
            else { f = try await API.shared.post("/v1/stores/\(s.id)/follow") }
            var copy = s; copy.isFollowing = f.isFollowing; copy.followersCount = (s.followersCount ?? 0) + (f.isFollowing ? 1 : -1)
            withAnimation { state = .loaded(copy) }
            Haptics.tap(.success)
        } catch { app.flash(error.localizedDescription) }
    }
}

struct ReviewCard: View {
    var review: Review
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(review.author ?? "Покупатель").font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 1) { ForEach(0..<5, id: \.self) { i in Image(systemName: i < review.rating ? "star.fill" : "star").font(.caption2).foregroundStyle(.yellow) } }
            }
            if let t = review.text, !t.isEmpty { Text(t).font(.footnote).lineLimit(4) }
            Text(Fmt.date(review.createdAt)).font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(18)
    }
}

struct ReviewsSheet: View {
    let store: Store
    let reviews: [Review]
    var reload: () -> Void
    @Environment(AppState.self) private var app
    @State private var rating = 5
    @State private var text = ""
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if store.myRole == nil && app.isSignedIn {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Оставить отзыв").font(.headline)
                                HStack { ForEach(1...5, id: \.self) { i in Button { rating = i } label: { Image(systemName: i <= rating ? "star.fill" : "star").font(.title2).foregroundStyle(.yellow) }.buttonStyle(.plain) } }
                                TextField("Как прошла сделка?", text: $text, axis: .vertical).lineLimit(2...5)
                                GlassButton(title: "Отправить", style: .prominent) { Task { await send() } }
                                Text("Отзыв можно оставить после переписки с магазином").font(.caption2).foregroundStyle(.tertiary)
                            }
                        }
                    }
                    if reviews.isEmpty { EmptyStateView(icon: "star", title: "Отзывов пока нет", message: "Станьте первым, кто оценит этот магазин.") }
                    ForEach(reviews) { ReviewCard(review: $0) }
                }
                .padding(20)
            }
            .navigationTitle("Отзывы · \(store.name)").navigationBarTitleDisplayMode(.inline)
        }
    }
    private func send() async {
        do {
            let _: OK = try await API.shared.post("/v1/reviews", ["store_id": store.id, "rating": rating, "text": text])
            text = ""; app.flash("Спасибо за отзыв!"); reload()
        } catch { app.flash(error.localizedDescription) }
    }
}

/// QR-код и ссылка магазина
struct StoreQRSheet: View {
    let store: Store
    @Environment(AppState.self) private var app
    var body: some View {
        VStack(spacing: 18) {
            Text(store.name).font(.title2.bold()).padding(.top, 24)
            if let img = qr {
                Image(uiImage: img).interpolation(.none).resizable().scaledToFit().frame(width: 220, height: 220)
                    .padding(16).background(.white, in: .rect(cornerRadius: 24))
            }
            Text(store.shareUrl ?? "").font(.footnote.monospaced()).foregroundStyle(.secondary).textSelection(.enabled)
            HStack(spacing: 10) {
                if let u = store.shareUrl.flatMap(URL.init(string:)) { ShareLink(item: u) { Label("Поделиться", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass).controlSize(.large) }
                if let img = qr {
                    Button {
                        UIImageWriteToSavedPhotosAlbum(img.withBackground(), nil, nil, nil); app.flash("QR-код сохранён в Фото")
                    } label: { Label("Сохранить", systemImage: "arrow.down.to.line").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.glassProminent).tint(Theme.accent).controlSize(.large)
                }
            }
            .padding(.horizontal, 20)
            Text("Распечатайте и разместите на площадке — покупатель отсканирует камерой и откроет витрину.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
        }
    }
    private var qr: UIImage? {
        guard let s = store.shareUrl else { return nil }
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8); f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private extension UIImage {
    func withBackground() -> UIImage {
        let pad: CGFloat = 40
        let s = CGSize(width: size.width + pad * 2, height: size.height + pad * 2)
        return UIGraphicsImageRenderer(size: s).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: s))
            draw(in: CGRect(x: pad, y: pad, width: size.width, height: size.height))
        }
    }
}
