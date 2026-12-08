import SwiftUI
import UIKit

// MARK: - Загрузка изображений с кэшем

@Observable
final class ImageLoader {
    static let cache = NSCache<NSURL, UIImage>()
    var image: UIImage?
    var failed = false
    private var url: URL?

    @MainActor
    func load(_ url: URL?) async {
        guard let url, url != self.url || image == nil else { return }
        self.url = url
        if let c = Self.cache.object(forKey: url as NSURL) { image = c; return }
        do {
            let (d, _) = try await URLSession.shared.data(from: url)
            // уменьшаем большие фото, чтобы не держать в памяти 12-мегапиксельные снимки
            if let img = UIImage(data: d)?.preparingThumbnail(of: CGSize(width: 1400, height: 1400)) ?? UIImage(data: d) {
                Self.cache.setObject(img, forKey: url as NSURL)
                if self.url == url { image = img }
            } else { failed = true }
        } catch { failed = true }
    }
}

/// Фото автомобиля. Если фото нет — фирменная заглушка с силуэтом (не выдаём её за реальное фото).
struct VehiclePhoto: View {
    var path: String?
    var title: String = ""
    var body: some View {
        RemoteImage(url: API.shared.media(path)) {
            PhotoPlaceholder(title: title)
        }
    }
}

struct RemoteImage<Placeholder: View>: View {
    var url: URL?
    var contentMode: ContentMode = .fill
    @ViewBuilder var placeholder: Placeholder
    @State private var loader = ImageLoader()

    var body: some View {
        ZStack {
            if let img = loader.image {
                Image(uiImage: img).resizable().aspectRatio(contentMode: contentMode).transition(.opacity)
            } else if url == nil || loader.failed {
                placeholder
            } else {
                Rectangle().fill(.quaternary).shimmer()
            }
        }
        .animation(.easeOut(duration: 0.25), value: loader.image != nil)
        .task(id: url) { await loader.load(url) }
    }
}

struct PhotoPlaceholder: View {
    var title: String
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.22), Color(white: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .bottom, startRadius: 4, endRadius: 220)
            VStack(spacing: 6) {
                Image(systemName: "car.side.fill").font(.system(size: 44, weight: .regular)).foregroundStyle(.white.opacity(0.85))
                if !title.isEmpty { Text(title).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.7)).lineLimit(1) }
                Text("Фото не добавлено").font(.caption2).foregroundStyle(.white.opacity(0.45))
            }
            .padding(8)
        }
    }
}

