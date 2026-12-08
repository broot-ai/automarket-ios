import SwiftUI
import Charts
import AVKit

struct ListingDetailView: View {
    let id: String
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var state: Loadable<ListingDetail> = .idle
    @State private var related: SimilarBundle?
    @State private var showOffer = false
    @State private var showReport = false
    @State private var galleryIndex = 0
    @State private var fullscreen = false
    @State private var busy = false
    @State private var info: InfoItem?
    @State private var scrollY: CGFloat = 0
    @State private var showCalc = false
    @State private var showNote = false
    @State private var note = ""
    @State private var offline = false
    @State private var contract: URL?
    @Environment(\.heroNamespace) private var hero

    var body: some View {
        LoadableView(state: state, retry: { Task { await load() } }) {
            VStack(spacing: 16) {
                Rectangle().fill(.quaternary).frame(height: 320).shimmer()
                SkeletonCard().padding(.horizontal, 20)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } content: { l in
            detail(l)
        }
        .appBackground()
        .navigationBarTitleDisplayMode(.inline)
        .zoomTransition(id: id, ns: hero)
        .sheet(item: $info) { InfoSheet(item: $0) }
        .task { await load() }
        .userActivity("ru.automarket.app.listing", isActive: state.value != nil) { act in
            guard let l = state.value else { return }
            act.title = "\(l.title), \(l.year) — \(Fmt.price(l.price))"
            act.userInfo = ["id": l.id]
            act.isEligibleForSearch = true
            act.isEligibleForHandoff = true
            act.webpageURL = nil
        }
    }

    // MARK: - Экран

    private func detail(_ l: ListingDetail) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // фото «растворяется» в фоне страницы и растягивается при оттягивании вниз
                PremiumVehicleGallery(photos: l.photos ?? [], videos: l.videos ?? [], title: l.title, index: $galleryIndex, extra: max(0, -scrollY)) { fullscreen = true }
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .opacity(1 - min(0.6, max(0, scrollY) / 500))
                    .padding(.bottom, -56)
                header(l)
                if offline { Label("Нет связи — показана сохранённая версия", systemImage: "wifi.slash").font(.footnote.weight(.medium)).foregroundStyle(Theme.warning).padding(.horizontal, 20) }
                if !note.isEmpty {
                    Button { showNote = true } label: {
                        Label(note, systemImage: "note.text").font(.subheadline).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).background(Color.yellow.opacity(0.15), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain).padding(.horizontal, 20)
                }
                if l.status == "sold", let r = related, !r.similar.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Этот автомобиль уже продан", subtitle: "Посмотрите похожие — в том же ценовом диапазоне")
                        CarCarousel(cars: r.similar) { _ in }
                    }
                }
                buyerTools(l)
                if l.canManage == true { ownerPanel(l) }
                specs(l)
                if let d = l.description, !d.isEmpty { textBlock("Описание продавца", d) }
                if let o = l.options, !o.isEmpty { optionsBlock(o) }
                conditionBlock(l)
                if let h = l.serviceHistory, !h.isEmpty { serviceBlock(h) }
                if let ph = l.priceHistory, ph.count > 1 { priceChart(ph) }
                if let m = l.market { marketBlock(l, m) }
                vinBlock(l)
                sellerCard(l)
                if let r = related {
                    if !r.similar.isEmpty { VStack(alignment: .leading, spacing: 10) { SectionHeader(title: "Похожие автомобили"); CarCarousel(cars: r.similar) { app.push(.listing($0.id)) } } }
                    if !r.sellerMore.isEmpty { VStack(alignment: .leading, spacing: 10) { SectionHeader(title: l.seller.isStore ? "Ещё в магазине" : "Другие автомобили продавца"); CarCarousel(cars: r.sellerMore) { app.push(.listing($0.id)) } } }
                }
                Text("Опубликовано \(Fmt.date(l.publishedAt ?? l.createdAt)) · \(Fmt.plural(l.views ?? 0, "просмотр", "просмотра", "просмотров")) · №\(l.id.suffix(8))")
                    .font(.caption).foregroundStyle(.tertiary).padding(.horizontal, 20)
            }
            .padding(.bottom, 110)
        }
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, y in scrollY = y }
        .safeAreaInset(edge: .bottom) { if l.canManage != true && l.status == "active" { contactBar(l) } }
        .toolbar { toolbar(l) }
        .sheet(isPresented: $showOffer) { OfferSheet(listing: l).presentationDetents([.medium]) }
        .sheet(isPresented: $showCalc) { OwnershipCalculatorView(listing: l) }
        .sheet(isPresented: $showNote, onDismiss: { note = ListingNotes.get(l.id) }) { NoteSheet(id: l.id) }
        .sheet(isPresented: $showReport) { ReportSheet(targetType: "listing", targetId: l.id).presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $fullscreen) { FullscreenGallery(photos: l.photos ?? [], index: $galleryIndex) }
    }

    @ToolbarContentBuilder
    private func toolbar(_ l: ListingDetail) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            ShareLink(item: URL(string: "automarket://listing/\(l.id)")!, subject: Text(l.title), message: Text("\(l.title), \(l.year) — \(Fmt.price(l.price))")) {
                Image(systemName: "square.and.arrow.up")
            }
            Button { Task { await app.toggleFavorite(l.id) } } label: {
                Image(systemName: app.favoriteIds.contains(l.id) ? "heart.fill" : "heart").foregroundStyle(app.favoriteIds.contains(l.id) ? Theme.accent : .primary)
                    .symbolEffect(.bounce, value: app.favoriteIds.contains(l.id))
            }
            .accessibilityLabel("Избранное")
            Menu {
                Button { app.toggleCompare(l.id) } label: { Label(app.compareIds.contains(l.id) ? "Убрать из сравнения" : "Добавить к сравнению", systemImage: "square.split.2x1") }
                if !app.compareIds.isEmpty { Button { app.push(.compare) } label: { Label("Открыть сравнение (\(app.compareIds.count))", systemImage: "tablecells") } }
                Divider()
                Button(role: .destructive) { if app.isSignedIn { showReport = true } else { app.showLogin = true } } label: { Label("Пожаловаться", systemImage: "exclamationmark.bubble") }
            } label: { Image(systemName: "ellipsis") }
        }
    }

    private func header(_ l: ListingDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if l.isVip == true { Badge(text: "VIP", color: .purple, icon: "crown.fill") }
                if l.isPromoted == true { Badge(text: "ТОП", icon: "flame.fill") }
                if let s = l.status, s != "active" { Badge(text: Dict.status[s] ?? s, color: s == "sold" ? .gray : Theme.warning) }
            }
            Text("\(l.title)\(l.generation.map { " \($0)" } ?? "")").font(.title.bold())
            Text([String(l.year), l.trim].compactMap { $0 }.joined(separator: " · ")).font(.headline).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Button { info = priceInfo(l) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.price(l.price)).font(.system(size: 32, weight: .heavy)).foregroundStyle(Theme.accent).contentTransition(.numericText())
                        Image(systemName: "info.circle").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                if let ph = l.priceHistory, ph.count > 1, let first = ph.first?.price, first != l.price {
                    let diff = l.price - first
                    Label(Fmt.price(abs(diff)), systemImage: diff < 0 ? "arrow.down.right" : "arrow.up.right")
                        .font(.footnote.weight(.semibold)).foregroundStyle(diff < 0 ? Theme.success : Theme.danger)
                }
            }
            HStack(spacing: 14) {
                Label(Fmt.km(l.mileage), systemImage: "gauge.with.dots.needle.67percent")
                Label(l.city, systemImage: "mappin.and.ellipse")
                if let o = l.ownersCount { Label(Fmt.plural(o, "владелец", "владельца", "владельцев"), systemImage: "person.2") }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
    }

    private func specs(_ l: ListingDetail) -> some View {
        let items: [(String, String, String?)] = [
            ("engine", "Двигатель", [Dict.label(Dict.engine, l.engineType), Fmt.volume(l.engineVolume)].compactMap { $0 }.joined(separator: ", ")),
            ("bolt.fill", "Мощность", l.powerHp.map { "\($0) л.с." }),
            ("gearshape.2.fill", "Коробка", Dict.label(Dict.transmission, l.transmission)),
            ("steeringwheel", "Привод", Dict.label(Dict.drive, l.drive)),
            ("car.fill", "Кузов", Dict.bodyLabel(l.bodyType)),
            ("paintpalette.fill", "Цвет", l.color),
            ("fuelpump.fill", "Расход", l.fuelConsumption.map { String(format: "%.1f л/100 км", $0) }),
            ("timer", "0–100 км/ч", l.acceleration.map { String(format: "%.1f с", $0) }),
            ("door.left.hand.open", "Двери", l.doors.map(String.init)),
            ("person.3.fill", "Мест", l.seats.map(String.init)),
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text("Характеристики").font(.title3.bold())
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(items.filter { $0.2 != nil && $0.2 != "" && $0.2 != "—" }, id: \.1) { i in
                    Button { info = specInfo(l, i.0, i.1, i.2 ?? "") } label: {
                    HStack(spacing: 10) {
                        Image(systemName: i.0 == "engine" ? "engine.combustion.fill" : i.0).foregroundStyle(Theme.accent).frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(i.1).font(.caption).foregroundStyle(.secondary)
                            Text(i.2 ?? "").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12).glassCard(16, interactive: true)
                    .accessibilityElement(children: .combine)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func textBlock(_ title: String, _ text: String) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline)
                Text(text).font(.body).foregroundStyle(.primary.opacity(0.9))
            }
        }
        .padding(.horizontal, 20)
    }

    private func optionsBlock(_ o: [String]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Комплектация и оборудование").font(.headline)
                FlowLayout(spacing: 8) {
                    ForEach(o, id: \.self) { x in
                        Label(x, systemImage: "checkmark").font(.footnote).padding(.horizontal, 10).padding(.vertical, 6).background(.quaternary, in: .capsule)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func conditionBlock(_ l: ListingDetail) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 4) {
                Text("Состояние").font(.headline).padding(.bottom, 4)
                InfoRow(title: "Состояние", value: Dict.label(Dict.condition, l.condition))
                Divider()
                InfoRow(title: "Пробег", value: Fmt.km(l.mileage))
                if let o = l.ownersCount { Divider(); InfoRow(title: "Владельцев по ПТС", value: "\(o)") }
                if let r = l.region { Divider(); InfoRow(title: "Регион", value: r) }
            }
        }
        .padding(.horizontal, 20)
    }

    private func serviceBlock(_ h: [ServiceRecord]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("История обслуживания").font(.headline)
                ForEach(Array(h.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 10) {
                        Circle().fill(Theme.accent).frame(width: 8, height: 8).padding(.top, 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.work ?? "Обслуживание").font(.subheadline.weight(.medium))
                            Text([r.date, r.mileage.map { Fmt.km($0) }].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Записи внесены продавцом").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 20)
    }

    private func priceChart(_ ph: [PricePoint]) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("История цены").font(.headline)
                Chart(ph, id: \.createdAt) { p in
                    LineMark(x: .value("Дата", Date(timeIntervalSince1970: TimeInterval(p.createdAt))), y: .value("Цена", p.price))
                        .interpolationMethod(.stepEnd).foregroundStyle(Theme.accent)
                    PointMark(x: .value("Дата", Date(timeIntervalSince1970: TimeInterval(p.createdAt))), y: .value("Цена", p.price))
                        .foregroundStyle(Theme.accent)
                }
                .chartYAxis { AxisMarks { v in AxisValueLabel { if let n = v.as(Int.self) { Text(Fmt.priceShort(n)) } } } }
                .frame(height: 160)
            }
        }
        .padding(.horizontal, 20)
    }

    private func marketBlock(_ l: ListingDetail, _ m: Market) -> some View {
        let pct = m.avg > 0 ? Double(l.price - m.avg) / Double(m.avg) * 100 : 0
        let pos = m.max > m.min ? Double(l.price - m.min) / Double(m.max - m.min) : 0.5
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Цена относительно рынка").font(.headline)
                    Spacer()
                    Text(abs(pct) < 3 ? "В рынке" : pct < 0 ? "Ниже на \(Int(abs(pct)))%" : "Выше на \(Int(pct))%")
                        .font(.subheadline.weight(.bold)).foregroundStyle(pct < -3 ? Theme.success : pct > 3 ? Theme.warning : .primary)
                }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(LinearGradient(colors: [Theme.success, .yellow, Theme.danger], startPoint: .leading, endPoint: .trailing)).frame(height: 8)
                        Circle().fill(.white).frame(width: 18, height: 18).shadow(radius: 3)
                            .offset(x: max(0, min(g.size.width - 18, g.size.width * pos - 9)))
                    }
                }
                .frame(height: 18)
                HStack { Text(Fmt.priceShort(m.min)); Spacer(); Text("средняя \(Fmt.priceShort(m.avg))"); Spacer(); Text(Fmt.priceShort(m.max)) }
                    .font(.caption).foregroundStyle(.secondary)
                Text("Сравнение с \(Fmt.plural(m.count, "похожим объявлением", "похожими объявлениями", "похожими объявлениями")) той же модели ±1 год на площадке")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 20)
    }

    private func vinBlock(_ l: ListingDetail) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "doc.text.magnifyingglass").foregroundStyle(Theme.accent)
                    Text("VIN и история").font(.headline)
                }
                if let v = l.vin {
                    Text(v).font(.system(.body, design: .monospaced).weight(.semibold)).textSelection(.enabled)
                } else {
                    Text("Продавец не указал VIN").foregroundStyle(.secondary)
                }
                if l.vinCheck?.available == true {
                    Text("Доступна проверка через \(l.vinCheck?.provider ?? "партнёра"): залоги, розыск, ДТП, пробег.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Юридическая проверка (залог, розыск, ДТП) не подключена на площадке. Проверьте VIN в официальных источниках перед покупкой.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func sellerCard(_ l: ListingDetail) -> some View {
        Button {
            info = sellerInfo(l)
        } label: {
            HStack(spacing: 14) {
                Avatar(path: l.seller.avatar, name: l.seller.name, size: 56, isStore: l.seller.isStore)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(l.seller.name).font(.headline).lineLimit(1)
                        if l.seller.verified == true { VerifiedMark() }
                    }
                    Text(l.seller.isStore ? Dict.kindLabel(l.seller.kind) : "Частный продавец").font(.subheadline).foregroundStyle(.secondary)
                    if let r = l.sellerReviews, r.count > 0 {
                        Label("\(String(format: "%.1f", r.avg ?? 0)) · \(Fmt.plural(r.count, "отзыв", "отзыва", "отзывов"))", systemImage: "star.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.yellow)
                    } else {
                        Text("Пока без отзывов").font(.caption).foregroundStyle(.tertiary)
                    }
                    if l.seller.verified != true {
                        Text("Продавец не проходил проверку документов").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.up").foregroundStyle(.tertiary)
            }
            .padding(16).glassCard(22, interactive: true)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private func ownerPanel(_ l: ListingDetail) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Это ваше объявление", systemImage: "person.badge.key.fill").font(.headline)
                    Spacer()
                    Text(Dict.status[l.status ?? ""] ?? "").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
                }
                if l.duplicateOf != nil {
                    Text("Похоже, этот автомобиль уже продаётся другим продавцом — объявление проверит модератор.").font(.footnote).foregroundStyle(Theme.warning)
                }
                HStack(spacing: 10) {
                    StatTile(title: "Просмотры", value: "\(l.views ?? 0)", icon: "eye.fill")
                    StatTile(title: "В избранном", value: "\(l.favoritesCount ?? 0)", icon: "heart.fill")
                }
                GlassEffectContainer(spacing: 8) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        GlassButton(title: "Изменить", icon: "pencil") { app.push(.editListing(l.id)) }
                        GlassButton(title: "Затраты", icon: "banknote") { app.push(.costs(l.id, l.title)) }
                        if l.status == "active" {
                            GlassButton(title: "Поднять", icon: "arrow.up.circle", isLoading: busy) { Task { await bump(l) } }
                            GlassButton(title: "Продано", icon: "checkmark.circle", style: .prominent) { Task { await setStatus(l, "sold") } }
                            GlassButton(title: "Снять", icon: "pause.circle") { Task { await setStatus(l, "unpublish") } }
                        } else if ["draft", "unpublished", "rejected"].contains(l.status ?? "") {
                            GlassButton(title: "Опубликовать", icon: "paperplane", style: .prominent) { Task { await setStatus(l, "publish") } }
                        } else if ["sold", "archived"].contains(l.status ?? "") {
                            GlassButton(title: "Опубликовать снова", icon: "arrow.clockwise", style: .prominent) { Task { await setStatus(l, "republish") } }
                        }
                        if l.status != "archived" { GlassButton(title: "В архив", icon: "archivebox") { Task { await setStatus(l, "archive") } } }
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }

    private func contactBar(_ l: ListingDetail) -> some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    Task {
                        let _: OK? = try? await API.shared.post("/v1/listings/\(l.id)/contact", idem: false)
                        if let p = l.contactPhone, let u = URL(string: "tel://\(p.filter { $0.isNumber || $0 == "+" })") { openURL(u) }
                        else if !app.isSignedIn { app.showLogin = true }
                        else { app.flash("Продавец скрыл телефон — напишите в чат") }
                    }
                } label: { Image(systemName: "phone.fill").font(.title3).padding(.vertical, 4).padding(.horizontal, 6) }
                    .buttonStyle(.glass).controlSize(.large).accessibilityLabel("Позвонить")
                Button { Task { await openChat(l) } } label: { Label("Написать", systemImage: "message.fill").lineLimit(1).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.glassProminent).tint(Theme.accent).controlSize(.large)
                Button { if app.isSignedIn { showOffer = true } else { app.showLogin = true } } label: {
                    Image(systemName: "rublesign.circle.fill").font(.title2).padding(.vertical, 2)
                }
                .buttonStyle(.glass).controlSize(.large)
                .accessibilityLabel("Предложить цену")
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 6)
    }

    /// Инструменты покупателя: чек-лист осмотра, сравнение, маршрут
    private func buyerTools(_ l: ListingDetail) -> some View {
        let done = Checklist.load(l.id).count
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                tool("checklist", "Чек-лист", done > 0 ? "\(done) из \(Checklist.items.count)" : "14 пунктов") { app.push(.checklist(l.id, "\(l.title), \(l.year)")) }
                tool("square.split.2x1", app.compareIds.contains(l.id) ? "В сравнении" : "Сравнить", "\(app.compareIds.count) авто") { app.toggleCompare(l.id) }
                if let lat = l.lat, let lng = l.lng {
                    tool("map.fill", "Маршрут", l.city) { if let u = URL(string: "maps://?daddr=\(lat),\(lng)") { openURL(u) } }
                }
                tool("function", "Владение", "налог, бензин, ОСАГО") { showCalc = true }
                if let pdf = contract {
                    ShareLink(item: pdf, preview: SharePreview("Договор купли-продажи", image: Image(systemName: "doc.richtext"))) {
                        VStack(alignment: .leading, spacing: 6) {
                            Image(systemName: "doc.richtext").font(.title3).foregroundStyle(Theme.accent)
                            Text("Договор").font(.subheadline.weight(.semibold)).lineLimit(1).foregroundStyle(.primary)
                            Text("шаблон PDF").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(width: 128, alignment: .leading).padding(12).glassCard(18, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                tool("note.text", "Заметка", note.isEmpty ? "для себя" : "есть") { showNote = true }
                tool("doc.text.magnifyingglass", "Про VIN", l.vin == nil ? "не указан" : "проверка") { info = vinInfo(l) }
            }
            .padding(.horizontal, 20)
        }
    }
    private func tool(_ icon: String, _ title: String, _ sub: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(.light); action() } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon).font(.title3).foregroundStyle(Theme.accent)
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 128, alignment: .leading).padding(12).glassCard(18, interactive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Шторки с подробностями

    private func specInfo(_ l: ListingDetail, _ icon: String, _ title: String, _ value: String) -> InfoItem {
        let key: (String, String?) = {
            switch title {
            case "Коробка": return ("transmission", l.transmission)
            case "Привод": return ("drive", l.drive)
            case "Двигатель": return ("engine", l.engineType)
            case "Мощность": return ("power", nil)
            case "0–100 км/ч": return ("acceleration", nil)
            case "Расход": return ("fuel", nil)
            default: return ("other", nil)
            }
        }()
        return InfoItem(icon: icon == "engine" ? "engine.combustion.fill" : icon, title: title, value: value, text: SpecExplain.text(key.0, key.1))
    }
    private func priceInfo(_ l: ListingDetail) -> InfoItem {
        var rows: [(String, String)] = [("Цена сейчас", Fmt.price(l.price))]
        if let first = l.priceHistory?.first, first.price != l.price { rows.append(("Первая цена", Fmt.price(first.price))); rows.append(("Изменение", (l.price < first.price ? "−" : "+") + Fmt.price(abs(l.price - first.price)))) }
        if let m = l.market { rows += [("Средняя по рынку", Fmt.price(m.avg)), ("Диапазон", "\(Fmt.priceShort(m.min)) – \(Fmt.priceShort(m.max))"), ("Похожих объявлений", "\(m.count)")] }
        rows.append(("Изменений цены", "\(max(0, (l.priceHistory?.count ?? 1) - 1))"))
        let text = l.market == nil ? "Похожих объявлений этой модели пока мало, чтобы оценить цену. Сравните с другими площадками." : "Сравнение с активными объявлениями той же модели ±1 год на площадке. Оценка не учитывает состояние и комплектацию — проверяйте на осмотре."
        return InfoItem(icon: "rublesign.circle.fill", title: "Цена и рынок", value: Fmt.price(l.price), text: text, rows: rows, actionTitle: "Предложить свою цену") { if app.isSignedIn { showOffer = true } else { app.showLogin = true } }
    }
    private func sellerInfo(_ l: ListingDetail) -> InfoItem {
        var rows: [(String, String)] = [("Тип", l.seller.isStore ? Dict.kindLabel(l.seller.kind) : "Частный продавец"), ("Проверка документов", l.seller.verified == true ? "Пройдена ✓" : "Не проходил")]
        if let r = l.sellerReviews, r.count > 0 { rows.append(("Рейтинг", String(format: "%.1f из 5 · %d отз.", r.avg ?? 0, r.count))) }
        let text = l.seller.isStore
            ? "Автомобиль продаёт магазин. Вы общаетесь с командой магазина, а за сделку отвечает магазин, а не отдельный сотрудник."
            : "Автомобиль продаёт частное лицо. Попросите показать документы и проверьте, что продавец — собственник."
        return InfoItem(icon: l.seller.isStore ? "storefront.fill" : "person.fill", title: "Продавец", value: l.seller.name, text: text, rows: rows,
                        actionTitle: l.seller.isStore ? "Открыть витрину магазина" : nil) { app.push(.store(l.seller.id)) }
    }
    private func vinInfo(_ l: ListingDetail) -> InfoItem {
        var rows: [(String, String)] = []
        if let v = l.vin { rows.append(("VIN", v)); if let r = VIN.region(v) { rows.append(("Регион сборки", r)) } }
        return InfoItem(icon: "doc.text.magnifyingglass", title: "VIN и история", value: l.vin == nil ? "Не указан" : nil,
                        text: "VIN — уникальный номер кузова. По нему проверяют залоги, розыск, ограничения и ДТП. Платная проверка по базам на площадке пока не подключена — используйте Госавтоинспекцию и реестр залогов ФНП. Полный VIN продавец покажет на осмотре.", rows: rows)
    }

    // MARK: - Действия

    private func load() async {
        note = ListingNotes.get(id)
        if state.value == nil {
            if let cached = DiskCache.load("listing-\(id)", ListingDetail.self) { state = .loaded(cached) } else { state = .loading }
        }
        do {
            let l: ListingDetail = try await API.shared.get("/v1/listings/\(id)")
            withAnimation(.smooth) { state = .loaded(l); offline = false }
            // сохраняем для просмотра без интернета (избранное и недавно смотренные)
            DiskCache.save(l, "listing-\(id)")
            contract = ContractPDF.make(l)
            if l.isFavorite == true { app.favoriteIds.insert(l.id) }
            related = try? await API.shared.get("/v1/listings/\(id)/similar")
        } catch {
            if state.value == nil { state = .failed(error.localizedDescription) }
            else if (error as? APIError)?.isOffline == true { offline = true }
        }
    }
    private func openChat(_ l: ListingDetail) async {
        guard app.isSignedIn else { app.showLogin = true; return }
        do {
            let r: IDResponse = try await API.shared.post("/v1/chats", ["listing_id": l.id])
            let _: OK? = try? await API.shared.post("/v1/listings/\(l.id)/contact", idem: false)
            app.push(.chat(r.id))
        } catch { app.flash(error.localizedDescription) }
    }
    private func setStatus(_ l: ListingDetail, _ action: String) async {
        do {
            let _: ListingCard = try await API.shared.post("/v1/listings/\(l.id)/status", ["action": action])
            if action == "sold" { Haptics.celebrate(); app.flash("Поздравляем с продажей!") } else { Haptics.tap(.success) }
            NotificationCenter.default.post(name: .amListingsChanged, object: nil)
            await load()
        } catch { Haptics.tap(.error); app.flash(error.localizedDescription) }
    }
    private func bump(_ l: ListingDetail) async {
        busy = true; defer { busy = false }
        do { let _: OK = try await API.shared.post("/v1/listings/\(l.id)/bump"); app.flash("Объявление поднято в выдаче") }
        catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Галерея

struct PremiumVehicleGallery: View {
    var photos: [Photo]
    var videos: [Video]
    var title: String
    @Binding var index: Int
    var extra: CGFloat = 0
    var onOpen: () -> Void
    @State private var showVideo: Video?

    var body: some View {
        ZStack(alignment: .bottom) {
            if photos.isEmpty {
                PhotoPlaceholder(title: title)
            } else {
                TabView(selection: $index) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { i, p in
                        TiltImage(path: p.url, title: title, strength: 14)
                            .tag(i)
                            .contentShape(Rectangle())
                            .onTapGesture { onOpen() }
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            HStack {
                if !photos.isEmpty {
                    Label("\(index + 1) / \(photos.count)", systemImage: "photo.on.rectangle").font(.caption.weight(.semibold))
                        .padding(.horizontal, 12).padding(.vertical, 7).glassEffect(.regular, in: .capsule)
                }
                Spacer()
                if let v = videos.first {
                    Button { showVideo = v } label: { Label("Видео", systemImage: "play.fill").font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 7) }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .capsule)
                }
                if !photos.isEmpty {
                    Button(action: onOpen) { Image(systemName: "arrow.up.left.and.arrow.down.right").font(.caption.weight(.bold)).frame(width: 32, height: 32) }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Во весь экран")
                }
            }
            .padding(14)
            .padding(.bottom, 56)
        }
        .frame(height: 420 + extra)
        .offset(y: -extra)
        .clipped()
        .sheet(item: $showVideo) { v in
            if let u = API.shared.media(v.url) { VideoPlayer(player: AVPlayer(url: u)).ignoresSafeArea() }
        }
    }
}

struct FullscreenGallery: View {
    var photos: [Photo]
    @Binding var index: Int
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { i, p in
                    ZoomableImage(url: API.shared.media(p.url)).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            GlassIconButton(icon: "xmark") { dismiss() }.padding()
        }
        .statusBarHidden()
    }
}

struct ZoomableImage: View {
    var url: URL?
    @State private var scale: CGFloat = 1
    @State private var last: CGFloat = 1
    @State private var offset: CGSize = .zero
    var body: some View {
        RemoteImage(url: url, contentMode: .fit) { PhotoPlaceholder(title: "") }
            .scaleEffect(scale)
            .offset(offset)
            .gesture(MagnifyGesture()
                .onChanged { v in scale = max(1, min(5, last * v.magnification)) }
                .onEnded { _ in last = scale; if scale == 1 { withAnimation { offset = .zero } } })
            .simultaneousGesture(DragGesture().onChanged { v in if scale > 1 { offset = v.translation } })
            .onTapGesture(count: 2) { withAnimation(.spring) { if scale > 1 { scale = 1; last = 1; offset = .zero } else { scale = 2.5; last = 2.5 } } }
    }
}

// MARK: - Предложить цену, пожаловаться

struct OfferSheet: View {
    let listing: ListingDetail
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var amount: Int?
    @State private var comment = ""
    @State private var sending = false
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Цена продавца: \(Fmt.price(listing.price))").foregroundStyle(.secondary)
                TextField("Ваша цена, ₽", value: $amount, format: .number).keyboardType(.numberPad)
                    .font(.title2.bold()).padding(16).glassCard(18)
                HStack {
                    ForEach([3, 5, 10], id: \.self) { p in
                        Chip(title: "−\(p)%") { amount = Int(Double(listing.price) * (1 - Double(p) / 100) / 1000) * 1000 }
                    }
                }
                TextField("Комментарий (необязательно)", text: $comment, axis: .vertical).lineLimit(2...4).padding(14).glassCard(16)
                Spacer()
                GlassButton(title: "Отправить предложение", icon: "paperplane.fill", style: .prominent, isLoading: sending) { Task { await send() } }
                    .disabled((amount ?? 0) < 1000)
            }
            .padding(20)
            .navigationTitle("Предложить цену")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    private func send() async {
        sending = true; defer { sending = false }
        do {
            struct R: Decodable { let id: String; let chatId: String }
            let r: R = try await API.shared.post("/v1/listings/\(listing.id)/offers", ["amount": amount ?? 0, "comment": comment.isEmpty ? nil : comment])
            LiveActivities.startOffer(offerId: r.id, chatId: r.chatId, title: "\(listing.title), \(listing.year)", listingPrice: listing.price, amount: amount ?? 0)
            Haptics.tap(.success)
            dismiss()
            app.flash("Предложение отправлено продавцу")
            app.push(.chat(r.chatId))
        } catch { app.flash(error.localizedDescription) }
    }
}

struct ReportSheet: View {
    let targetType: String
    let targetId: String
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var reason = "fraud"
    @State private var comment = ""
    private let reasons = [("fraud", "Мошенничество"), ("wrong_info", "Неверные данные"), ("sold", "Уже продан"), ("duplicate", "Дубликат"), ("spam", "Спам"), ("offensive", "Оскорбления"), ("other", "Другое")]
    var body: some View {
        NavigationStack {
            Form {
                Picker("Причина", selection: $reason) { ForEach(reasons, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.inline)
                Section("Подробности") { TextField("Что не так?", text: $comment, axis: .vertical).lineLimit(3...6) }
            }
            .navigationTitle("Жалоба")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Отправить") {
                        Task {
                            do {
                                let _: OK = try await API.shared.post("/v1/reports", ["target_type": targetType, "target_id": targetId, "reason": reason, "comment": comment])
                                app.flash("Жалоба отправлена модераторам"); dismiss()
                            } catch { app.flash(error.localizedDescription) }
                        }
                    }
                }
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            }
        }
    }
}
