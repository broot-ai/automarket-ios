import SwiftUI
import UIKit

// MARK: - Калькулятор «сколько стоит владеть»

/// Все ставки вводит пользователь: транспортный налог зависит от региона и меняется каждый год,
/// поэтому приложение не подставляет непроверенные цифры. Значения запоминаются для следующих машин.
struct OwnershipCalculatorView: View {
    let listing: ListingDetail
    @Environment(\.openURL) private var openURL
    @AppStorage("calc_tax_rate") private var taxRate: Double = 0
    @AppStorage("calc_osago") private var osago: Double = 0
    @AppStorage("calc_kasko") private var kasko: Double = 0
    @AppStorage("calc_fuel_price") private var fuelPrice: Double = 0
    @AppStorage("calc_km_year") private var kmYear: Double = 15000
    @AppStorage("calc_service") private var service: Double = 0
    @AppStorage("calc_tires") private var tires: Double = 0
    @State private var power: Double = 0
    @State private var consumption: Double = 0

    private var tax: Double { power * taxRate }
    private var fuel: Double { kmYear / 100 * consumption * fuelPrice }
    private var year: Double { tax + osago + kasko + fuel + service + tires }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(listing.title), \(String(listing.year))").font(.subheadline).foregroundStyle(.secondary)
                        HStack(alignment: .firstTextBaseline) {
                            Text(Fmt.price(Int(year / 12))).font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.accent).contentTransition(.numericText())
                            Text("в месяц").foregroundStyle(.secondary)
                        }
                        Text("\(Fmt.price(Int(year))) в год").font(.subheadline.weight(.semibold))
                        if year > 0 { bar }
                    }
                    .animation(.snappy, value: year)
                }
                Section {
                    field("Мощность, л.с.", $power)
                    field("Ставка налога, ₽ за л.с.", $taxRate)
                    Button("Узнать ставку своего региона (ФНС)") { if let u = URL(string: "https://www.nalog.gov.ru/rn77/service/tax/") { openURL(u) } }.font(.footnote)
                    InfoRow(title: "Налог в год", value: Fmt.price(Int(tax)))
                } header: { Text("Транспортный налог") } footer: { Text("Ставку устанавливает регион, и в 2026 году во многих регионах её повысили. Для машин дороже 10 млн ₽ действует повышающий коэффициент — проверьте в калькуляторе ФНС.") }
                Section("Страховка в год") {
                    field("ОСАГО, ₽", $osago)
                    field("КАСКО, ₽ (если нужно)", $kasko)
                }
                Section {
                    field("Пробег в год, км", $kmYear)
                    field("Расход, л на 100 км", $consumption)
                    field(listing.engineType == "electric" ? "Цена кВт·ч, ₽" : "Цена литра, ₽", $fuelPrice)
                    InfoRow(title: "Топливо в год", value: Fmt.price(Int(fuel)))
                } header: { Text(listing.engineType == "electric" ? "Зарядка" : "Топливо") } footer: { Text("Расход — из объявления, если продавец его указал. Реальный зависит от сезона и стиля езды.") }
                Section("Обслуживание в год") {
                    field("ТО и ремонт, ₽", $service)
                    field("Шины и шиномонтаж, ₽", $tires)
                }
                Section { Text("Не учтены потеря стоимости при перепродаже, парковка, штрафы и кредит.").font(.footnote).foregroundStyle(.secondary) }
            }
            .navigationTitle("Стоимость владения")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                power = Double(listing.powerHp ?? 0)
                consumption = listing.fuelConsumption ?? 0
            }
        }
        .presentationDetents([.large])
    }

    private var bar: some View {
        let parts: [(String, Double, Color)] = [("Налог", tax, .orange), ("Страховка", osago + kasko, .blue), ("Топливо", fuel, Theme.accent), ("Обслуживание", service + tires, .teal)]
        return VStack(alignment: .leading, spacing: 6) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(parts.filter { $0.1 > 0 }, id: \.0) { p in RoundedRectangle(cornerRadius: 4).fill(p.2).frame(width: max(4, g.size.width * p.1 / max(year, 1))) }
                }
            }
            .frame(height: 10)
            FlowLayout(spacing: 10) {
                ForEach(parts.filter { $0.1 > 0 }, id: \.0) { p in
                    HStack(spacing: 4) { Circle().fill(p.2).frame(width: 8, height: 8); Text("\(p.0) \(Int(p.1 / max(year, 1) * 100))%").font(.caption2) }
                }
            }
        }
    }

    private func field(_ title: String, _ v: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: v, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 120)
        }
    }
}

// MARK: - Договор купли-продажи (шаблон PDF)