struct Avatar: View {
    var path: String?
    var name: String
    var size: CGFloat = 44
    var isStore = false
    var body: some View {
        RemoteImage(url: API.shared.media(path)) {
            ZStack {
                (isStore ? Theme.accentGradient : LinearGradient(colors: [.gray, Color(white: 0.3)], startPoint: .top, endPoint: .bottom))
                Text(String(name.prefix(1)).uppercased()).font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(isStore ? AnyShape(RoundedRectangle(cornerRadius: size * 0.28)) : AnyShape(Circle()))
        .accessibilityHidden(true)
    }
}

// MARK: - Карточка автомобиля

/// Карточка: листание фото прямо в ленте, наклон фото по гироскопу, оценка цены, плавный «зум» в объявление
struct AnimatedVehicleCard: View {
    enum Layout { case large, compact, grid, row }
    var car: ListingCard
    var layout: Layout = .large
    @Environment(AppState.self) private var app
    @Environment(\.heroNamespace) private var hero
    @Environment(Motion.self) private var motion
    @State private var appeared = false
    @State private var page = 0

    var body: some View {
        Group {
            switch layout {
            case .row: row
            default: tile
            }
        }
        .scaleEffect(appeared ? 1 : 0.95)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 14)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.82)) { appeared = true } }
        .contextMenu { menu } preview: { AnimatedVehicleCard(car: car, layout: .large).frame(width: 340).environment(app).environment(motion) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(car.title), \(car.year) год, \(Fmt.price(car.price)), пробег \(Fmt.km(car.mileage)), \(car.city)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
    }

    private func open() { Haptics.tap(.light); app.push(.listing(car.id)) }
    private var width: CGFloat? { layout == .compact ? 250 : nil }
    private var photoHeight: CGFloat { layout == .large ? 240 : layout == .compact ? 170 : 150 }
    private var gallery: [String?] { let p = car.photos ?? []; return p.isEmpty ? [car.cover] : p.map { Optional($0) } }

    private var tile: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .top) {
                TabView(selection: $page) {
                    ForEach(Array(gallery.enumerated()), id: \.offset) { i, url in
                        TiltImage(path: url, title: car.title).tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: photoHeight)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture(perform: open)
                .matchedTransitionSourceIfAvailable(id: car.id, ns: hero)
                LinearGradient(colors: [.black.opacity(0.35), .clear], startPoint: .top, endPoint: .center).frame(height: photoHeight).allowsHitTesting(false)
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 5) {
                        if car.isVip == true { Badge(text: "VIP", color: .purple, icon: "crown.fill") }
                        else if car.isPromoted == true { Badge(text: "ТОП", icon: "flame.fill") }
                        if let s = car.status, s == "sold" { Badge(text: "Продано", color: .gray) }
                        PriceBadge(kind: car.priceBadge)
                    }
                    Spacer()
                    VStack(spacing: 8) {
                        FavoriteButton(id: car.id)
                        CompareButton(id: car.id)
                    }
                }
                .padding(10)
                if gallery.count > 1 {
                    HStack(spacing: 4) {
                        ForEach(0..<gallery.count, id: \.self) { i in
                            Capsule().fill(.white.opacity(i == page ? 1 : 0.45)).frame(width: i == page ? 16 : 6, height: 6)
                        }
                    }
                    .animation(.snappy, value: page)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(.black.opacity(0.25), in: .capsule)
                    .frame(maxHeight: photoHeight - 10, alignment: .bottom)
                    .allowsHitTesting(false)
                }
            }
            .frame(height: photoHeight)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(car.title).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(String(car.year)).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Fmt.price(car.price)).font(.title3.bold()).foregroundStyle(Theme.accent)
                    if let d = car.priceDrop, d > 0 {
                        Label(Fmt.priceShort(d), systemImage: "arrow.down").font(.caption.weight(.bold)).foregroundStyle(Theme.success).labelStyle(.titleAndIcon)
                    }
                }
                Text(specLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse").font(.caption2)
                    Text(car.city).lineLimit(1)
                    Spacer(minLength: 4)
                    SellerTag(seller: car.seller)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            .padding(12)
            .contentShape(Rectangle())
            .onTapGesture(perform: open)
        }
        .frame(width: width)
        .background(.background.secondary)
        .clipShape(.rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom)))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
    }

    private var row: some View {
        HStack(spacing: 12) {
            VehiclePhoto(path: car.cover, title: "")
                .frame(width: 118, height: 92).clipShape(.rect(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 4) {
                Text("\(car.title), \(String(car.year))").font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text(Fmt.price(car.price)).font(.headline).foregroundStyle(Theme.accent)
                    if let d = car.priceDrop, d > 0 { Image(systemName: "arrow.down").font(.caption.bold()).foregroundStyle(Theme.success) }
                }
                Text(specLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 4) { Text(car.city); Text("·"); SellerTag(seller: car.seller) }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            FavoriteButton(id: car.id, small: true)
        }
        .padding(10)
        .background(.background.secondary, in: .rect(cornerRadius: 20))
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }

    private var specLine: String {
        [Fmt.km(car.mileage), Fmt.volume(car.engineVolume), car.powerHp.map { "\($0) л.с." },
         Dict.label(Dict.engine, car.engineType), Dict.label(Dict.transmission, car.transmission)]
            .compactMap { $0 }.filter { $0 != "—" }.joined(separator: " · ")
    }

    @ViewBuilder private var menu: some View {
        Button { open() } label: { Label("Открыть", systemImage: "arrow.up.right.square") }
        Button { Task { await app.toggleFavorite(car.id) } } label: {
            Label(app.favoriteIds.contains(car.id) ? "Убрать из избранного" : "В избранное", systemImage: "heart")
        }
        Button { app.toggleCompare(car.id) } label: {
            Label(app.compareIds.contains(car.id) ? "Убрать из сравнения" : "Сравнить", systemImage: "square.split.2x1")
        }
        if let u = URL(string: "automarket://listing/\(car.id)") { ShareLink(item: u) { Label("Поделиться", systemImage: "square.and.arrow.up") } }
    }
}

