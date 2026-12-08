import Foundation

/// Поиск обычной фразой: «кроссовер до 2 млн, автомат, не старше 2018, полный привод» → фильтры каталога.
/// Разбор идёт на телефоне, без внешних сервисов.
enum QueryParser {
    struct Result { var filter: SearchFilter; var understood: [String] }

    private static let brandAliases: [String: String] = [
        "тойот": "Toyota", "киа": "Kia", "кия": "Kia", "хендай": "Hyundai", "хёндай": "Hyundai", "хундай": "Hyundai", "хюндай": "Hyundai",
        "фольксваген": "Volkswagen", "фольц": "Volkswagen", "бмв": "BMW", "бэха": "BMW", "мерседес": "Mercedes-Benz", "мерс": "Mercedes-Benz",
        "ауди": "Audi", "шкод": "Skoda", "рено": "Renault", "ниссан": "Nissan", "мицубиси": "Mitsubishi", "митсубиси": "Mitsubishi",
        "мазд": "Mazda", "хонд": "Honda", "лексус": "Lexus", "форд": "Ford", "шевроле": "Chevrolet", "хавал": "Haval", "хавейл": "Haval",
        "чери": "Chery", "черри": "Chery", "джили": "Geely", "лада": "Lada", "ваз": "Lada", "порше": "Porsche", "вольво": "Volvo",
        "субару": "Subaru", "тесл": "Tesla", "ленд ровер": "Land Rover", "рендж": "Land Rover", "инфинити": "Infiniti", "генезис": "Genesis",
        "уаз": "UAZ", "газель": "ГАЗ", "пежо": "Peugeot", "опель": "Opel", "джип": "Jeep", "кадиллак": "Cadillac", "эксид": "Exeed",
        "чанган": "Changan", "омода": "Omoda", "танк": "Tank", "лисян": "LiXiang", "li auto": "LiXiang", "зикр": "Zeekr", "бyd": "BYD", "бид": "BYD",
    ]
    private static let bodies: [(String, String)] = [("седан", "sedan"), ("хэтчбек", "hatchback"), ("хетчбек", "hatchback"), ("хетчбэк", "hatchback"),
        ("универсал", "wagon"), ("купе", "coupe"), ("кабриолет", "cabrio"), ("внедорожник", "suv"), ("джип", "suv"), ("кроссовер", "crossover"), ("паркетник", "crossover"),
        ("минивэн", "minivan"), ("минивен", "minivan"), ("пикап", "pickup"), ("спорткар", "sport"), ("мотоцикл", "moto"), ("ретро", "retro")]
    private static let engines: [(String, String)] = [("дизел", "diesel"), ("бензин", "petrol"), ("гибрид", "hybrid"), ("электр", "electric"), ("газ ", "gas")]
    private static let transmissions: [(String, String)] = [("автомат", "automatic"), ("акпп", "automatic"), ("механик", "manual"), ("мкпп", "manual"),
        ("ручк", "manual"), ("робот", "robot"), ("вариатор", "cvt")]
    private static let drives: [(String, String)] = [("полный", "awd"), ("полноприв", "awd"), ("4х4", "awd"), ("4x4", "awd"), ("передн", "fwd"), ("задн", "rwd")]
    private static let colors: [(String, String)] = [("черн", "Чёрный"), ("чёрн", "Чёрный"), ("бел", "Белый"), ("серебр", "Серебристый"), ("сер", "Серый"),
        ("син", "Синий"), ("красн", "Красный"), ("зелен", "Зелёный"), ("зелён", "Зелёный"), ("коричн", "Коричневый"), ("беж", "Бежевый"), ("оранж", "Оранжевый"), ("желт", "Жёлтый"), ("жёлт", "Жёлтый")]

