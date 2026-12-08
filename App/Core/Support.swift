import Foundation
import Security
import UIKit
import LocalAuthentication

// MARK: - Keychain (токен входа хранится только здесь)

enum Keychain {
    private static let service = "ru.automarket.app"
    /// Копия в памяти: если Keychain недоступен (неподписанная сборка в симуляторе), сессия всё равно живёт
    private static var memory: [String: String] = [:]
    static func get(_ key: String) -> String? {
        if let m = memory[key] { return m }
        #if targetEnvironment(simulator)
        if let v = UserDefaults.standard.string(forKey: "kc_" + key) { return v }
        #endif
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: key, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func set(_ key: String, _ value: String?) {
        memory[key] = value
        #if targetEnvironment(simulator)
        UserDefaults.standard.set(value, forKey: "kc_" + key)
        #endif
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key]
        SecItemDelete(q as CFDictionary)
        guard let value, let d = value.data(using: .utf8) else { return }
        var add = q
        add[kSecValueData as String] = d
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

// MARK: - Настройки

enum AppSettings {
    private static let d = UserDefaults.standard

    /// Адрес сервера. Можно передать при запуске: -server https://...
    static var serverURL: URL? {
        get {
            if let arg = d.string(forKey: "server"), let u = URL(string: arg), u.scheme != nil { return u }
            if let s = d.string(forKey: "am_server"), let u = URL(string: s), u.scheme != nil { return u }
            return nil
        }
        set { d.set(newValue?.absoluteString, forKey: "am_server") }
    }
    static var faceIDLock: Bool {
        get { d.bool(forKey: "am_faceid") }
        set { d.set(newValue, forKey: "am_faceid") }
    }
    static var deviceLabel: String { "\(UIDevice.current.model) iOS \(UIDevice.current.systemVersion)" }
    /// Экран для автоматических скриншотов: -screen home|catalog|...
    static var launchScreen: String? { d.string(forKey: "screen") }
    static var devLoginTgId: Int? { let v = d.integer(forKey: "devLogin"); return v > 0 ? v : nil }
}

// MARK: - Форматирование

enum Fmt {
    private static let num: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{202F}"
        f.locale = Locale(identifier: "ru_RU")
        return f
    }()
    static func number(_ n: Int) -> String { num.string(from: NSNumber(value: n)) ?? "\(n)" }
    static func price(_ n: Int) -> String { number(n) + " ₽" }
    static func priceShort(_ n: Int) -> String {
        if n >= 1_000_000 { let v = Double(n) / 1_000_000; return String(format: v >= 10 ? "%.0f млн ₽" : "%.1f млн ₽", v).replacingOccurrences(of: ".", with: ",") }
        if n >= 1000 { return "\(n / 1000) тыс ₽" }
        return price(n)
    }
    static func km(_ n: Int) -> String { n == 0 ? "Новый" : number(n) + " км" }
    static func date(_ t: Int?) -> String {
        guard let t else { return "—" }
        let d = Date(timeIntervalSince1970: TimeInterval(t))
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU")
        if Calendar.current.isDateInToday(d) { f.dateFormat = "сегодня, HH:mm" }
        else if Calendar.current.isDateInYesterday(d) { f.dateFormat = "вчера, HH:mm" }
        else { f.dateFormat = "d MMMM yyyy" }
        return f.string(from: d)
    }
    static func time(_ t: Int) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "ru_RU"); f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: TimeInterval(t)))
    }
    static func relative(_ t: Int?) -> String {
        guard let t else { return "" }
        let f = RelativeDateTimeFormatter(); f.locale = Locale(identifier: "ru_RU"); f.unitsStyle = .short
        return f.localizedString(for: Date(timeIntervalSince1970: TimeInterval(t)), relativeTo: .now)
    }
    static func volume(_ v: Double?) -> String? { v.map { String(format: "%.1f л", $0).replacingOccurrences(of: ".", with: ",") } }
    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return "\(n) \(one)" }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return "\(n) \(few)" }
        return "\(n) \(many)"
    }
}

// MARK: - Справочники значений (ключ сервера → подпись)

