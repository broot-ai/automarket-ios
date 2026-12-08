import Foundation
import ActivityKit
import UserNotifications

/// Dynamic Island и экран блокировки.
/// Осмотр: живой таймер до встречи — тикает сам, без сервера и push. Чек-лист осмотра виден прямо на острове.
/// Предложение цены: статус обновляется, когда приложение получает ответ продавца.
@MainActor
enum LiveActivities {
    static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    // MARK: осмотр

    @discardableResult
    static func startViewing(listingId: String, chatId: String, title: String, price: Int, address: String, peer: String, at: Date, lat: Double?, lng: Double?) -> Bool {
        guard enabled else { return false }
        for a in Activity<ViewingAttributes>.activities where a.attributes.chatId == chatId {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
        let total = Checklist.items.count
        let checked = Checklist.load(listingId).count
        let attrs = ViewingAttributes(listingId: listingId, chatId: chatId, title: title, price: price, address: address, peerName: peer, lat: lat, lng: lng)
        let state = ViewingAttributes.ContentState(at: at, checked: checked, total: total, status: "planned")
        do {
            _ = try Activity.request(attributes: attrs, content: .init(state: state, staleDate: at.addingTimeInterval(3 * 3600)), pushType: nil)
            scheduleReminder(title: title, address: address, at: at, chatId: chatId)
            return true
        } catch { return false }
    }

    static func updateChecklist(listingId: String) {
        let checked = Checklist.load(listingId).count
        for a in Activity<ViewingAttributes>.activities where a.attributes.listingId == listingId {
            var s = a.content.state
            s.checked = checked
            if s.at <= .now && s.status == "planned" { s.status = "onsite" }
            Task { await a.update(.init(state: s, staleDate: nil)) }
        }
    }

    static func hasViewing(chatId: String) -> Bool { Activity<ViewingAttributes>.activities.contains { $0.attributes.chatId == chatId } }

    static func endViewing(chatId: String) {
        for a in Activity<ViewingAttributes>.activities where a.attributes.chatId == chatId {
            var s = a.content.state; s.status = "done"
            Task { await a.end(.init(state: s, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(600))) }
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["viewing-\(chatId)"])
    }

    /// Локальное напоминание за час до осмотра (работает без сервера push)
    private static func scheduleReminder(title: String, address: String, at: Date, chatId: String) {
        let fire = at.addingTimeInterval(-3600)
        guard fire > .now else { return }
        let c = UNMutableNotificationContent()
        c.title = "Через час осмотр: \(title)"
        c.body = address
        c.sound = .default
        c.userInfo = ["url": "automarket://chat/\(chatId)"]
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let req = UNNotificationRequest(identifier: "viewing-\(chatId)", content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        UNUserNotificationCenter.current().add(req)
    }

    // MARK: предложение цены

    static func startOffer(offerId: String, chatId: String, title: String, listingPrice: Int, amount: Int) {
        guard enabled, !Activity<OfferAttributes>.activities.contains(where: { $0.attributes.offerId == offerId }) else { return }
        let attrs = OfferAttributes(offerId: offerId, chatId: chatId, title: title, listingPrice: listingPrice)
        _ = try? Activity.request(attributes: attrs, content: .init(state: .init(amount: amount, status: "pending"), staleDate: .now.addingTimeInterval(48 * 3600)), pushType: nil)
    }

    /// Вызывается, когда приложение увидело новый статус предложения в чате
    static func syncOffers(chatId: String, messages: [Message]) {
        for a in Activity<OfferAttributes>.activities where a.attributes.chatId == chatId {
            guard let m = messages.first(where: { $0.kind == "offer" && $0.refId == a.attributes.offerId }), let status = m.offer?.status, status != a.content.state.status else { continue }
            let s = OfferAttributes.ContentState(amount: a.content.state.amount, status: status)
            Task {
                if status == "pending" { await a.update(.init(state: s, staleDate: nil)) }
                else { await a.end(.init(state: s, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(1800))) }
            }
        }
    }
}

/// Чек-лист осмотра автомобиля: хранится на телефоне покупателя, у каждого объявления свой
enum Checklist {
    struct Item: Identifiable, Hashable { let id: String; let section: String; let title: String; let hint: String }
    static let items: [Item] = [
        .init(id: "docs_vin", section: "Документы", title: "VIN совпадает в ПТС, СТС и на кузове", hint: "Сверьте табличку в проёме двери и номер под лобовым стеклом"),
        .init(id: "docs_owner", section: "Документы", title: "Продавец — собственник по документам", hint: "Или есть доверенность с правом продажи"),
        .init(id: "docs_owners", section: "Документы", title: "Число владельцев совпадает с объявлением", hint: "Смотрите электронный ПТС через Госуслуги"),
        .init(id: "body_gaps", section: "Кузов", title: "Зазоры между деталями ровные", hint: "Капот, двери, багажник — одинаковые щели с обеих сторон"),
        .init(id: "body_paint", section: "Кузов", title: "Нет следов перекраса", hint: "Толщиномер или разный оттенок деталей под углом"),
        .init(id: "body_rust", section: "Кузов", title: "Нет ржавчины на порогах и арках", hint: "Загляните под пороги и в нижнюю часть дверей"),
        .init(id: "body_glass", section: "Кузов", title: "Стёкла с одинаковой маркировкой", hint: "Разный год стёкол — повод спросить о ремонте"),
        .init(id: "eng_cold", section: "Двигатель", title: "Пуск на холодную без стуков", hint: "Попросите не прогревать машину до вашего приезда"),
        .init(id: "eng_leaks", section: "Двигатель", title: "Нет подтёков масла и антифриза", hint: "Под машиной и на двигателе"),
        .init(id: "eng_errors", section: "Двигатель", title: "Нет ошибок на приборной панели", hint: "Лучше проверить сканером OBD"),
        .init(id: "int_mileage", section: "Салон", title: "Износ салона соответствует пробегу", hint: "Руль, педали, сиденье водителя, кнопки"),
        .init(id: "int_electro", section: "Салон", title: "Вся электрика работает", hint: "Стеклоподъёмники, климат, мультимедиа, камеры"),
        .init(id: "drive_test", section: "Тест-драйв", title: "Коробка переключается плавно", hint: "Без рывков и задержек, в том числе задний ход"),
        .init(id: "drive_brakes", section: "Тест-драйв", title: "Тормоза и руль без вибраций", hint: "Машина не уводит в сторону при торможении"),
    ]
    private static func key(_ id: String) -> String { "am_check_\(id)" }
    static func load(_ listingId: String) -> Set<String> { Set(UserDefaults.standard.stringArray(forKey: key(listingId)) ?? []) }
    static func save(_ listingId: String, _ s: Set<String>) { UserDefaults.standard.set(Array(s), forKey: key(listingId)) }
}
