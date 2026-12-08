import SwiftUI
import UIKit
import CoreImage

/// Черновик объявления. Сохраняется на устройстве после каждого изменения — ничего не теряется при закрытии приложения.
struct SellDraft: Codable, Equatable {
    var brandId: Int?
    var brandName = ""
    var modelId: Int?
    var modelName = ""
    var generationId: Int?
    var generationName = ""
    var year: Int?
    var bodyType = ""
    var engineType = ""
    var engineVolume: Double?
    var powerHp: Int?
    var transmission = ""
    var drive = ""
    var color = ""
    var doors: Int?
    var seats: Int?
    var fuelConsumption: Double?
    var acceleration: Double?
    var trim = ""
    var options: [String] = []
    var mileage: Int?
    var condition = "used"
    var ownersCount: Int?
    var service: [ServiceRecord] = []
    var vin = ""
    var price: Int?
    var description = ""
    var photos: [DraftPhoto] = []
    var city = ""
    var region = ""
    var lat: Double?
    var lng: Double?
    var phone = ""
    var purchasePrice: Int?
    var storeId: String?      // nil = личный профиль
    var step = 0
    var updatedAt = Date()

    static let key = "am_sell_draft"
    static func load() -> SellDraft {
        guard let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode(SellDraft.self, from: d) else { return SellDraft() }
        return v
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) } }
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        try? FileManager.default.removeItem(at: DraftPhoto.dir)
    }
    var isEmpty: Bool { brandId == nil && photos.isEmpty && price == nil }

    /// Тело запроса POST /v1/listings
    func payload(publish: Bool) -> [String: Any] {
        [
            "brand_id": brandId as Any, "model_id": modelId as Any, "generation_id": generationId as Any, "year": year as Any,
            "body_type": bodyType, "engine_type": engineType, "engine_volume": engineVolume as Any, "power_hp": powerHp as Any,
            "transmission": transmission, "drive": drive, "color": color.isEmpty ? nil : color as Any,
            "doors": doors as Any, "seats": seats as Any, "fuel_consumption": fuelConsumption as Any, "acceleration": acceleration as Any,
            "trim": trim.isEmpty ? nil : trim as Any, "options": options, "mileage": mileage as Any, "condition": condition,
            "owners_count": ownersCount as Any,
            "service_history": service.map { ["date": $0.date ?? "", "mileage": $0.mileage ?? 0, "work": $0.work ?? ""] },
            "vin": vin.isEmpty ? nil : vin as Any, "price": price as Any, "description": description,
            "photos": photos.compactMap { $0.remote }, "city": city, "region": region.isEmpty ? nil : region as Any,
            "lat": lat as Any, "lng": lng as Any, "contact_phone": phone.isEmpty ? nil : phone as Any,
            "store_id": storeId as Any, "publish": publish, "purchase_price": purchasePrice as Any,
        ]
    }

    /// Проверка шага: текст ошибки или nil
    func problem(at step: Int) -> String? {
        switch step {
        case 0: return brandId == nil ? "Выберите марку" : nil
        case 1: return modelId == nil ? "Выберите модель" : nil
        case 2:
            guard let y = year else { return "Укажите год выпуска" }
            return (1900...(Calendar.current.component(.year, from: .now) + 1)).contains(y) ? nil : "Проверьте год выпуска"
        case 3:
            if bodyType.isEmpty { return "Выберите тип кузова" }
            if engineType.isEmpty { return "Выберите тип двигателя" }
            if transmission.isEmpty { return "Выберите коробку передач" }
            if drive.isEmpty { return "Выберите привод" }
            return nil
        case 4: return mileage == nil ? "Укажите пробег" : nil
        case 5:
            if vin.isEmpty { return nil }
            return VIN.isValid(vin) ? nil : "VIN — 17 символов: латиница без I, O, Q и цифры"
        case 6: guard let p = price else { return "Укажите цену" }; return p < 1000 ? "Цена слишком маленькая" : nil
        case 8: return photos.isEmpty ? "Добавьте хотя бы одно фото — объявления без фото почти не смотрят" : nil
        case 9: return city.trimmingCharacters(in: .whitespaces).isEmpty ? "Укажите город" : nil
        default: return nil
        }
    }
}

struct DraftPhoto: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var file: String            // имя файла в папке черновика
    var remote: String?         // ключ в хранилище сервера после загрузки
    var width: Int = 0
    var height: Int = 0
    var warning: String?

    static var dir: URL {
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("sell-draft", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    var url: URL { Self.dir.appendingPathComponent(file) }
    var image: UIImage? { UIImage(contentsOfFile: url.path) }

    /// Сохраняет фото, сжимает до 2560 px и проверяет качество
    static func make(from data: Data) -> DraftPhoto? {
        guard let src = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 2560
        let scale = min(1, maxSide / max(src.size.width, src.size.height))
        let size = CGSize(width: src.size.width * scale, height: src.size.height * scale)
        let img = UIGraphicsImageRenderer(size: size).image { _ in src.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpeg = img.jpegData(compressionQuality: 0.82) else { return nil }
        var p = DraftPhoto(file: UUID().uuidString + ".jpg", width: Int(size.width), height: Int(size.height))
        try? jpeg.write(to: p.url)
        p.warning = quality(img)
        return p
    }

    /// Проверка качества: разрешение, яркость, ориентация
    static func quality(_ img: UIImage) -> String? {
        let w = img.size.width * img.scale, h = img.size.height * img.scale
        if min(w, h) < 720 { return "Низкое разрешение" }
        if h > w * 1.2 { return "Лучше снимать горизонтально" }
        guard let ci = CIImage(image: img) else { return nil }
        let f = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent)])
        guard let out = f?.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext().render(out, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        let lum = 0.299 * Double(px[0]) + 0.587 * Double(px[1]) + 0.114 * Double(px[2])
        if lum < 45 { return "Слишком темно" }
        if lum > 235 { return "Пересвечено" }
        return nil
    }
}

/// VIN: проверка формата и определение модельного года (10-й символ) — по стандарту ISO 3779, без внешних сервисов
enum VIN {
    static func normalize(_ s: String) -> String { s.uppercased().filter { $0.isLetter || $0.isNumber } }
    static func isValid(_ s: String) -> Bool {
        let v = normalize(s)
        return v.count == 17 && v.allSatisfy { ("A"..."Z").contains(String($0)) || ("0"..."9").contains(String($0)) } && !v.contains { "IOQ".contains($0) }
    }
    static func modelYear(_ s: String) -> [Int] {
        let v = Array(normalize(s)); guard v.count == 17 else { return [] }
        let codes = Array("ABCDEFGHJKLMNPRSTVWXY123456789")
        guard let i = codes.firstIndex(of: v[9]) else { return [] }
        // цикл 30 лет: 1980+i или 2010+i
        let current = Calendar.current.component(.year, from: .now) + 1
        return [1980 + i, 2010 + i, 2040 + i].filter { $0 <= current }
    }
    static func region(_ s: String) -> String? {
        guard let c = normalize(s).first else { return nil }
        switch c {
        case "A"..."H": return "Африка"
        case "J"..."R": return "Азия"
        case "S"..."Z": return "Европа"
        case "1"..."5": return "Северная Америка"
        case "6", "7": return "Океания"
        case "8", "9": return "Южная Америка"
        default: return nil
        }
    }
}