enum Dict {
    static let body: [(String, String, String)] = [
        ("sedan", "Седан", "car.side"), ("hatchback", "Хэтчбек", "car.side.fill"), ("wagon", "Универсал", "car.rear"),
        ("coupe", "Купе", "car.side.lock"), ("cabrio", "Кабриолет", "sun.max"), ("suv", "Внедорожник", "suv.side"),
        ("crossover", "Кроссовер", "suv.side.fill"), ("minivan", "Минивэн", "bus"), ("pickup", "Пикап", "truck.pickup.side"),
        ("sport", "Спорткар", "flag.checkered"), ("commercial", "Коммерческий", "box.truck"), ("moto", "Мотоциклы", "motorcycle"),
        ("retro", "Ретро", "clock.arrow.circlepath"),
    ]
    static let engine: [(String, String)] = [("petrol", "Бензин"), ("diesel", "Дизель"), ("hybrid", "Гибрид"), ("electric", "Электро"), ("gas", "Газ")]
    static let transmission: [(String, String)] = [("automatic", "Автомат"), ("manual", "Механика"), ("robot", "Робот"), ("cvt", "Вариатор")]
    static let drive: [(String, String)] = [("fwd", "Передний"), ("rwd", "Задний"), ("awd", "Полный")]
    static let condition: [(String, String)] = [("used", "С пробегом"), ("new", "Новый"), ("damaged", "Требует ремонта")]
    static let colors: [(String, String)] = [("Чёрный", "000000"), ("Белый", "F5F5F5"), ("Серый", "8E8E93"), ("Серебристый", "C7C7CC"), ("Синий", "1E5BD8"),
                                             ("Красный", "D62E2E"), ("Зелёный", "2E8B57"), ("Коричневый", "7B4A2E"), ("Бежевый", "D8C3A5"), ("Оранжевый", "FF6A1A"), ("Жёлтый", "F2C230")]
    static let storeKinds: [(String, String, String)] = [
        ("private", "Частный продавец", "person.fill"), ("reseller", "Перекупщик", "arrow.triangle.2.circlepath"),
        ("lot", "Автоплощадка", "parkingsign"), ("showroom", "Автосалон", "building.2.fill"),
        ("dealer", "Официальный дилер", "checkmark.seal.fill"), ("company", "Компания", "briefcase.fill"),
    ]
    static let roles: [(String, String)] = [("owner", "Владелец"), ("admin", "Администратор"), ("manager", "Менеджер"), ("seller", "Продавец")]
    static let status: [String: String] = ["draft": "Черновик", "moderation": "На проверке", "active": "Опубликовано", "unpublished": "Снято",
                                           "sold": "Продано", "archived": "В архиве", "rejected": "Отклонено", "blocked": "Заблокировано"]

    static func label(_ list: [(String, String)], _ key: String?) -> String { list.first { $0.0 == key }?.1 ?? (key ?? "—") }
    static func bodyLabel(_ key: String?) -> String { body.first { $0.0 == key }?.1 ?? (key ?? "—") }
    static func kindLabel(_ key: String?) -> String { storeKinds.first { $0.0 == key }?.1 ?? "Продавец" }
}

// MARK: - Face ID

enum Biometrics {
    static var available: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }
    static func unlock(_ reason: String) async -> Bool {
        let ctx = LAContext()
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return true }
        return (try? await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

// MARK: - Простой кэш ответов на диске (offline-first для ленты и избранного)

enum DiskCache {
    private static var dir: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("am-cache", isDirectory: true) }
    static func save<T: Encodable>(_ v: T, _ key: String) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder(); enc.keyEncodingStrategy = .convertToSnakeCase
        try? enc.encode(v).write(to: dir.appendingPathComponent(key + ".json"), options: .atomic)
    }
    static func load<T: Decodable>(_ key: String, _ type: T.Type = T.self) -> T? {
        guard let d = try? Data(contentsOf: dir.appendingPathComponent(key + ".json")) else { return nil }
        return try? API.shared.decoder.decode(T.self, from: d)
    }
    static func clear() { try? FileManager.default.removeItem(at: dir) }
}
