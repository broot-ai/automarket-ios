import SwiftUI
import UniformTypeIdentifiers

// MARK: - Учёт затрат на автомобиль

struct CostsView: View {
    let listingId: String
    let title: String
    @Environment(AppState.self) private var app
    @State private var data: CostsBundle?
    @State private var kind = "repair"
    @State private var amount: Int?
    @State private var note = ""
    @State private var purchase: Int?
    @State private var error: String?

    struct Cost: Codable, Identifiable, Hashable { var id: String; var kind: String; var amount: Int; var note: String?; var createdAt: Int; var author: String? }
    struct CostsBundle: Codable, Hashable { var items: [Cost]; var purchasePrice: Int?; var costsTotal: Int; var invested: Int; var price: Int; var status: String; var expectedProfit: Int? }
    static let kinds = [("repair", "Ремонт", "wrench.and.screwdriver.fill"), ("parts", "Запчасти", "gearshape.fill"), ("detailing", "Детейлинг", "sparkles"),
                        ("docs", "Документы", "doc.text.fill"), ("transport", "Доставка", "truck.box.fill"), ("other", "Другое", "ellipsis.circle.fill")]

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(Theme.danger) }
            if let d = data {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            stat("Вложено", Fmt.price(d.invested), .primary)
                            Spacer()
                            stat(d.status == "sold" ? "Прибыль" : "Ожидаемая прибыль", d.expectedProfit.map { ($0 >= 0 ? "+" : "") + Fmt.price($0) } ?? "—",
                                 (d.expectedProfit ?? 0) >= 0 ? Theme.success : Theme.danger)
                        }
                        if d.purchasePrice == nil { Text("Укажите закупочную цену, чтобы считать прибыль").font(.caption).foregroundStyle(Theme.warning) }
                        Text("Цена продажи: \(Fmt.price(d.price)). Видно только команде магазина — покупатели эти цифры не видят.").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                Section("Закупочная цена") {
                    HStack {
                        TextField("За сколько купили, ₽", value: $purchase, format: .number).keyboardType(.numberPad)
                        Button("Сохранить") { Task { await savePurchase() } }.disabled(purchase == nil)
                    }
                }
                Section("Добавить расход") {
                    Picker("Тип", selection: $kind) { ForEach(Self.kinds, id: \.0) { Label($0.1, systemImage: $0.2).tag($0.0) } }
                    TextField("Сумма, ₽", value: $amount, format: .number).keyboardType(.numberPad)
                    TextField("Комментарий (необязательно)", text: $note)
                    Button { Task { await add() } } label: { Label("Добавить", systemImage: "plus.circle.fill") }.disabled((amount ?? 0) <= 0)
                }
                Section("Расходы · \(Fmt.price(d.costsTotal))") {
                    if d.items.isEmpty { Text("Пока нет расходов").foregroundStyle(.secondary) }
                    ForEach(d.items) { c in
                        HStack {
                            Image(systemName: Self.kinds.first { $0.0 == c.kind }?.2 ?? "circle").foregroundStyle(Theme.accent).frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Self.kinds.first { $0.0 == c.kind }?.1 ?? c.kind).font(.subheadline.weight(.medium))
                                Text([c.note, c.author, Fmt.date(c.createdAt)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(Fmt.price(c.amount)).font(.subheadline.weight(.semibold))
                        }
                        .swipeActions { Button("Удалить", role: .destructive) { Task { await remove(c) } } }
                    }
                }
            } else { ProgressView() }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Учёт затрат")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    private func stat(_ t: String, _ v: String, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t).font(.caption).foregroundStyle(.secondary); Text(v).font(.title3.bold()).foregroundStyle(c) }
    }
    private func load() async {
        do { let d: CostsBundle = try await API.shared.get("/v1/listings/\(listingId)/costs"); data = d; purchase = d.purchasePrice; error = nil }
        catch { self.error = error.localizedDescription }
    }
    private func add() async {
        do { let _: OK = try await API.shared.post("/v1/listings/\(listingId)/costs", ["kind": kind, "amount": amount ?? 0, "note": note]); amount = nil; note = ""; Haptics.tap(.success); await load() }
        catch { app.flash(error.localizedDescription) }
    }
    private func remove(_ c: Cost) async {
        let _: OK? = try? await API.shared.delete("/v1/listings/\(listingId)/costs/\(c.id)"); await load()
    }
    private func savePurchase() async {
        do { let _: ListingCard = try await API.shared.patch("/v1/listings/\(listingId)", ["purchase_price": purchase ?? 0]); Haptics.tap(.success); await load() }
        catch { app.flash(error.localizedDescription) }
    }
}

/// Прибыль магазина: проданные автомобили и деньги в остатке
struct ProfitCard: View {
    let storeId: String
    struct Profit: Codable, Hashable { var sold: Int; var revenue: Int; var purchases: Int; var costs: Int; var profit: Int; var soldWithoutPurchase: Int; var stockCount: Int; var stockInvested: Int }
    @State private var p: Profit?
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label("Деньги магазина", systemImage: "banknote.fill").font(.headline)
                if let p {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Прибыль с продаж").font(.caption).foregroundStyle(.secondary)
                            Text((p.profit >= 0 ? "+" : "") + Fmt.price(p.profit)).font(.title2.bold()).foregroundStyle(p.profit >= 0 ? Theme.success : Theme.danger)
                            Text("\(Fmt.plural(p.sold, "продажа", "продажи", "продаж")) · выручка \(Fmt.priceShort(p.revenue))").font(.caption2).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("В машинах на продаже").font(.caption).foregroundStyle(.secondary)
                            Text(Fmt.priceShort(p.stockInvested)).font(.title3.bold())
                            Text(Fmt.plural(p.stockCount, "автомобиль", "автомобиля", "автомобилей")).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    if p.soldWithoutPurchase > 0 {
                        Text("У \(p.soldWithoutPurchase) проданных не указана закупка — прибыль по ним завышена").font(.caption2).foregroundStyle(Theme.warning)
                    }
                } else { ProgressView() }
            }
        }
        .task { p = try? await API.shared.get("/v1/stores/\(storeId)/profit") }
    }
}

