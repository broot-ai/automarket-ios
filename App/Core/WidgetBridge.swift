import Foundation
import UIKit
import WidgetKit

/// Передаёт свежие данные виджетам: избранное (с изменением цены), непрочитанные сообщения, последний чат.
/// Данные кладутся в общий контейнер App Group — виджет не ходит в сеть и не знает токен.
@MainActor
enum WidgetBridge {
    private static var last: WidgetSnapshot?

    static func publish(_ app: AppState) {
        Task { await build(app) }
    }

    private static func build(_ app: AppState) async {
        guard app.isSignedIn else {
            save(WidgetSnapshot(signedIn: false, name: nil, favorites: [], unreadMessages: 0, unreadNotifications: 0, lastChat: nil, savedSearches: 0, updatedAt: .now))
            return
        }
        let favs: FavoritesBundle? = (try? await API.shared.get("/v1/favorites")) ?? DiskCache.load("favorites", FavoritesBundle.self)
        let chats: Items<ChatPreview>? = try? await API.shared.get("/v1/chats")
        let cars = (favs?.listings ?? []).prefix(4).map { c in
            WidgetSnapshot.Car(id: c.id, title: c.title, year: c.year, price: c.price, priceChange: c.price - (c.priceAtAdd ?? c.price), city: c.city)
        }
        let unreadChat = chats?.items.first { ($0.unread ?? 0) > 0 } ?? chats?.items.first
        let snap = WidgetSnapshot(
            signedIn: true, name: app.me?.name, favorites: Array(cars),
            unreadMessages: app.badges.messages, unreadNotifications: app.badges.notifications,
            lastChat: unreadChat.map { .init(id: $0.id, peer: $0.peerName ?? "Собеседник", text: $0.lastText ?? "", title: $0.title) },
            savedSearches: favs?.searches.count ?? 0, updatedAt: .now)
        // миниатюры для виджета (маленькие, чтобы не раздувать контейнер)
        for c in favs?.listings.prefix(4) ?? [] {
            guard let dst = SharedStore.thumbURL(c.id), !FileManager.default.fileExists(atPath: dst.path), let u = API.shared.media(c.cover),
                  let res = try? await URLSession.shared.data(from: u), let img = UIImage(data: res.0)?.preparingThumbnail(of: CGSize(width: 360, height: 240)) else { continue }
            try? img.jpegData(compressionQuality: 0.7)?.write(to: dst)
        }
        save(snap)
    }

    private static func save(_ s: WidgetSnapshot) {
        var cmp = s; cmp.updatedAt = last?.updatedAt ?? s.updatedAt
        guard cmp != last else { return }
        last = s
        SharedStore.save(s)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
