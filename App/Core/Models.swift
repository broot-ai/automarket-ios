import Foundation
import CoreLocation

// Модели совпадают с ответами сервера (backend/src/worker.js). Ключи snake_case → camelCase автоматически.
// Почти все поля необязательные: приложение не падает, если сервер чего-то не прислал.

struct Seller: Codable, Hashable {
    var type: String            // "private" | "store"
    var id: String
    var name: String
    var slug: String?
    var avatar: String?
    var verified: Bool?
    var rating: Double?
    var kind: String?
    var isStore: Bool { type == "store" }
}

struct ListingCard: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var brand: String
    var model: String
    var generation: String?
    var year: Int
    var price: Int
    var mileage: Int
    var city: String
    var engineType: String?
    var engineVolume: Double?
    var powerHp: Int?
    var transmission: String?
    var drive: String?
    var bodyType: String?
    var color: String?
    var cover: String?
    var status: String?
    var seller: Seller
    var isPromoted: Bool?
    var isVip: Bool?
    var lat: Double?
    var lng: Double?
    var createdAt: Int?
    var publishedAt: Int?
    // кабинет
    var views: Int?
    var contacts: Int?
    var favorites: Int?
    var authorName: String?
    var priceAtAdd: Int?
    var photos: [String]?
    var priceDrop: Int?
    var priceBadge: String?     // great, good, fair, high

    var coordinate: CLLocationCoordinate2D? {
        guard let lat, let lng else { return nil }
        return .init(latitude: lat, longitude: lng)
    }
}

struct Photo: Codable, Hashable, Identifiable { var id: String; var url: String; var position: Int?; var isMain: Int? }
struct Video: Codable, Hashable, Identifiable { var id: String; var url: String; var duration: Int? }
struct PricePoint: Codable, Hashable { var price: Int; var createdAt: Int }
struct ServiceRecord: Codable, Hashable { var date: String?; var mileage: Int?; var work: String? }
struct Market: Codable, Hashable { var count: Int; var avg: Int; var min: Int; var max: Int }
struct ReviewStat: Codable, Hashable { var count: Int; var avg: Double? }
struct VinCheck: Codable, Hashable { var available: Bool; var provider: String? }

struct ListingDetail: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var brand: String
    var model: String
    var generation: String?
    var year: Int
    var price: Int
    var mileage: Int
    var city: String
    var region: String?
    var engineType: String?
    var engineVolume: Double?
    var powerHp: Int?
    var transmission: String?
    var drive: String?
    var bodyType: String?
    var color: String?
    var cover: String?
    var status: String?
    var seller: Seller
    var isPromoted: Bool?
    var isVip: Bool?
    var lat: Double?
    var lng: Double?
    var createdAt: Int?
    var publishedAt: Int?
    var updatedAt: Int?
    var vin: String?
    var trim: String?
    var doors: Int?
    var seats: Int?
    var fuelConsumption: Double?
    var acceleration: Double?
    var ownersCount: Int?
    var condition: String?
    var description: String?
    var options: [String]?
    var serviceHistory: [ServiceRecord]?
    var views: Int?
    var favoritesCount: Int?
    var contactPhone: String?
    var photos: [Photo]?
    var videos: [Video]?
    var priceHistory: [PricePoint]?
    var sellerReviews: ReviewStat?
    var market: Market?
    var isFavorite: Bool?
    var canManage: Bool?
    var duplicateOf: String?
    var vinCheck: VinCheck?

    var card: ListingCard {
        ListingCard(id: id, title: title, brand: brand, model: model, generation: generation, year: year, price: price,
                    mileage: mileage, city: city, engineType: engineType, engineVolume: engineVolume, powerHp: powerHp,
                    transmission: transmission, drive: drive, bodyType: bodyType, color: color, cover: cover, status: status,
                    seller: seller, isPromoted: isPromoted, isVip: isVip, lat: lat, lng: lng, createdAt: createdAt, publishedAt: publishedAt)
    }
}

struct Page<T: Codable & Hashable>: Codable, Hashable {
    var items: [T]
    var nextCursor: String?
    var total: Int?
}
struct Items<T: Codable & Hashable>: Codable, Hashable { var items: [T] }

struct Brand: Codable, Identifiable, Hashable { var id: Int; var name: String; var country: String?; var popular: Int?; var count: Int? }
struct CarModel: Codable, Identifiable, Hashable { var id: Int; var name: String }
struct Generation: Codable, Identifiable, Hashable { var id: Int; var name: String; var yearFrom: Int; var yearTo: Int? }

struct StoreBrief: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var slug: String?
    var logo: String?
    var cover: String?
    var city: String?
    var rating: Double?
    var reviewsCount: Int?
    var verified: Bool?
    var kind: String?
    var active: Int?
    var role: String?
    var lat: Double?
    var lng: Double?
}

struct Store: Codable, Identifiable, Hashable {
    var id: String
    var slug: String
    var name: String
    var kind: String
    var logo: String?
    var cover: String?
    var description: String?
    var city: String
    var address: String?
    var lat: Double?
    var lng: Double?
    var phone: String?
    var email: String?
    var website: String?
    var socials: [String: String]?
    var schedule: [String: String]?
    var extraInfo: String?
    var verification: String?
    var verified: Bool?
    var moderation: String?
    var plan: String?
    var rating: Double?
    var reviewsCount: Int?
    var soldCount: Int?
    var followersCount: Int?
    var createdAt: Int?
    var shareUrl: String?
    var activeCount: Int?
    var isFollowing: Bool?
    var myRole: String?
}

