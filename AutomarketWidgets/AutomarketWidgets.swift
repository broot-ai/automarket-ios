import WidgetKit
import SwiftUI
import ActivityKit

private let accent = Color(red: 0.93, green: 0.16, blue: 0.20)
private let green = Color(red: 0.19, green: 0.82, blue: 0.35)

// MARK: - Данные: снимок, который кладёт приложение в App Group

struct SnapEntry: TimelineEntry { let date: Date; let snap: WidgetSnapshot? }

struct SnapProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapEntry { SnapEntry(date: .now, snap: .sample) }
    func getSnapshot(in context: Context, completion: @escaping (SnapEntry) -> Void) {
        completion(SnapEntry(date: .now, snap: context.isPreview ? .sample : SharedStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapEntry>) -> Void) {
        completion(Timeline(entries: [SnapEntry(date: .now, snap: SharedStore.load())], policy: .after(.now.addingTimeInterval(1800))))
    }
}

extension WidgetSnapshot {
    /// Пример только для галереи виджетов (экран выбора), не для реальных данных
    static let sample = WidgetSnapshot(signedIn: true, name: "Алексей", favorites: [
        .init(id: "1", title: "Toyota Camry", year: 2021, price: 2_790_000, priceChange: -100_000, city: "Сургут"),
        .init(id: "2", title: "Kia Sportage", year: 2022, price: 3_150_000, priceChange: 0, city: "Сургут"),
    ], unreadMessages: 3, unreadNotifications: 1, lastChat: .init(id: "c", peer: "Марина", text: "Автомобиль ещё в продаже?", title: "Toyota Camry"), savedSearches: 2, updatedAt: .now)
}

// MARK: - Избранное: цены и их изменения

struct FavoritesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapEntry
    var body: some View {
        if let s = entry.snap, s.signedIn {
            if s.favorites.isEmpty {
                empty("heart", "Добавьте авто в избранное — здесь будут цены и снижения")
            } else if family == .systemSmall, let c = s.favorites.first {
                VStack(alignment: .leading, spacing: 4) {
                    thumb(c.id).frame(height: 62).clipShape(.rect(cornerRadius: 12))
                    Text(c.title).font(.caption.weight(.semibold)).lineLimit(1)
                    Text(SharedFormat.price(c.price)).font(.subheadline.bold()).foregroundStyle(accent).minimumScaleFactor(0.7)
                    change(c.priceChange)
                }
                .widgetURL(URL(string: "automarket://listing/\(c.id)"))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Label("Избранное", systemImage: "heart.fill").font(.caption.weight(.bold)).foregroundStyle(accent); Spacer(); Text(entry.date, style: .time).font(.caption2).foregroundStyle(.secondary) }
                    ForEach(s.favorites.prefix(family == .systemLarge ? 4 : 2)) { c in
                        Link(destination: URL(string: "automarket://listing/\(c.id)")!) {
                            HStack(spacing: 10) {
                                thumb(c.id).frame(width: family == .systemLarge ? 84 : 64, height: family == .systemLarge ? 58 : 44).clipShape(.rect(cornerRadius: 10))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(c.title), \(String(c.year))").font(.caption.weight(.semibold)).lineLimit(1)
                                    Text(SharedFormat.price(c.price)).font(.subheadline.bold())
                                }
                                Spacer(minLength: 0)
                                change(c.priceChange)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        } else { empty("person.crop.circle", "Войдите в Автомаркет, чтобы видеть избранное") }
    }
    @ViewBuilder private func change(_ d: Int) -> some View {
        if d < 0 { Label(SharedFormat.short(-d), systemImage: "arrow.down").font(.caption2.bold()).foregroundStyle(green) }
        else if d > 0 { Label(SharedFormat.short(d), systemImage: "arrow.up").font(.caption2.bold()).foregroundStyle(.secondary) }
    }
    @ViewBuilder private func thumb(_ id: String) -> some View {
        if let u = SharedStore.thumbURL(id), let img = UIImage(contentsOfFile: u.path) { Image(uiImage: img).resizable().scaledToFill() }
        else { ZStack { LinearGradient(colors: [Color(white: 0.25), Color(white: 0.1)], startPoint: .top, endPoint: .bottom); Image(systemName: "car.side.fill").foregroundStyle(.white.opacity(0.6)) } }
    }
}

// MARK: - Сообщения: непрочитанные и последний диалог

struct MessagesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapEntry
    var body: some View {
        let s = entry.snap
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) { Image(systemName: "message.fill").font(.caption); Text("\(s?.unreadMessages ?? 0)").font(.title3.bold()) }
            }
            .widgetURL(URL(string: "automarket://chats"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label("\(s?.unreadMessages ?? 0) непрочитанных", systemImage: "message.fill").font(.caption.bold())
                if let c = s?.lastChat { Text("\(c.peer): \(c.text)").font(.caption2).lineLimit(2) }
            }
            .widgetURL(URL(string: s?.lastChat.map { "automarket://chat/\($0.id)" } ?? "automarket://chats"))
        case .accessoryInline:
            Label("Автомаркет: \(s?.unreadMessages ?? 0) сообщ.", systemImage: "message.fill")
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "message.fill").foregroundStyle(accent)
                    Spacer()
                    Text("\(s?.unreadMessages ?? 0)").font(.title.bold()).contentTransition(.numericText())
                }
                Text("Сообщения").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let c = s?.lastChat {
                    Text(c.peer).font(.caption.weight(.bold)).lineLimit(1)
                    Text(c.text).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                } else if s?.signedIn != true {
                    Text("Войдите в приложение").font(.caption2).foregroundStyle(.secondary)
                } else {
                    Text("Новых диалогов нет").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .widgetURL(URL(string: s?.lastChat.map { "automarket://chat/\($0.id)" } ?? "automarket://chats"))
        }
    }
}

