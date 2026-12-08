import SwiftUI
import PhotosUI
import CoreLocation
import VisionKit

/// Вкладка «Продать»: приглашение войти или мастер публикации
struct SellRootView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        Group {
            if app.isSignedIn { SellWizard() }
            else {
                ScrollView {
                    VStack(spacing: 20) {
                        SignInPrompt(title: "Продайте автомобиль", message: "Войдите, чтобы разместить объявление. Это бесплатно: до 3 активных объявлений в личном профиле.", icon: "car.badge.gearshape")
                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Label("Публикация за 5 минут", systemImage: "bolt.fill")
                                Label("Сканирование VIN камерой", systemImage: "barcode.viewfinder")
                                Label("Сравнение цены с рынком", systemImage: "chart.bar.xaxis")
                                Label("Свой магазин для перекупщиков и салонов", systemImage: "storefront.fill")
                            }
                            .font(.subheadline.weight(.medium))
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.top, 40)
                }
                .appBackground()
                .navigationTitle("Продать")
            }
        }
    }
}

struct SellWizard: View {
    @Environment(AppState.self) private var app
    @State private var d = SellDraft.load()
    @State private var error: String?
    @State private var publishing = false
    @State private var uploadProgress: Double = 0
    @State private var showPreview = false
    @State private var forward = true

    static let titles = ["Марка", "Модель", "Год и поколение", "Характеристики", "Пробег и состояние", "VIN", "Цена", "Описание", "Фото и видео", "Местоположение", "Контакты", "Где публикуем"]

    var body: some View {
        VStack(spacing: 0) {
            progress
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(Self.titles[d.step]).font(.largeTitle.bold())
                    step
                        .id(d.step)
                        .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                    if let error {
                        Label(error, systemImage: "exclamationmark.circle.fill").font(.footnote.weight(.medium)).foregroundStyle(Theme.danger)
                            .transition(.opacity)
                    }
                }
                .padding(20)
                .padding(.bottom, 150)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .appBackground()
        .navigationTitle("Новое объявление")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showPreview = true } label: { Label("Предпросмотр", systemImage: "eye") }
                    Button(role: .destructive) { withAnimation { SellDraft.clear(); d = SellDraft() } } label: { Label("Начать заново", systemImage: "trash") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .safeAreaInset(edge: .bottom) { nav }
        .onChange(of: d) { _, v in var c = v; c.updatedAt = .now; c.save() }
        .sheet(isPresented: $showPreview) { PreviewSheet(d: d) }
        .onAppear { if UserDefaults.standard.bool(forKey: "am_open_capture") { d.step = 8 } }
        .onAppear { if d.isEmpty, d.storeId == nil, let s = app.activeStoreId, app.me?.stores.contains(where: { $0.id == s }) == true { d.storeId = s } }
    }