struct Me: Codable, Hashable {
    var id: String
    var name: String?
    var avatar: String?
    var city: String?
    var about: String?
    var mode: String?
    var phone: String?
    var email: String?
    var phoneVerified: Bool?
    var emailVerified: Bool?
    var identityVerified: Bool?
    var plan: String?
    var platformRole: String?
    var createdAt: Int?
    var stores: [StoreBrief]
}

struct SavedSearch: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var filter: [String: JSONValue]?
    var notify: Bool?
    var createdAt: Int?
}

struct HomeSections: Codable, Hashable {
    var fresh: [ListingCard]
    var premium: [ListingCard]
    var deals: [ListingCard]
    var verified: [ListingCard]
    var nearby: [ListingCard]
    var recommended: [ListingCard]
    var recent: [ListingCard]
}
struct Home: Codable, Hashable {
    var greetingName: String?
    var city: String?
    var sections: HomeSections
    var brands: [Brand]
    var stores: [StoreBrief]
    var savedSearches: [SavedSearch]?
}

struct FavoritesBundle: Codable, Hashable {
    var listings: [ListingCard]
    var stores: [StoreBrief]
    var searches: [SavedSearch]
}

struct SimilarBundle: Codable, Hashable { var similar: [ListingCard]; var sellerMore: [ListingCard] }

struct ChatPreview: Codable, Identifiable, Hashable {
    var id: String
    var listingId: String?
    var title: String
    var price: Int?
    var cover: String?
    var peerName: String?
    var peerAvatar: String?
    var isStore: Bool?
    var lastText: String?
    var lastMessageAt: Int?
    var unread: Int?
    var role: String?
}
struct OfferInfo: Codable, Hashable { var amount: Int?; var status: String? }
struct Message: Codable, Identifiable, Hashable {
    var id: String
    var mine: Bool
    var kind: String
    var body: String?
    var media: String?
    var refId: String?
    var offer: OfferInfo?
    var createdAt: Int
    var delivered: Bool?
    var read: Bool?
}
struct ChatInfo: Codable, Hashable { var id: String; var mySide: String; var storeId: String?; var blocked: Bool?; var listing: ListingCard? }
struct ChatThread: Codable, Hashable { var chat: ChatInfo; var items: [Message] }

struct DayStat: Codable, Hashable, Identifiable { var day: String; var views: Int; var contacts: Int; var favorites: Int?; var id: String { day } }
struct DashCounts: Codable, Hashable { var active: Int; var sold: Int; var drafts: Int; var moderation: Int; var favorites: Int; var pendingOffers: Int; var unreadMessages: Int }
struct DashPeriod: Codable, Hashable { var days: Int; var views: Int; var contacts: Int; var conversion: Double }
struct Dashboard: Codable, Hashable {
    var store: Store
    var permissions: [String: Bool]
    var counts: DashCounts
    var period: DashPeriod
    var chart: [DayStat]
    var top: [ListingCard]
    func can(_ p: String) -> Bool { permissions[p] ?? false }
}

struct Member: Codable, Identifiable, Hashable {
    var userId: String
    var role: String
    var status: String?
    var createdAt: Int?
    var name: String?
    var avatar: String?
    var activeListings: Int?
    var id: String { userId }
}
struct MembersBundle: Codable, Hashable { var myRole: String; var canManage: Bool; var items: [Member] }
struct Invite: Codable, Hashable { var code: String; var role: String; var link: String; var appLink: String }

struct Offer: Codable, Identifiable, Hashable {
    var id: String
    var listingId: String
    var chatId: String?
    var amount: Int
    var status: String
    var createdAt: Int
    var brand: String?
    var model: String?
    var year: Int?
    var listingPrice: Int?
    var buyerName: String?
}
struct Review: Codable, Identifiable, Hashable { var id: String; var rating: Int; var text: String?; var createdAt: Int; var author: String?; var avatar: String? }
struct AuditEntry: Codable, Identifiable, Hashable { var id: Int; var actorName: String?; var actorRole: String?; var action: String; var targetType: String?; var targetId: String?; var createdAt: Int }
struct AppNotification: Codable, Identifiable, Hashable { var id: String; var kind: String; var title: String; var body: String; var refType: String?; var refId: String?; var readAt: Int?; var createdAt: Int }
struct NotificationsBundle: Codable, Hashable { var items: [AppNotification]; var unread: Int }
struct Badges: Codable, Hashable { var notifications: Int; var messages: Int }
struct ListingStats: Codable, Hashable { var days: [DayStat] }
struct HistoryEvent: Codable, Hashable { var action: String; var createdAt: Int; var actor: String? }

struct MapBundle: Codable, Hashable { var items: [ListingCard]; var stores: [StoreBrief] }
struct AuthStart: Codable { var code: String; var botUrl: String; var expiresIn: Int }
struct AuthPoll: Codable { var status: String; var token: String?; var user: Me? }
struct MediaUpload: Codable { var key: String; var url: String }
struct IDResponse: Codable { var id: String }
struct OK: Codable { var ok: Bool? }

/// Произвольное JSON-значение (для фильтров сохранённых поисков)
enum JSONValue: Codable, Hashable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .null }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .number(let n): try c.encode(n)
        case .bool(let b): try c.encode(b)
        case .array(let a): try c.encode(a)
        case .null: try c.encodeNil()
        }
    }
    var text: String {
        switch self {
        case .string(let s): return s
        case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
        case .bool(let b): return b ? "1" : "0"
        case .array(let a): return a.map(\.text).joined(separator: ",")
        case .null: return ""
        }
    }
}