private func empty(_ icon: String, _ text: String) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icon).font(.title2).foregroundStyle(accent)
        Text(text).font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
}

// MARK: - Быстрые действия

struct QuickActionsView: View {
    @Environment(\.widgetFamily) private var family
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "car.side.fill").font(.title3) }
                .widgetURL(URL(string: "automarket://catalog"))
        default:
            HStack(spacing: 10) {
                tile("Поиск", "magnifyingglass", "automarket://catalog")
                tile("Продать", "plus.circle.fill", "automarket://sell")
                if family == .systemMedium {
                    tile("Чаты", "message.fill", "automarket://chats")
                    tile("Избранное", "heart.fill", "automarket://favorites")
                }
            }
        }
    }
    private func tile(_ t: String, _ icon: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(accent)
                Text(t).font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary, in: .rect(cornerRadius: 16))
        }
    }
}

struct FavoritesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutomarketFavorites", provider: SnapProvider()) { e in
            FavoritesWidgetView(entry: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Избранное")
        .description("Цены автомобилей из избранного и их снижения.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
struct MessagesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutomarketMessages", provider: SnapProvider()) { e in
            MessagesWidgetView(entry: e).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Сообщения")
        .description("Непрочитанные сообщения от продавцов и покупателей.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
struct QuickActionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutomarketQuick", provider: SnapProvider()) { _ in
            QuickActionsView().containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Быстрые действия")
        .description("Поиск, продажа, чаты и избранное в одно касание.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

// MARK: - Live Activity: осмотр автомобиля (Dynamic Island)

struct ViewingLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ViewingAttributes.self) { ctx in
            // экран блокировки
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Осмотр автомобиля", systemImage: "car.side.fill").font(.caption.bold()).foregroundStyle(accent)
                    Spacer()
                    statusText(ctx.state).font(.caption.bold())
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ctx.attributes.title).font(.headline).lineLimit(1)
                        Text(ctx.attributes.address).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    if ctx.state.at > .now {
                        Text(timerInterval: Date.now...ctx.state.at, countsDown: true).font(.title2.monospacedDigit().bold()).multilineTextAlignment(.trailing).frame(width: 96)
                    }
                }
                ProgressView(value: Double(ctx.state.checked), total: Double(max(ctx.state.total, 1))) {
                    Text("Чек-лист: \(ctx.state.checked) из \(ctx.state.total)").font(.caption2)
                }
                .tint(accent)
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.75))
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "automarket://chat/\(ctx.attributes.chatId)"))
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Image(systemName: "car.side.fill").foregroundStyle(accent)
                        Text(SharedFormat.short(ctx.attributes.price)).font(.caption2.bold())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if ctx.state.at > .now {
                        Text(timerInterval: Date.now...ctx.state.at, countsDown: true).font(.title3.monospacedDigit().bold()).multilineTextAlignment(.trailing).frame(width: 80)
                    } else { statusText(ctx.state).font(.caption.bold()) }
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(ctx.attributes.title).font(.subheadline.bold()).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(ctx.attributes.address, systemImage: "mappin.and.ellipse").font(.caption).lineLimit(1)
                        HStack(spacing: 8) {
                            ProgressView(value: Double(ctx.state.checked), total: Double(max(ctx.state.total, 1))).tint(accent)
                            Text("\(ctx.state.checked)/\(ctx.state.total)").font(.caption2.monospacedDigit())
                        }
                        HStack {
                            Link(destination: URL(string: "automarket://chat/\(ctx.attributes.chatId)")!) { Label("Чат", systemImage: "message.fill").font(.caption.bold()) }
                            Spacer()
                            if let lat = ctx.attributes.lat, let lng = ctx.attributes.lng, let u = URL(string: "maps://?daddr=\(lat),\(lng)") {
                                Link(destination: u) { Label("Маршрут", systemImage: "arrow.triangle.turn.up.right.diamond.fill").font(.caption.bold()) }
                            }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: "car.side.fill").foregroundStyle(accent)
            } compactTrailing: {
                if ctx.state.at > .now {
                    Text(timerInterval: Date.now...ctx.state.at, countsDown: true).monospacedDigit().font(.caption.bold()).frame(width: 52)
                } else { Text("\(ctx.state.checked)/\(ctx.state.total)").font(.caption.bold()) }
            } minimal: {
                Image(systemName: "car.side.fill").foregroundStyle(accent)
            }
            .widgetURL(URL(string: "automarket://chat/\(ctx.attributes.chatId)"))
        }
    }
    private func statusText(_ s: ViewingAttributes.ContentState) -> Text {
        switch s.status {
        case "done": return Text("Завершён").foregroundColor(.secondary)
        case "onsite": return Text("Идёт осмотр").foregroundColor(green)
        default: return s.at > .now ? Text("Запланирован").foregroundColor(.secondary) : Text("Пора на осмотр").foregroundColor(accent)
        }
    }
}