/// Оценка цены относительно похожих объявлений площадки
struct PriceBadge: View {
    var kind: String?
    var body: some View {
        switch kind {
        case "great": Badge(text: "Отличная цена", color: Theme.success, icon: "checkmark.seal.fill")
        case "good": Badge(text: "Хорошая цена", color: Color(red: 0.2, green: 0.6, blue: 0.4), icon: "hand.thumbsup.fill")
        case "high": Badge(text: "Выше рынка", color: .gray, icon: "arrow.up.right")
        default: EmptyView()
        }
    }
}

/// Фото, которое слегка смещается при наклоне телефона (параллакс по гироскопу)
struct TiltImage: View {
    var path: String?
    var title: String
    var strength: CGFloat = 10
    @Environment(Motion.self) private var motion
    var body: some View {
        GeometryReader { g in
            VehiclePhoto(path: path, title: title)
                .frame(width: g.size.width + strength * 2, height: g.size.height + strength * 2)
                .offset(x: -strength + motion.roll * strength, y: -strength + motion.pitch * strength)
                .animation(.interactiveSpring(response: 0.25, dampingFraction: 0.9), value: motion.roll)
        }
        .clipped()
    }
}

extension View {
    @ViewBuilder func matchedTransitionSourceIfAvailable(id: String, ns: Namespace.ID?) -> some View {
        if let ns { self.matchedTransitionSource(id: id, in: ns) } else { self }
    }
}

private struct HeroNamespaceKey: EnvironmentKey { static let defaultValue: Namespace.ID? = nil }
extension EnvironmentValues {
    var heroNamespace: Namespace.ID? {
        get { self[HeroNamespaceKey.self] }
        set { self[HeroNamespaceKey.self] = newValue }
    }
}

struct SellerTag: View {
    var seller: Seller
    var body: some View {
        HStack(spacing: 3) {
            if seller.verified == true { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.verified) }
            Text(seller.isStore ? seller.name : "Частник").lineLimit(1)
        }
    }
}

/// Добавить в сравнение одним нажатием прямо из ленты
struct CompareButton: View {
    var id: String
    @Environment(AppState.self) private var app
    var body: some View {
        let on = app.compareIds.contains(id)
        Button { app.toggleCompare(id) } label: {
            Image(systemName: on ? "square.split.2x1.fill" : "square.split.2x1")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(on ? Theme.accent : .white)
                .symbolEffect(.bounce, value: on)
                .frame(width: 38, height: 38).contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .accessibilityLabel(on ? "Убрать из сравнения" : "Добавить к сравнению")
    }
}

struct FavoriteButton: View {
    var id: String
    var small = false
    @Environment(AppState.self) private var app
    var body: some View {
        let on = app.favoriteIds.contains(id)
        Button { Task { await app.toggleFavorite(id) } } label: {
            Image(systemName: on ? "heart.fill" : "heart")
                .font(.system(size: small ? 17 : 16, weight: .semibold))
                .foregroundStyle(on ? Theme.accent : (small ? .secondary : .white))
                .symbolEffect(.bounce, value: on)
                .frame(width: small ? 36 : 38, height: small ? 36 : 38)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .modifier(GlassIfNeeded(enabled: !small))
        .accessibilityLabel(on ? "Убрать из избранного" : "Добавить в избранное")
    }
}
private struct GlassIfNeeded: ViewModifier {
    let enabled: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if enabled { content.glassEffect(.regular.interactive(), in: .circle) } else { content }
    }
}

// MARK: - Состояния загрузки

enum Loadable<T> {
    case idle, loading, loaded(T), failed(String)
    var value: T? { if case .loaded(let v) = self { return v }; return nil }
}

struct Shimmer: ViewModifier {
    @State private var phase: CGFloat = -1
    func body(content: Content) -> some View {
        content.overlay {
            GeometryReader { g in
                LinearGradient(colors: [.clear, .white.opacity(0.16), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.6)
                    .offset(x: phase * g.size.width * 1.6)
            }
            .mask(content)
        }
        .onAppear { withAnimation(.linear(duration: 1.3).repeatForever(autoreverses: false)) { phase = 1 } }
    }
}
extension View { func shimmer() -> some View { modifier(Shimmer()) } }

struct SkeletonCard: View {
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: 18).fill(.quaternary).frame(height: compact ? 150 : 200)
            RoundedRectangle(cornerRadius: 6).fill(.quaternary).frame(width: 160, height: 16)
            RoundedRectangle(cornerRadius: 6).fill(.quaternary).frame(width: 110, height: 20)
            RoundedRectangle(cornerRadius: 6).fill(.quaternary).frame(height: 12)
        }
        .padding(12)
        .frame(width: compact ? 230 : nil)
        .background(.background.secondary, in: .rect(cornerRadius: 22))
        .shimmer()
        .accessibilityLabel("Загрузка")
    }
}