    private var progress: some View {
        VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(Theme.accentGradient).frame(width: g.size.width * CGFloat(d.step + 1) / CGFloat(Self.titles.count))
                }
            }
            .frame(height: 6)
            HStack {
                Text("Шаг \(d.step + 1) из \(Self.titles.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if !d.isEmpty { Label("Черновик сохранён", systemImage: "checkmark.icloud").font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(.horizontal, 20).padding(.top, 8)
        .animation(.spring, value: d.step)
    }

    private var nav: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                if d.step > 0 {
                    Button { go(-1) } label: { Image(systemName: "chevron.left").font(.headline).frame(width: 30).padding(.vertical, 6) }
                        .buttonStyle(.glass).controlSize(.large).accessibilityLabel("Назад")
                }
                if d.step == Self.titles.count - 1 {
                    GlassButton(title: publishing ? "Публикуем… \(Int(uploadProgress * 100))%" : "Опубликовать", icon: "paperplane.fill", style: .prominent, isLoading: publishing) { Task { await publish() } }
                } else {
                    GlassButton(title: [5, 7].contains(d.step) ? "Далее (можно пропустить)" : "Далее", icon: "chevron.right", style: .prominent) { go(1) }
                }
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 80)
    }

    private func go(_ delta: Int) {
        if delta > 0, let p = d.problem(at: d.step) { withAnimation { error = p }; Haptics.tap(.warning); return }
        error = nil
        forward = delta > 0
        Haptics.tap(.select)
        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { d.step = max(0, min(Self.titles.count - 1, d.step + delta)) }
    }

    @ViewBuilder private var step: some View {
        switch d.step {
        case 0: BrandStep(d: $d) { go(1) }
        case 1: ModelStep(d: $d) { go(1) }
        case 2: YearStep(d: $d)
        case 3: SpecsStep(d: $d)
        case 4: ConditionStep(d: $d)
        case 5: VinStep(d: $d)
        case 6: PriceStep(d: $d)
        case 7: DescriptionStep(d: $d)
        case 8: PhotosStep(d: $d)
        case 9: LocationStep(d: $d)
        case 10: ContactsStep(d: $d)
        default: TargetStep(d: $d, onPreview: { showPreview = true })
        }
    }

    private func publish() async {
        for i in 0..<Self.titles.count { if let p = d.problem(at: i) { withAnimation { d.step = i; error = p }; return } }
        publishing = true; uploadProgress = 0
        defer { publishing = false }
        do {
            // 1. загружаем фото, которые ещё не на сервере
            let pending = d.photos.indices.filter { d.photos[$0].remote == nil }
            for (n, i) in pending.enumerated() {
                guard let data = try? Data(contentsOf: d.photos[i].url) else { continue }
                let r = try await API.shared.upload(data, contentType: "image/jpeg")
                d.photos[i].remote = r.key
                uploadProgress = Double(n + 1) / Double(max(pending.count, 1)) * 0.9
            }
            // 2. создаём объявление
            struct Created: Decodable { let id: String; let status: String?; let notice: String? }
            let c: Created = try await API.shared.post("/v1/listings", d.payload(publish: true))
            uploadProgress = 1
            Haptics.celebrate()
            SellDraft.clear()
            d = SellDraft()
            NotificationCenter.default.post(name: .amListingsChanged, object: nil)
            app.flash(c.notice ?? (c.status == "active" ? "Объявление опубликовано!" : "Объявление отправлено на проверку"))
            app.push(.listing(c.id))
        } catch {
            Haptics.tap(.error)
            withAnimation { self.error = error.localizedDescription }
        }
    }
}

// MARK: - Шаги

private struct BrandStep: View {
    @Binding var d: SellDraft
    var next: () -> Void
    @State private var brands: [Brand] = []
    @State private var q = ""
    @State private var failed: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Поиск марки", text: $q).padding(14).glassCard(16)
            if let failed { ErrorStateView(message: failed) { Task { await load() } } }
            if brands.isEmpty && failed == nil { ProgressView().frame(maxWidth: .infinity).padding() }
            let list = q.isEmpty ? brands : brands.filter { $0.name.localizedCaseInsensitiveContains(q) }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(list) { b in
                    Button {
                        if d.brandId != b.id { d.modelId = nil; d.modelName = ""; d.generationId = nil; d.generationName = "" }
                        d.brandId = b.id; d.brandName = b.name; next()
                    } label: {
                        Text(b.name).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundStyle(d.brandId == b.id ? .white : .primary)
                            .glassEffect(d.brandId == b.id ? .regular.tint(Theme.accent).interactive() : .regular.interactive(), in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task { await load() }
    }
    private func load() async {
        failed = nil
        do { let r: Items<Brand> = try await API.shared.get("/v1/catalog/brands"); brands = r.items } catch { failed = error.localizedDescription }
    }
}

private struct ModelStep: View {
    @Binding var d: SellDraft
    var next: () -> Void
    @State private var models: [CarModel] = []
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(d.brandName).font(.headline).foregroundStyle(.secondary)
            if models.isEmpty { ProgressView().frame(maxWidth: .infinity).padding() }
            ForEach(models) { m in
                Button { d.modelId = m.id; d.modelName = m.name; d.generationId = nil; next() } label: {
                    HStack { Text(m.name).font(.body.weight(.medium)); Spacer(); if d.modelId == m.id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent) } }
                        .padding(16).glassCard(16, interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: d.brandId) {
            guard let b = d.brandId else { return }
            if let r: Items<CarModel> = try? await API.shared.get("/v1/catalog/brands/\(b)/models") { models = r.items }
        }
    }
}

private struct YearStep: View {
    @Binding var d: SellDraft
    @State private var gens: [Generation] = []
    private var years: [Int] { Array((1950...(Calendar.current.component(.year, from: .now) + 1)).reversed()) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("Год", selection: Binding(get: { d.year ?? Calendar.current.component(.year, from: .now) }, set: { d.year = $0 })) {
                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
            }
            .pickerStyle(.wheel).frame(height: 150).glassCard()
            .onAppear { if d.year == nil { d.year = Calendar.current.component(.year, from: .now) - 3 } }
            if !gens.isEmpty {
                Text("Поколение").font(.headline)
                ForEach(gens.filter { g in (d.year ?? 0) >= g.yearFrom && (d.year ?? 0) <= (g.yearTo ?? 3000) }) { g in
                    Chip(title: "\(g.name) (\(g.yearFrom)–\(g.yearTo.map(String.init) ?? "н.в."))", selected: d.generationId == g.id) {
                        d.generationId = g.id; d.generationName = g.name
                    }
                }
            }
        }
        .task(id: d.modelId) {
            guard let m = d.modelId else { return }
            if let r: Items<Generation> = try? await API.shared.get("/v1/catalog/models/\(m)/generations") { gens = r.items }
        }
    }
}