// MARK: - Live Activity: предложение цены

struct OfferLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: OfferAttributes.self) { ctx in
            HStack(spacing: 14) {
                Image(systemName: icon(ctx.state.status)).font(.title).foregroundStyle(color(ctx.state.status))
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.attributes.title).font(.headline).lineLimit(1)
                    Text("Ваше предложение: \(SharedFormat.price(ctx.state.amount))").font(.subheadline)
                    Text(title(ctx.state.status)).font(.caption.bold()).foregroundStyle(color(ctx.state.status))
                }
                Spacer()
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.75))
            .widgetURL(URL(string: "automarket://chat/\(ctx.attributes.chatId)"))
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: icon(ctx.state.status)).font(.title2).foregroundStyle(color(ctx.state.status)) }
                DynamicIslandExpandedRegion(.trailing) { Text(SharedFormat.short(ctx.state.amount)).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ctx.attributes.title).font(.subheadline.bold()).lineLimit(1)
                        Text("\(title(ctx.state.status)) · цена продавца \(SharedFormat.short(ctx.attributes.listingPrice))").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } compactLeading: {
                Image(systemName: "rublesign.circle.fill").foregroundStyle(accent)
            } compactTrailing: {
                Image(systemName: icon(ctx.state.status)).foregroundStyle(color(ctx.state.status))
            } minimal: {
                Image(systemName: icon(ctx.state.status)).foregroundStyle(color(ctx.state.status))
            }
            .widgetURL(URL(string: "automarket://chat/\(ctx.attributes.chatId)"))
        }
    }
    private func icon(_ s: String) -> String { s == "accepted" ? "checkmark.circle.fill" : s == "declined" ? "xmark.circle.fill" : "hourglass.circle.fill" }
    private func color(_ s: String) -> Color { s == "accepted" ? green : s == "declined" ? .gray : accent }
    private func title(_ s: String) -> String { s == "accepted" ? "Продавец принял!" : s == "declined" ? "Продавец отказал" : "Ждём ответа продавца" }
}

@main
struct AutomarketWidgetBundle: WidgetBundle {
    var body: some Widget {
        FavoritesWidget()
        MessagesWidget()
        QuickActionsWidget()
        ViewingLiveActivity()
        OfferLiveActivity()
    }
}
