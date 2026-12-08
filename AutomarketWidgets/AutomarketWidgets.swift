import WidgetKit
import SwiftUI

// Виджеты быстрого доступа. Они не показывают данные с сервера: для этого нужен общий App Group,
// а он работает только при подписи платным аккаунтом Apple Developer (см. README).

struct QuickEntry: TimelineEntry { let date: Date }

struct QuickProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuickEntry { QuickEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (QuickEntry) -> Void) { completion(QuickEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuickEntry>) -> Void) {
        completion(Timeline(entries: [QuickEntry(date: .now)], policy: .never))
    }
}

private let accent = Color(red: 1.0, green: 0.416, blue: 0.102)

struct QuickActionsView: View {
    @Environment(\.widgetFamily) private var family
    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack { AccessoryWidgetBackground(); Image(systemName: "car.side.fill").font(.title3) }
                .widgetURL(URL(string: "automarket://catalog"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Автомаркет", systemImage: "car.side.fill").font(.headline)
                Text("Поиск автомобиля").font(.caption)
            }
            .widgetURL(URL(string: "automarket://catalog"))
        case .systemMedium:
            HStack(spacing: 10) {
                tile("Поиск", "magnifyingglass", "automarket://catalog")
                tile("Избранное", "heart.fill", "automarket://favorites")
                tile("Продать", "plus.circle.fill", "automarket://sell")
            }
        default:
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "car.side.fill").font(.title).foregroundStyle(accent)
                Spacer()
                Text("Автомаркет").font(.headline)
                Text("Найти автомобиль").font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(URL(string: "automarket://catalog"))
        }
    }
    private func tile(_ t: String, _ icon: String, _ url: String) -> some View {
        Link(destination: URL(string: url)!) {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.title2).foregroundStyle(accent)
                Text(t).font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.quaternary, in: .rect(cornerRadius: 16))
        }
    }
}

struct QuickActionsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutomarketQuick", provider: QuickProvider()) { _ in
            QuickActionsView().containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Автомаркет")
        .description("Быстрый поиск, избранное и продажа автомобиля.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

@main
struct AutomarketWidgetBundle: WidgetBundle {
    var body: some Widget { QuickActionsWidget() }
}