    /// brands — справочник с сервера (id, название); models — модели найденной марки, если уже загружены
    static func parse(_ raw: String, brands: [Brand], models: [CarModel] = []) -> Result {
        var f = SearchFilter()
        var said: [String] = []
        var t = " " + raw.lowercased().replacingOccurrences(of: "ё", with: "е").replacingOccurrences(of: ",", with: " ") + " "
        let thisYear = Calendar.current.component(.year, from: .now)

        func numbers(_ pattern: String) -> [[String]] {
            guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
            return re.matches(in: t, range: NSRange(t.startIndex..., in: t)).map { m in
                (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: t).map { String(t[$0]) } ?? "" }
            }
        }
        func remove(_ s: String) { t = t.replacingOccurrences(of: s, with: " ") }
        func money(_ n: String, _ unit: String) -> Int? {
            guard let v = Double(n.replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",", with: ".")) else { return nil }
            if unit.hasPrefix("млн") || unit.hasPrefix("миллион") || unit == "м" { return Int(v * 1_000_000) }
            if unit.hasPrefix("тыс") || unit == "к" || unit == "т" { return Int(v * 1000) }
            return v >= 10_000 ? Int(v) : nil
        }

        // «не старше 5 лет»
        if let m = numbers(#"не старше (\d{1,2}) (лет|года|год)"#).first, let n = Int(m[1]) { f.yearFrom = thisYear - n; said.append("не старше \(n) лет"); remove(m[0]) }
        // пробег до 100 тыс
        if let m = numbers(#"пробег(ом)? (до|не более|меньше) (\d+[.,]?\d*) ?(тыс|т|к)?"#).first, let n = Double(m[3].replacingOccurrences(of: ",", with: ".")) {
            f.mileageTo = Int(m[4].isEmpty ? n : n * 1000); said.append("пробег до \(Fmt.km(f.mileageTo!))"); remove(m[0])
        }
        // цена: «до 2 млн», «от 900 тыс», «за 1.5 млн»
        for m in numbers(#"(до|от|за|дешевле|дороже|не дороже) (\d+[.,]?\d*) ?(млн|миллион\w*|тыс\w*|к|т|м|р|руб\w*|₽)?(?=\s)"#) {
            let unit = m[3]
            let n = Int(Double(m[2].replacingOccurrences(of: ",", with: ".")) ?? 0)
            // год: «от 2018», «до 2015 года»
            if unit.isEmpty, (1950...thisYear + 1).contains(n) {
                if ["от", "дороже"].contains(m[1]) { f.yearFrom = n; said.append("от \(n) г.") } else if m[1] == "до" { f.yearTo = n; said.append("до \(n) г.") }
                remove(m[0]); continue
            }
            guard let v = money(m[2], unit) else { continue }
            if ["до", "дешевле", "не дороже", "за"].contains(m[1]) { f.priceTo = m[1] == "за" ? Int(Double(v) * 1.1) : v; said.append("до \(Fmt.priceShort(f.priceTo!))") }
            else { f.priceFrom = v; said.append("от \(Fmt.priceShort(v))") }
            remove(m[0])
        }
        // отдельный год «2019 года», «2020г»
        if f.yearFrom == nil, let m = numbers(#"\s((19[5-9]\d|20[0-4]\d))\s?(г\.?|года|год)?\s"#).first, let y = Int(m[1]), y <= thisYear + 1 {
            f.yearFrom = y; f.yearTo = y; said.append("\(y) г."); remove(m[0])
        }
        // мощность «от 200 сил»
        if let m = numbers(#"(от|больше|до|меньше) (\d{2,4}) ?(л\.?с\.?|сил|лс)"#).first, let n = Int(m[2]) {
            if ["от", "больше"].contains(m[1]) { f.powerFrom = n; said.append("от \(n) л.с.") } else { f.powerTo = n; said.append("до \(n) л.с.") }
            remove(m[0])
        }
        func scan(_ list: [(String, String)], _ apply: (String) -> Void, label: (String) -> String) {
            for (ru, key) in list where t.contains(ru) { apply(key); said.append(label(key)); remove(ru) }
        }
        scan(bodies, { f.bodies.insert($0) }, label: { Dict.bodyLabel($0).lowercased() })
        scan(engines, { f.engines.insert($0) }, label: { Dict.label(Dict.engine, $0).lowercased() })
        scan(transmissions, { f.transmissions.insert($0) }, label: { Dict.label(Dict.transmission, $0).lowercased() })
        scan(drives, { f.drives.insert($0) }, label: { Dict.label(Dict.drive, $0).lowercased() + " привод" })
        if t.contains("собственник") || t.contains("частник") || t.contains("не перекуп") { f.sellers.insert("private"); said.append("от собственника") }
        if t.contains("салон") || t.contains("дилер") { f.sellers.insert("showroom"); said.append("автосалоны") }
        if t.contains("проверенн") { f.verifiedOnly = true; said.append("проверенные продавцы") }
        if t.contains("один владелец") || t.contains("1 владелец") || t.contains("одним владельцем") { f.ownersMax = 1; said.append("1 владелец") }
        if t.contains("не бит") || t.contains("небит") { f.conditions.insert("used"); said.append("не битый") }
        if t.contains("новый") || t.contains("новая") || t.contains("без пробега") { f.conditions = ["new"]; said.append("новые") }
        for (stem, color) in colors where t.contains(" " + stem) {
            if stem == "сер" && t.contains("серебр") { continue }
            f.colors.insert(color); said.append(color.lowercased())
        }

        // марка: по названию из справочника или русскому написанию
        var brandName: String?
        for b in brands.sorted(by: { $0.name.count > $1.name.count }) where t.contains(" " + b.name.lowercased()) { brandName = b.name; remove(b.name.lowercased()); break }
        if brandName == nil { for (alias, name) in brandAliases where t.contains(alias) { brandName = name; break } }
        if let bn = brandName, let b = brands.first(where: { $0.name == bn }) {
            f.brandIds = [b.id]; f.brandNames = [b.name]; said.insert(b.name, at: 0)
            for m in models.sorted(by: { $0.name.count > $1.name.count }) where t.contains(" " + m.name.lowercased()) {
                f.modelIds = [m.id]; f.modelNames = [m.name]; said.insert(m.name, at: 1); break
            }
        }
        // ничего не распознали — ищем текстом как есть
        if said.isEmpty { f.query = raw.trimmingCharacters(in: .whitespaces) }
        return Result(filter: f, understood: said)
    }

    /// Справочник марок (кэш на сессию)
    private static var brandsCache: [Brand] = []
    static func brands() async -> [Brand] {
        if !brandsCache.isEmpty { return brandsCache }
        if let r: Items<Brand> = try? await API.shared.get("/v1/catalog/brands") { brandsCache = r.items }
        return brandsCache
    }

    /// Полный разбор: если нашли марку — подгружаем её модели и уточняем
    static func resolve(_ raw: String) async -> Result {
        let bs = await brands()
        var r = parse(raw, brands: bs)
        if let id = r.filter.brandIds.first, let m: Items<CarModel> = try? await API.shared.get("/v1/catalog/brands/\(id)/models") {
            r = parse(raw, brands: bs, models: m.items)
        }
        return r
    }
}