private struct SpecsStep: View {
    @Binding var d: SellDraft
    static let commonOptions = ["Климат-контроль", "Подогрев сидений", "Подогрев руля", "Камера заднего вида", "Парктроники", "Кожаный салон",
                                "Люк / панорама", "Навигация", "CarPlay / Android Auto", "Адаптивный круиз", "Бесключевой доступ", "Электропривод багажника",
                                "LED-фары", "Вентиляция сидений", "Зимние шины в комплекте", "Сервисная книжка"]
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            pick("Кузов", Dict.body.map { ($0.0, $0.1) }, $d.bodyType)
            pick("Двигатель", Dict.engine, $d.engineType)
            HStack(spacing: 10) {
                num("Объём, л", value: $d.engineVolume)
                intField("Мощность, л.с.", value: $d.powerHp)
            }
            pick("Коробка", Dict.transmission, $d.transmission)
            pick("Привод", Dict.drive, $d.drive)
            VStack(alignment: .leading, spacing: 8) {
                Text("Цвет").font(.headline)
                FlowLayout(spacing: 8) { ForEach(Dict.colors, id: \.0) { c in Chip(title: c.0, selected: d.color == c.0) { d.color = c.0 } } }
            }
            HStack(spacing: 10) { intField("Дверей", value: $d.doors); intField("Мест", value: $d.seats) }
            HStack(spacing: 10) { num("Расход, л/100", value: $d.fuelConsumption); num("Разгон 0–100, с", value: $d.acceleration) }
            TextField("Комплектация (например, Prestige)", text: $d.trim).padding(14).glassCard(14)
            VStack(alignment: .leading, spacing: 8) {
                Text("Оборудование").font(.headline)
                FlowLayout(spacing: 8) {
                    ForEach(Self.commonOptions, id: \.self) { o in
                        Chip(title: o, selected: d.options.contains(o)) { if let i = d.options.firstIndex(of: o) { d.options.remove(at: i) } else { d.options.append(o) } }
                    }
                }
            }
        }
    }
    private func pick(_ t: String, _ list: [(String, String)], _ b: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t).font(.headline)
            FlowLayout(spacing: 8) { ForEach(list, id: \.0) { x in Chip(title: x.1, selected: b.wrappedValue == x.0) { b.wrappedValue = x.0 } } }
        }
    }
    private func num(_ t: String, value: Binding<Double?>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.caption).foregroundStyle(.secondary)
            TextField("—", value: value, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).padding(14).glassCard(14)
        }
    }
    private func intField(_ t: String, value: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.caption).foregroundStyle(.secondary)
            TextField("—", value: value, format: .number).keyboardType(.numberPad).padding(14).glassCard(14)
        }
    }
}