struct EmptyStateView: View {
    var icon: String
    var title: String
    var message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 46, weight: .light)).foregroundStyle(Theme.accent.gradient)
            Text(title).font(.title3.bold()).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let actionTitle, let action {
                GlassButton(title: actionTitle, style: .prominent, fullWidth: false, action: action).padding(.top, 4)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

struct ErrorStateView: View {
    var message: String
    var retry: () -> Void
    var body: some View {
        let offline = message.contains("Нет связи")
        EmptyStateView(icon: offline ? "wifi.slash" : "exclamationmark.triangle",
                       title: offline ? "Нет подключения" : "Что-то пошло не так",
                       message: message, actionTitle: "Повторить", action: retry)
    }
}

/// Обёртка: скелетоны → контент / пусто / ошибка
struct LoadableView<T, Content: View, Skeleton: View>: View {
    var state: Loadable<T>
    var retry: () -> Void
    @ViewBuilder var skeleton: Skeleton
    @ViewBuilder var content: (T) -> Content
    var body: some View {
        switch state {
        case .idle, .loading: skeleton
        case .loaded(let v): content(v)
        case .failed(let m): ErrorStateView(message: m, retry: retry)
        }
    }
}

// MARK: - Поисковая строка

struct GlassSearchBar: View {
    @Binding var text: String
    var placeholder = "Марка, модель или год"
    var onSubmit: () -> Void = {}
    var trailing: (() -> Void)? = nil
    var trailingIcon = "slider.horizontal.3"
    var badge: Int = 0
    var onMic: (() -> Void)? = nil
    @FocusState private var focused: Bool

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(placeholder, text: $text)
                        .focused($focused)
                        .submitLabel(.search)
                        .onSubmit(onSubmit)
                        .autocorrectionDisabled()
                    if !text.isEmpty {
                        Button { text = ""; onSubmit() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).accessibilityLabel("Очистить")
                    } else if let onMic {
                        Button { Haptics.tap(.light); onMic() } label: { Image(systemName: "mic.fill").foregroundStyle(Theme.accent) }
                            .buttonStyle(.plain).accessibilityLabel("Голосовой поиск")
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 13)
                .glassEffect(.regular.interactive(), in: .capsule)
                if let trailing {
                    Button { Haptics.tap(.light); trailing() } label: {
                        Image(systemName: trailingIcon).font(.headline)
                            .frame(width: 48, height: 48)
                            .overlay(alignment: .topTrailing) {
                                if badge > 0 {
                                    Text("\(badge)").font(.caption2.bold()).foregroundStyle(.white)
                                        .frame(minWidth: 18, minHeight: 18).background(Theme.accent, in: .circle).offset(x: 2, y: -2)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("Фильтры")
                }
            }
        }
    }
}

// MARK: - Тост

struct ToastView: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.horizontal, 24)
    }
}

/// Горизонтальная лента карточек
struct CarCarousel: View {
    var cars: [ListingCard]
    var onTap: (ListingCard) -> Void
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
                ForEach(cars) { car in
                    AnimatedVehicleCard(car: car, layout: .compact)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20).padding(.vertical, 6)
        }
        .scrollTargetBehavior(.viewAligned)
    }
}

/// Лёгкое «вдавливание» при нажатии
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    /// Плавный «зум» из карточки в страницу объявления (iOS 18+)
    @ViewBuilder func zoomTransition(id: String, ns: Namespace.ID?) -> some View {
        if let ns { self.navigationTransition(.zoom(sourceID: id, in: ns)) } else { self }
    }
}