// MARK: - Автоответ и шаблоны сообщений

struct StoreChatSettingsView: View {
    let storeId: String
    @Environment(AppState.self) private var app
    @State private var auto = ""
    @State private var templates: [String] = []
    @State private var newTemplate = ""
    @State private var loaded = false
    struct S: Codable { var autoReply: String; var templates: [String] }

    var body: some View {
        Form {
            Section {
                TextField("Например: Спасибо за интерес! Менеджер ответит в течение 15 минут", text: $auto, axis: .vertical).lineLimit(2...5)
            } header: { Text("Автоответ") } footer: { Text("Отправляется покупателю сразу после его первого сообщения в чате магазина. Пусто — автоответ выключен.") }
            Section {
                ForEach(templates, id: \.self) { t in Text(t) }
                    .onDelete { templates.remove(atOffsets: $0) }
                    .onMove { templates.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("Новый шаблон", text: $newTemplate)
                    Button { templates.append(newTemplate.trimmingCharacters(in: .whitespaces)); newTemplate = "" } label: { Image(systemName: "plus.circle.fill") }
                        .disabled(newTemplate.trimmingCharacters(in: .whitespaces).isEmpty || templates.count >= 20)
                }
            } header: { Text("Быстрые ответы · \(templates.count)/20") } footer: { Text("Появляются кнопками в чате у сотрудников. Свайп влево — удалить.") }
            if templates.isEmpty {
                Section {
                    Button("Добавить стандартный набор") {
                        templates = ["Да, автомобиль в наличии", "Можно посмотреть сегодня с 10 до 20", "Торг у капота", "Отправлю VIN и отчёт", "Возможен трейд-ин", "Поможем с кредитом"]
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Автоответы и шаблоны")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .confirmationAction) { Button("Сохранить") { Task { await save() } }.disabled(!loaded) }
        }
        .task {
            if let s: S = try? await API.shared.get("/v1/stores/\(storeId)/chat-settings") { auto = s.autoReply; templates = s.templates }
            loaded = true
        }
    }
    private func save() async {
        do { let _: S = try await API.shared.put2("/v1/stores/\(storeId)/chat-settings", ["auto_reply": auto, "templates": templates]); Haptics.tap(.success); app.flash("Сохранено") }
        catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Импорт объявлений

struct StoreImportView: View {
    let storeId: String
    @Environment(AppState.self) private var app
    @State private var feedURL = ""
    @State private var picking = false
    @State private var running = false
    @State private var result: ImportResult?
    struct Skip: Codable, Hashable { var row: Int; var title: String; var reason: String }
    struct ImportResult: Codable, Hashable { var created: Int; var skipped: [Skip] }

    var body: some View {
        Form {
            Section {
                TextField("https://… ссылка на XML-фид Авито Автозагрузки", text: $feedURL).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button { Task { await run(["url": feedURL]) } } label: { Label("Загрузить по ссылке", systemImage: "link") }.disabled(!feedURL.hasPrefix("https://") || running)
            } header: { Text("Фид Авито") } footer: { Text("Тот же XML-файл, который салон отдаёт в Автозагрузку Авито. Мы читаем ваш собственный фид — сайты других площадок не парсятся.") }
            Section {
                Button { picking = true } label: { Label("Выбрать файл CSV или XML", systemImage: "doc.badge.plus") }.disabled(running)
            } header: { Text("Файл") } footer: {
                Text("CSV (Excel → «Сохранить как CSV»), первая строка — заголовки: марка;модель;год;цена;пробег;коробка;привод;кузов;двигатель;мощность;объём;цвет;описание;город;закупка;фото. Фото — ссылки через пробел. До 500 машин за раз.")
            }
            if running { Section { HStack { ProgressView(); Text("Импортируем…") } } }
            if let r = result {
                Section("Результат") {
                    Label("Добавлено: \(r.created)", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.success)
                    if !r.skipped.isEmpty {
                        Label("Пропущено: \(r.skipped.count)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                        ForEach(r.skipped, id: \.row) { s in
                            VStack(alignment: .leading, spacing: 2) { Text("Строка \(s.row): \(s.title)").font(.subheadline); Text(s.reason).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Импорт объявлений")
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .xml, .plainText, .text]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { app.flash("Не удалось прочитать файл"); return }
            let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1251) ?? ""
            Task { await run(["content": text]) }
        }
    }
    private func run(_ body: [String: Any]) async {
        running = true; defer { running = false }
        do {
            let r: ImportResult = try await API.shared.post("/v1/stores/\(storeId)/import", body)
            withAnimation { result = r }
            Haptics.tap(r.created > 0 ? .success : .warning)
            NotificationCenter.default.post(name: .amListingsChanged, object: nil)
        } catch { app.flash(error.localizedDescription) }
    }
}