private struct ConditionStep: View {
    @Binding var d: SellDraft
    @State private var work = ""
    @State private var wDate = ""
    @State private var wKm: Int?
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Пробег, км").font(.headline)
                TextField("Например, 45 000", value: $d.mileage, format: .number).keyboardType(.numberPad).font(.title2.bold()).padding(16).glassCard(16)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Состояние").font(.headline)
                FlowLayout(spacing: 8) { ForEach(Dict.condition, id: \.0) { c in Chip(title: c.1, selected: d.condition == c.0) { d.condition = c.0 } } }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Владельцев по ПТС").font(.headline)
                Picker("Владельцев", selection: Binding(get: { d.ownersCount ?? 0 }, set: { d.ownersCount = $0 == 0 ? nil : $0 })) {
                    Text("—").tag(0); ForEach(1...5, id: \.self) { Text($0 == 5 ? "5+" : "\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("История обслуживания").font(.headline)
                ForEach(Array(d.service.enumerated()), id: \.offset) { i, r in
                    HStack {
                        VStack(alignment: .leading) { Text(r.work ?? "").font(.subheadline.weight(.medium)); Text([r.date, r.mileage.map { Fmt.km($0) }].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        Button { d.service.remove(at: i) } label: { Image(systemName: "trash").foregroundStyle(Theme.danger) }.buttonStyle(.plain)
                    }
                    .padding(12).glassCard(14)
                }
                VStack(spacing: 8) {
                    TextField("Что делали (ТО, замена масла…)", text: $work)
                    HStack { TextField("Дата (мм.гггг)", text: $wDate); TextField("Пробег", value: $wKm, format: .number).keyboardType(.numberPad) }
                }
                .padding(14).glassCard(14)
                GlassButton(title: "Добавить запись", icon: "plus") {
                    guard !work.isEmpty else { return }
                    d.service.append(ServiceRecord(date: wDate.isEmpty ? nil : wDate, mileage: wKm, work: work))
                    work = ""; wDate = ""; wKm = nil
                }
                .disabled(work.isEmpty)
            }
        }
    }
}

private struct VinStep: View {
    @Binding var d: SellDraft
    @State private var scanning = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("VIN повышает доверие покупателей и защищает от дублей. Он виден покупателям частично.").font(.subheadline).foregroundStyle(.secondary)
            TextField("17 символов", text: Binding(get: { d.vin }, set: { d.vin = VIN.normalize($0).prefix(17).map(String.init).joined() }))
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                .padding(16).glassCard(16)
            if DataScannerViewController.isSupported {
                GlassButton(title: "Сканировать камерой", icon: "barcode.viewfinder") { scanning = true }
            }
            if VIN.isValid(d.vin) {
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Формат VIN корректный", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.success).font(.subheadline.weight(.semibold))
                        if let r = VIN.region(d.vin) { InfoRow(title: "Регион производства", value: r) }
                        let ys = VIN.modelYear(d.vin)
                        if !ys.isEmpty {
                            InfoRow(title: "Модельный год по VIN", value: ys.map(String.init).joined(separator: " или "))
                            if let y = d.year, !ys.contains(y) {
                                Text("Год в объявлении (\(String(y))) не совпадает с VIN. Проверьте данные.").font(.footnote).foregroundStyle(Theme.warning)
                            }
                        }
                        Text("Автозаполнение характеристик по VIN требует платного поставщика данных и пока не подключено.").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            } else if !d.vin.isEmpty {
                Text("\(d.vin.count) из 17 символов").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $scanning) {
            VINScannerView { code in d.vin = code; scanning = false; Haptics.tap(.success) }
                .ignoresSafeArea()
        }
    }
}

/// Распознавание VIN камерой (VisionKit)
struct VINScannerView: UIViewControllerRepresentable {
    var onFound: (String) -> Void
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.text()], qualityLevel: .accurate, recognizesMultipleItems: true, isHighFrameRateTrackingEnabled: false, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { try? vc.startScanning() }
        return vc
    }
    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onFound: (String) -> Void
        var done = false
        init(onFound: @escaping (String) -> Void) { self.onFound = onFound }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for item in allItems {
                if case .text(let t) = item {
                    for word in t.transcript.components(separatedBy: .whitespacesAndNewlines) where VIN.isValid(word) {
                        done = true
                        s.stopScanning()
                        DispatchQueue.main.async { self.onFound(VIN.normalize(word)) }
                        return
                    }
                }
            }
        }
    }
}

