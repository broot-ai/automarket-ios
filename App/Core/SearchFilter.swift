import Foundation

/// Фильтр каталога. Переводится в параметры запроса /v1/listings и обратно (для сохранённых поисков).
struct SearchFilter: Codable, Hashable {
    var query = ""
    var brandIds: [Int] = []
    var brandNames: [String] = []
    var modelIds: [Int] = []
    var modelNames: [String] = []
    var generationId: Int?
    var bodies: Set<String> = []
    var engines: Set<String> = []
    var transmissions: Set<String> = []
    var drives: Set<String> = []
    var colors: Set<String> = []
    var conditions: Set<String> = []
    var yearFrom: Int?
    var yearTo: Int?
    var priceFrom: Int?
    var priceTo: Int?
    var mileageFrom: Int?
    var mileageTo: Int?
    var powerFrom: Int?
    var powerTo: Int?
    var volumeFrom: Double?
    var volumeTo: Double?
    var ownersMax: Int?
    var region = ""
    var city = ""
    var sellers: Set<String> = []     // private, reseller, showroom
    var verifiedOnly = false
    var sort = "fresh"

    static let sorts: [(String, String)] = [("fresh", "Сначала новые"), ("price_asc", "Сначала дешевле"), ("price_desc", "Сначала дороже"),
                                            ("year_desc", "Сначала моложе"), ("mileage_asc", "С меньшим пробегом"), ("popular", "Популярные")]

    var activeCount: Int {
        var n = 0
        if !brandIds.isEmpty { n += 1 }; if !modelIds.isEmpty { n += 1 }; if generationId != nil { n += 1 }
        n += [bodies, engines, transmissions, drives, colors, conditions, sellers].filter { !$0.isEmpty }.count
        n += [yearFrom, yearTo, priceFrom, priceTo, mileageFrom, mileageTo, powerFrom, powerTo, ownersMax].compactMap { $0 }.count
        if volumeFrom != nil || volumeTo != nil { n += 1 }
        if !region.isEmpty { n += 1 }; if !city.isEmpty { n += 1 }; if verifiedOnly { n += 1 }
        return n
    }
    var isEmpty: Bool { activeCount == 0 && query.isEmpty }

    var title: String {
        var parts: [String] = []
        if !brandNames.isEmpty { parts.append(brandNames.joined(separator: ", ")) }
        if !modelNames.isEmpty { parts.append(modelNames.joined(separator: ", ")) }
        if !query.isEmpty { parts.append("«\(query)»") }
        if let p = priceTo { parts.append("до \(Fmt.priceShort(p))") }
        if let y = yearFrom { parts.append("от \(y) г.") }
        if !city.isEmpty { parts.append(city) }
        if !bodies.isEmpty { parts.append(bodies.map { Dict.bodyLabel($0) }.joined(separator: ", ")) }
        return parts.isEmpty ? "Все автомобили" : parts.joined(separator: " · ")
    }

    /// Параметры для сервера
    var params: [String: String] {
        var p: [String: String] = [:]
        func set(_ k: String, _ v: String?) { if let v, !v.isEmpty { p[k] = v } }
        set("q", query.trimmingCharacters(in: .whitespaces))
        set("brand_id", brandIds.map(String.init).joined(separator: ","))
        set("model_id", modelIds.map(String.init).joined(separator: ","))
        set("generation_id", generationId.map(String.init))
        set("body", bodies.sorted().joined(separator: ","))
        set("engine", engines.sorted().joined(separator: ","))
        set("transmission", transmissions.sorted().joined(separator: ","))
        set("drive", drives.sorted().joined(separator: ","))
        set("color", colors.sorted().joined(separator: ","))
        set("condition", conditions.sorted().joined(separator: ","))
        set("seller", sellers.sorted().joined(separator: ","))
        set("year_from", yearFrom.map(String.init)); set("year_to", yearTo.map(String.init))
        set("price_from", priceFrom.map(String.init)); set("price_to", priceTo.map(String.init))
        set("mileage_from", mileageFrom.map(String.init)); set("mileage_to", mileageTo.map(String.init))
        set("power_from", powerFrom.map(String.init)); set("power_to", powerTo.map(String.init))
        set("volume_from", volumeFrom.map { String($0) }); set("volume_to", volumeTo.map { String($0) })
        set("owners_max", ownersMax.map(String.init))
        set("region", region); set("city", city)
        if verifiedOnly { p["verified"] = "1" }
        if sort != "fresh" { p["sort"] = sort }
        return p
    }
    var queryItems: [URLQueryItem] { params.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }

    /// Восстановление из сохранённого поиска (сервер хранит те же параметры)
    init() {}
    init(saved: [String: JSONValue]) {
        let g = { (k: String) in saved[k]?.text ?? "" }
        let ints = { (k: String) in g(k).split(separator: ",").compactMap { Int($0) } }
        let set = { (k: String) in Set(g(k).split(separator: ",").map(String.init)) }
        query = g("q"); brandIds = ints("brand_id"); modelIds = ints("model_id"); generationId = Int(g("generation_id"))
        bodies = set("body"); engines = set("engine"); transmissions = set("transmission"); drives = set("drive")
        colors = set("color"); conditions = set("condition"); sellers = set("seller")
        yearFrom = Int(g("year_from")); yearTo = Int(g("year_to")); priceFrom = Int(g("price_from")); priceTo = Int(g("price_to"))
        mileageFrom = Int(g("mileage_from")); mileageTo = Int(g("mileage_to")); powerFrom = Int(g("power_from")); powerTo = Int(g("power_to"))
        volumeFrom = Double(g("volume_from")); volumeTo = Double(g("volume_to")); ownersMax = Int(g("owners_max"))
        region = g("region"); city = g("city"); verifiedOnly = g("verified") == "1"; sort = g("sort").isEmpty ? "fresh" : g("sort")
        brandNames = (saved["_brand_names"]?.text ?? "").split(separator: ",").map(String.init)
        modelNames = (saved["_model_names"]?.text ?? "").split(separator: ",").map(String.init)
    }
    var savedPayload: [String: Any] {
        var p: [String: Any] = params
        if !brandNames.isEmpty { p["_brand_names"] = brandNames.joined(separator: ",") }
        if !modelNames.isEmpty { p["_model_names"] = modelNames.joined(separator: ",") }
        return p
    }
}
