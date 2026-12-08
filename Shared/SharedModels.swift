import Foundation
import ActivityKit

/// Общие данные приложения и виджетов. Передаются через App Group.
enum SharedStore {
    static let group = "group.ru.automarket.app"
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
    static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }

    static func save(_ s: WidgetSnapshot) {
        if let d = try? JSONEncoder().encode(s) { defaults.set(d, forKey: "snapshot") }
    }
    static func load() -> WidgetSnapshot? {
        guard let d = defaults.data(forKey: "snapshot") else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: d)
    }
    static func thumbURL(_ id: String) -> URL? { container?.appendingPathComponent("thumb-\(id).jpg") }
}

/// Снимок данных для виджетов: избранное с изменением цены, непрочитанные сообщения, поиски
struct WidgetSnapshot: Codable, Equatable {
    struct Car: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var year: Int
        var price: Int
        var priceChange: Int      // отрицательное — подешевел с момента добавления
        var city: String
    }
    struct Chat: Codable, Equatable { var id: String; var peer: String; var text: String; var title: String }
    var signedIn: Bool
    var name: String?
    var favorites: [Car]
    var unreadMessages: Int
    var unreadNotifications: Int
    var lastChat: Chat?
    var savedSearches: Int
    var updatedAt: Date
}

/// Live Activity: запись на осмотр автомобиля (живой таймер до встречи + прогресс чек-листа)
struct ViewingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var at: Date
        var checked: Int
        var total: Int
        var status: String   // planned, onsite, done
    }
    var listingId: String
    var chatId: String
    var title: String
    var price: Int
    var address: String
    var peerName: String
    var lat: Double?
    var lng: Double?
}

/// Live Activity: предложение цены ждёт ответа продавца
struct OfferAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var amount: Int
        var status: String   // pending, accepted, declined
    }
    var offerId: String
    var chatId: String
    var title: String
    var listingPrice: Int
}

enum SharedFormat {
    static func price(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = "\u{202F}"
        return (f.string(from: NSNumber(value: n)) ?? "\(n)") + " ₽"
    }
    static func short(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1f млн", Double(n) / 1_000_000).replacingOccurrences(of: ".", with: ",") }
        return "\(n / 1000) тыс"
    }
}