private struct PriceStep: View {
    @Binding var d: SellDraft
    @State private var market: (count: Int, median: Int, min: Int, max: Int)?
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Цена, ₽", value: $d.price, format: .number).keyboardType(.numberPad)
                .font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.accent).padding(18).glassCard(20)
            if let m = market {
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Похожие на площадке: \(d.brandName) \(d.modelName), \(String((d.year ?? 0) - 1))–\(String((d.year ?? 0) + 1))").font(.subheadline.weight(.semibold))
                        InfoRow(title: "Медиана", value: Fmt.price(m.median))
                        InfoRow(title: "Диапазон", value: "\(Fmt.priceShort(m.min)) – \(Fmt.priceShort(m.max))")
                        if let p = d.price {
                            let diff = Double(p - m.median) / Double(max(m.median, 1)) * 100
                            Text(abs(diff) < 5 ? "Цена в рынке — хорошо продаётся" : diff < 0 ? "Ниже рынка на \(Int(-diff))% — продастся быстро" : "Выше рынка на \(Int(diff))% — объясните в описании почему")
                                .font(.footnote.weight(.medium)).foregroundStyle(abs(diff) < 5 ? Theme.success : diff < 0 ? Theme.success : Theme.warning)
                        }
                        Text("По \(Fmt.plural(m.count, "объявлению", "объявлениям", "объявлениям")) — данные площадки").font(.caption2).foregroundStyle(.tertiary)
                    }
                }
            } else {
                Text("Похожих объявлений пока мало, чтобы подсказать цену.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task {
            guard let m = d.modelId, let y = d.year else { return }
            let q = [URLQueryItem(name: "model_id", value: "\(m)"), URLQueryItem(name: "year_from", value: "\(y - 1)"), URLQueryItem(name: "year_to", value: "\(y + 1)"), URLQueryItem(name: "limit", value: "50")]
            if let p: Page<ListingCard> = try? await API.shared.get("/v1/listings", q), p.items.count >= 3 {
                let prices = p.items.map(\.price).sorted()
                market = (prices.count, prices[prices.count / 2], prices.first!, prices.last!)
            }
        }
    }
}

private struct DescriptionStep: View {
    @Binding var d: SellDraft
    private let hints = ["Один владелец", "Обслуживался у дилера", "Не битый, не крашеный", "Два комплекта резины", "Торг уместен", "Обмен не интересует"]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextEditor(text: $d.description).frame(minHeight: 200).scrollContentBackground(.hidden).padding(12).glassCard(18)
                .overlay(alignment: .topLeading) { if d.description.isEmpty { Text("Расскажите об истории автомобиля, состоянии и причине продажи").foregroundStyle(.tertiary).padding(20).allowsHitTesting(false) } }
            Text("Быстрые фразы").font(.headline)
            FlowLayout(spacing: 8) {
                ForEach(hints, id: \.self) { h in Chip(title: h, icon: "plus") { d.description += (d.description.isEmpty ? "" : ". ") + h } }
            }
            Text("\(d.description.count) / 5000").font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct PhotosStep: View {
    @Binding var d: SellDraft
    @State private var picks: [PhotosPickerItem] = []
    @State private var loading = false
    @State private var showCamera = false
    @State private var showCapture = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button { showCapture = true } label: {
                HStack(spacing: 14) {
                    Image(systemName: "camera.viewfinder").font(.system(size: 30)).foregroundStyle(.white)
                        .frame(width: 56, height: 56).background(Theme.accentGradient, in: .rect(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Снять по шаблону").font(.headline)
                        Text("9 ракурсов: спереди, сзади, бока, салон. Машина встаёт ровно в рамку, телефон проверит, что она в кадре").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .padding(14).glassEffect(.regular.tint(Theme.accent.opacity(0.18)).interactive(), in: .rect(cornerRadius: 22))
            }
            .buttonStyle(.plain)
            Text("Первое фото — главное. Удерживайте фото, чтобы сделать главным, переставить или удалить.").font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                PhotosPicker(selection: $picks, maxSelectionCount: max(1, 30 - d.photos.count), matching: .images) {
                    Label("Галерея", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent).tint(Theme.accent).controlSize(.large)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: { Label("Камера", systemImage: "camera.fill").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.glass).controlSize(.large)
                }
            }
            if loading { ProgressView("Обрабатываем фото…").frame(maxWidth: .infinity) }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(d.photos.enumerated()), id: \.element.id) { i, p in
                    ZStack(alignment: .topLeading) {
                        Group {
                            if let img = p.image { Image(uiImage: img).resizable().scaledToFill() } else { Color.gray }
                        }
                        .frame(height: 100).frame(maxWidth: .infinity).clipped().clipShape(.rect(cornerRadius: 14))
                        if i == 0 { Badge(text: "Главное", icon: "star.fill").padding(6) }
                        if let w = p.warning { Badge(text: w, color: Theme.warning, icon: "exclamationmark.triangle.fill").padding(6).frame(maxHeight: .infinity, alignment: .bottom) }
                    }
                    .contextMenu {
                        if i > 0 { Button { move(i, to: 0) } label: { Label("Сделать главным", systemImage: "star") } }
                        if i > 0 { Button { move(i, to: i - 1) } label: { Label("Левее", systemImage: "arrow.left") } }
                        if i < d.photos.count - 1 { Button { move(i, to: i + 1) } label: { Label("Правее", systemImage: "arrow.right") } }
                        Button(role: .destructive) { withAnimation { _ = d.photos.remove(at: i) } } label: { Label("Удалить", systemImage: "trash") }
                    }
                }
            }
            Text("\(d.photos.count) из 30 фото").font(.caption).foregroundStyle(.secondary)
        }
        .onChange(of: picks) { _, items in Task { await add(items) } }
        .fullScreenCover(isPresented: $showCapture) {
            CarCaptureView { new in withAnimation { d.photos.append(contentsOf: new) } }
        }
        .onAppear { if UserDefaults.standard.bool(forKey: "am_open_capture") { UserDefaults.standard.set(false, forKey: "am_open_capture"); showCapture = true } }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in if let p = DraftPhoto.make(from: data) { d.photos.append(p) } }.ignoresSafeArea()
        }
    }
    private func move(_ from: Int, to: Int) {
        withAnimation(.spring) { let p = d.photos.remove(at: from); d.photos.insert(p, at: to) }
        Haptics.tap(.select)
    }
    private func add(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        loading = true
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let p = DraftPhoto.make(from: data) {
                withAnimation { d.photos.append(p) }
            }
        }
        picks = []
        loading = false
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (Data) -> Void
    @Environment(\.dismiss) private var dismiss
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController(); p.sourceType = .camera; p.delegate = context.coordinator; return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage, let d = img.jpegData(compressionQuality: 0.9) { parent.onImage(d) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

private struct LocationStep: View {
    @Binding var d: SellDraft
    @State private var locator = Locator()
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Город", text: $d.city).padding(16).glassCard(16)
            TextField("Регион (необязательно)", text: $d.region).padding(16).glassCard(16)
            GlassButton(title: locator.busy ? "Определяем…" : "Определить по геолокации", icon: "location.fill", isLoading: locator.busy) {
                Task {
                    if let r = await locator.locate() {
                        d.city = r.city ?? d.city; d.region = r.region ?? d.region
                        d.lat = r.coordinate.latitude; d.lng = r.coordinate.longitude
                    }
                }
            }
            if let e = locator.error { Text(e).font(.footnote).foregroundStyle(Theme.danger) }
            if d.lat != nil { Label("Точка на карте сохранена — автомобиль появится в поиске рядом", systemImage: "mappin.circle.fill").font(.footnote).foregroundStyle(Theme.success) }
        }
        .onAppear { if d.city.isEmpty, let c = UserDefaults.standard.string(forKey: "am_last_city") { d.city = c } }
        .onDisappear { if !d.city.isEmpty { UserDefaults.standard.set(d.city, forKey: "am_last_city") } }
    }
}