/// Типовой договор купли-продажи ТС между физлицами с данными из объявления.
/// Паспортные данные сторон не заполняются автоматически — их вписывают от руки или в PDF-редакторе.
enum ContractPDF {
    static func make(_ l: ListingDetail) -> URL? {
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)   // A4
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Договор купли-продажи \(l.brand) \(l.model).pdf")
        let r = UIGraphicsPDFRenderer(bounds: page)
        let line = "______________________________"
        let date = Date().formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ru_RU")))
        let body = """
        г. \(l.city)                                                                                                    «___» __________ 20__ г.

        Мы, нижеподписавшиеся:
        Продавец: \(line)\(line), паспорт серия ______ № __________, выдан \(line)\(line), зарегистрирован по адресу: \(line)\(line),
        и Покупатель: \(line)\(line), паспорт серия ______ № __________, выдан \(line)\(line), зарегистрирован по адресу: \(line)\(line),
        заключили настоящий договор о нижеследующем:

        1. Продавец передаёт в собственность Покупателю, а Покупатель принимает и оплачивает транспортное средство:
           Марка, модель: \(l.brand) \(l.model)\(l.generation.map { " (\($0))" } ?? "")
           Идентификационный номер (VIN): \(l.canManage == true ? (l.vin ?? line) : line)
           Год выпуска: \(l.year)          Цвет: \(l.color ?? "__________")
           Мощность двигателя: \(l.powerHp.map { "\($0) л.с." } ?? "_______")          Пробег по одометру: \(Fmt.km(l.mileage))
           Паспорт ТС (ПТС/ЭПТС) № \(line), выдан \(line)
           Свидетельство о регистрации ТС № \(line)
           Государственный регистрационный знак: ______________

        2. Указанное транспортное средство принадлежит Продавцу на праве собственности. Со слов Продавца, ТС никому не продано, не заложено, в споре и под арестом не состоит.

        3. Стоимость транспортного средства составляет \(Fmt.price(l.price)) (____________________________________________ рублей).

        4. Покупатель передал, а Продавец получил денежные средства в размере, указанном в п. 3, полностью.

        5. Транспортное средство передано Покупателю вместе с ключами (____ шт.) и документами, указанными в п. 1. Покупатель осмотрел ТС и претензий к его техническому состоянию не имеет.

        6. Право собственности на ТС переходит к Покупателю с момента подписания настоящего договора. Покупатель обязан в течение 10 дней зарегистрировать ТС на своё имя в Госавтоинспекции.

        7. Договор составлен в трёх экземплярах, имеющих одинаковую юридическую силу: по одному для каждой из сторон и один для регистрирующего органа.

        Деньги получил, ТС передал:                              Деньги передал, ТС получил:
        Продавец ____________ / __________________ /              Покупатель ____________ / __________________ /
        """
        do {
            try r.writePDF(to: url) { ctx in
                ctx.beginPage()
                let title: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 15)]
                NSString(string: "ДОГОВОР КУПЛИ-ПРОДАЖИ ТРАНСПОРТНОГО СРЕДСТВА").draw(at: CGPoint(x: 90, y: 40), withAttributes: title)
                let p = NSMutableParagraphStyle(); p.lineSpacing = 2.5
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 9.8), .paragraphStyle: p]
                NSString(string: body).draw(in: CGRect(x: 40, y: 72, width: 515, height: 720), withAttributes: attrs)
                let foot: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: UIColor.gray]
                NSString(string: "Шаблон сформирован в приложении «Автомаркет» \(date). Это типовая форма, а не юридическая консультация. При сомнениях обратитесь к юристу.")
                    .draw(in: CGRect(x: 40, y: 805, width: 515, height: 30), withAttributes: foot)
            }
            return url
        } catch { return nil }
    }
}

// MARK: - Личная заметка к объявлению (видна только вам)

enum ListingNotes {
    static func get(_ id: String) -> String { UserDefaults.standard.string(forKey: "am_note_\(id)") ?? "" }
    static func set(_ id: String, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { UserDefaults.standard.removeObject(forKey: "am_note_\(id)") } else { UserDefaults.standard.set(t, forKey: "am_note_\(id)") }
    }
}

struct NoteSheet: View {
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text("Видна только вам, хранится на телефоне").font(.footnote).foregroundStyle(.secondary)
                TextEditor(text: $text).scrollContentBackground(.hidden).padding(10).glassCard(18).frame(minHeight: 180)
                HStack {
                    ForEach(["Звонил", "Торг до ", "Смотреть в выходные"], id: \.self) { s in Chip(title: s) { text += (text.isEmpty ? "" : "\n") + s } }
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Заметка").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { ListingNotes.set(id, text); dismiss() } } }
            .onAppear { text = ListingNotes.get(id) }
        }
        .presentationDetents([.medium])
    }
}