private struct ContactsStep: View {
    @Binding var d: SellDraft
    @State private var chatOnly = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: $chatOnly.animation()) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Только чат, номер скрыт").font(.headline)
                    Text("Никаких звонков от перекупщиков и спама — покупатели пишут в чат").font(.caption).foregroundStyle(.secondary)
                }
            }
            .tint(Theme.accent).padding(16).glassCard(16)
            .onChange(of: chatOnly) { _, v in if v { d.phone = "" } }
            if !chatOnly {
                TextField("+7 900 000-00-00", text: $d.phone).keyboardType(.phonePad).font(.title3.weight(.semibold)).padding(16).glassCard(16)
                Text("Номер видят только вошедшие пользователи.").font(.footnote).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Закупочная цена (для учёта)").font(.headline)
                TextField("За сколько купили, ₽ — необязательно", value: $d.purchasePrice, format: .number).keyboardType(.numberPad).padding(14).glassCard(14)
                Text("Видите только вы и ваш магазин. Нужна, чтобы считать прибыль.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear { chatOnly = d.phone.isEmpty && d.step == 10 && UserDefaults.standard.bool(forKey: "am_chat_only") }
        .onDisappear { UserDefaults.standard.set(chatOnly, forKey: "am_chat_only") }
    }
}

private struct TargetStep: View {
    @Binding var d: SellDraft
    var onPreview: () -> Void
    @Environment(AppState.self) private var app
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            option(nil, "Личный профиль", "Объявление от вашего имени", "person.fill")
            ForEach(app.me?.stores ?? []) { s in
                option(s.id, s.name, "От имени магазина · вы \(Dict.label(Dict.roles, s.role).lowercased())", "storefront.fill")
            }
            if (app.me?.stores ?? []).isEmpty {
                Button { app.push(.createStore, in: .profile) } label: {
                    Label("Создать магазин — для перекупщиков и салонов", systemImage: "plus.circle").font(.subheadline.weight(.medium))
                }
                .padding(.top, 4)
            }
            GlassButton(title: "Предпросмотр объявления", icon: "eye", action: onPreview).padding(.top, 8)
        }
    }
    private func option(_ id: String?, _ title: String, _ sub: String, _ icon: String) -> some View {
        let on = d.storeId == id
        return Button { d.storeId = id; Haptics.tap(.select) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).foregroundStyle(Theme.accent).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.headline); Text(sub).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title2).foregroundStyle(on ? Theme.accent : .secondary)
            }
            .padding(16)
            .glassEffect(on ? .regular.tint(Theme.accent.opacity(0.25)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
    }
}

private struct PreviewSheet: View {
    let d: SellDraft
    @Environment(AppState.self) private var app
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let img = d.photos.first?.image {
                        Image(uiImage: img).resizable().scaledToFill().frame(height: 240).clipped().clipShape(.rect(cornerRadius: 22))
                    } else { PhotoPlaceholder(title: "\(d.brandName) \(d.modelName)").frame(height: 240).clipShape(.rect(cornerRadius: 22)) }
                    Text("\(d.brandName) \(d.modelName) \(d.generationName)").font(.title.bold())
                    Text(d.year.map(String.init) ?? "").font(.headline).foregroundStyle(.secondary)
                    Text(d.price.map(Fmt.price) ?? "Цена не указана").font(.title2.weight(.heavy)).foregroundStyle(Theme.accent)
                    GlassCard {
                        VStack(spacing: 0) {
                            InfoRow(title: "Пробег", value: d.mileage.map(Fmt.km) ?? "—")
                            InfoRow(title: "Двигатель", value: [Dict.label(Dict.engine, d.engineType), Fmt.volume(d.engineVolume)].compactMap { $0 }.joined(separator: ", "))
                            InfoRow(title: "Коробка", value: Dict.label(Dict.transmission, d.transmission))
                            InfoRow(title: "Привод", value: Dict.label(Dict.drive, d.drive))
                            InfoRow(title: "Город", value: d.city)
                            InfoRow(title: "Продавец", value: d.storeId.flatMap { id in app.me?.stores.first { $0.id == id }?.name } ?? (app.me?.name ?? "Вы"))
                        }
                    }
                    if !d.description.isEmpty { Text(d.description) }
                    Text("Так объявление увидят покупатели").font(.caption).foregroundStyle(.secondary)
                }
                .padding(20)
            }
            .navigationTitle("Предпросмотр").navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Геолокация

@Observable
final class Locator: NSObject, CLLocationManagerDelegate {
    struct Result { var coordinate: CLLocationCoordinate2D; var city: String?; var region: String? }
    var busy = false
    var error: String?
    var last: CLLocationCoordinate2D?
    private let manager = CLLocationManager()
    private var cont: CheckedContinuation<CLLocation?, Never>?

    override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyHundredMeters }

    @MainActor
    func coordinate() async -> CLLocationCoordinate2D? {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { error = "Доступ к геолокации запрещён в Настройках"; return nil }
        let loc: CLLocation? = await withCheckedContinuation { c in cont = c; manager.requestLocation() }
        last = loc?.coordinate
        return loc?.coordinate
    }

    @MainActor
    func locate() async -> Result? {
        busy = true; error = nil
        defer { busy = false }
        guard let c = await coordinate() else { if error == nil { error = "Не удалось определить местоположение" }; return nil }
        let pm = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.latitude, longitude: c.longitude), preferredLocale: Locale(identifier: "ru_RU")).first
        return Result(coordinate: c, city: pm?.locality, region: pm?.administrativeArea)
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) { cont?.resume(returning: locs.last); cont = nil }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { cont?.resume(returning: nil); cont = nil }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        if m.authorizationStatus == .authorizedWhenInUse || m.authorizationStatus == .authorizedAlways, cont != nil { m.requestLocation() }
    }
}
