import SwiftUI

/// GlassFilterPanel — все фильтры каталога в нативной модальной панели
struct FilterPanel: View {
    @State var filter: SearchFilter
    var apply: (SearchFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var count: Int?
    @State private var countTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    group("Марка и модель") {
                        NavigationLink { BrandPicker(filter: $filter) } label: {
                            row("Марка", filter.brandNames.isEmpty ? "Любая" : filter.brandNames.joined(separator: ", "))
                        }
                        if filter.brandIds.count == 1 {
                            NavigationLink { ModelPicker(brandId: filter.brandIds[0], filter: $filter) } label: {
                                row("Модель", filter.modelNames.isEmpty ? "Любая" : filter.modelNames.joined(separator: ", "))
                            }
                        }
                        if filter.modelIds.count == 1 {
                            NavigationLink { GenerationPicker(modelId: filter.modelIds[0], selected: $filter.generationId) } label: {
                                row("Поколение", filter.generationId == nil ? "Любое" : "Выбрано")
                            }
                        }
                    }
                    group("Цена, ₽") { RangeFields(from: $filter.priceFrom, to: $filter.priceTo, step: 50_000) }
                    group("Год выпуска") { RangeFields(from: $filter.yearFrom, to: $filter.yearTo, step: 1) }
                    group("Пробег, км") { RangeFields(from: $filter.mileageFrom, to: $filter.mileageTo, step: 10_000) }
                    group("Кузов") { chips(Dict.body.map { ($0.0, $0.1) }, $filter.bodies) }
                    group("Двигатель") { chips(Dict.engine, $filter.engines) }
                    group("Объём двигателя, л") { DoubleRange(from: $filter.volumeFrom, to: $filter.volumeTo) }
                    group("Мощность, л.с.") { RangeFields(from: $filter.powerFrom, to: $filter.powerTo, step: 10) }
                    group("Коробка передач") { chips(Dict.transmission, $filter.transmissions) }
                    group("Привод") { chips(Dict.drive, $filter.drives) }
                    group("Цвет") { colorChips }
                    group("Владельцев по ПТС") {
                        Picker("Владельцев", selection: $filter.ownersMax) {
                            Text("Любое").tag(Int?.none)
                            Text("1").tag(Int?.some(1)); Text("Не более 2").tag(Int?.some(2)); Text("Не более 3").tag(Int?.some(3))
                        }
                        .pickerStyle(.segmented)
                    }
                    group("Состояние") { chips(Dict.condition, $filter.conditions) }
                    group("Где") {
                        TextField("Город", text: $filter.city).padding(14).glassCard(14)
                        TextField("Регион", text: $filter.region).padding(14).glassCard(14)
                    }
                    group("Продавец") {
                        chips([("private", "Частный продавец"), ("showroom", "Автосалон"), ("reseller", "Магазин перекупщика")], $filter.sellers)
                        Toggle(isOn: $filter.verifiedOnly) { Label("Только проверенные", systemImage: "checkmark.seal.fill") }
                            .tint(Theme.accent).padding(14).glassCard(14)
                    }
                }
                .padding(20)
                .padding(.bottom, 90)
            }
            .navigationTitle("Фильтры")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Закрыть", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Сбросить") { withAnimation { let q = filter.query; filter = SearchFilter(); filter.query = q } }
                        .disabled(filter.activeCount == 0)
                }
            }
            .safeAreaInset(edge: .bottom) {
                GlassButton(title: count.map { "Показать \(Fmt.plural($0, "автомобиль", "автомобиля", "автомобилей"))" } ?? "Показать", style: .prominent) {
                    apply(filter); dismiss()
                }
                .padding(.horizontal, 20).padding(.bottom, 8)
            }
            .task(id: filter) { await recount() }
        }
    }

    private func recount() async {
        try? await Task.sleep(nanoseconds: 350_000_000)
        if Task.isCancelled { return }
        var q = filter.queryItems
        q.append(URLQueryItem(name: "count", value: "1")); q.append(URLQueryItem(name: "limit", value: "1"))
        if let p: Page<ListingCard> = try? await API.shared.get("/v1/listings", q) { withAnimation { count = p.total } }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            c()
        }
    }
    private func row(_ t: String, _ v: String) -> some View {
        HStack { Text(t); Spacer(); Text(v).foregroundStyle(.secondary).lineLimit(1); Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
            .padding(14).glassCard(14, interactive: true).foregroundStyle(.primary)
    }
    private func chips(_ list: [(String, String)], _ sel: Binding<Set<String>>) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(list, id: \.0) { item in
                Chip(title: item.1, selected: sel.wrappedValue.contains(item.0)) {
                    if sel.wrappedValue.contains(item.0) { sel.wrappedValue.remove(item.0) } else { sel.wrappedValue.insert(item.0) }
                }
            }
        }
    }
    private var colorChips: some View {
        FlowLayout(spacing: 10) {
            ForEach(Dict.colors, id: \.0) { c in
                let on = filter.colors.contains(c.0)
                Button {
                    Haptics.tap(.select)
                    if on { filter.colors.remove(c.0) } else { filter.colors.insert(c.0) }
                } label: {
                    Circle().fill(Color(hex: c.1)).frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(.white.opacity(0.3)))
                        .overlay { if on { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(c.0 == "Белый" ? .black : .white) } }
                        .padding(3)
                        .overlay(Circle().strokeBorder(on ? Theme.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(c.0).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct RangeFields: View {
    @Binding var from: Int?
    @Binding var to: Int?
    var step: Int
    var body: some View {
        HStack(spacing: 10) {
            field("от", $from)
            field("до", $to)
        }
    }
    private func field(_ p: String, _ v: Binding<Int?>) -> some View {
        TextField(p, value: v, format: .number)
            .keyboardType(.numberPad)
            .padding(14).glassCard(14)
    }
}
struct DoubleRange: View {
    @Binding var from: Double?
    @Binding var to: Double?
    var body: some View {
        HStack(spacing: 10) {
            TextField("от", value: $from, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).padding(14).glassCard(14)
            TextField("до", value: $to, format: .number.precision(.fractionLength(0...1))).keyboardType(.decimalPad).padding(14).glassCard(14)
        }
    }
}

// MARK: - Выбор марки/модели/поколения

struct BrandPicker: View {
    @Binding var filter: SearchFilter
    @State private var brands: [Brand] = []
    @State private var q = ""
    @State private var error: String?
    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(Theme.danger) }
            let list = q.isEmpty ? brands : brands.filter { $0.name.localizedCaseInsensitiveContains(q) }
            if q.isEmpty && !brands.isEmpty {
                Section("Популярные") { ForEach(list.filter { ($0.popular ?? 0) == 1 }) { brandRow($0) } }
            }
            Section(q.isEmpty ? "Все марки" : "Результаты") { ForEach(list) { brandRow($0) } }
        }
        .searchable(text: $q, prompt: "Марка")
        .navigationTitle("Марка")
        .toolbar { Button("Сбросить") { filter.brandIds = []; filter.brandNames = []; filter.modelIds = []; filter.modelNames = [] } }
        .task {
            do { let r: Items<Brand> = try await API.shared.get("/v1/catalog/brands"); brands = r.items.sorted { $0.name < $1.name } }
            catch { self.error = error.localizedDescription }
        }
    }
    private func brandRow(_ b: Brand) -> some View {
        let on = filter.brandIds.contains(b.id)
        return Button {
            Haptics.tap(.select)
            if on { filter.brandIds.removeAll { $0 == b.id }; filter.brandNames.removeAll { $0 == b.name } }
            else { filter.brandIds.append(b.id); filter.brandNames.append(b.name) }
            filter.modelIds = []; filter.modelNames = []; filter.generationId = nil
        } label: {
            HStack {
                Text(b.name).foregroundStyle(.primary)
                Spacer()
                if let c = b.count, c > 0 { Text("\(c)").foregroundStyle(.secondary) }
                if on { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
    }
}

struct ModelPicker: View {
    let brandId: Int
    @Binding var filter: SearchFilter
    @State private var models: [CarModel] = []
    var body: some View {
        List(models) { m in
            let on = filter.modelIds.contains(m.id)
            Button {
                Haptics.tap(.select)
                if on { filter.modelIds.removeAll { $0 == m.id }; filter.modelNames.removeAll { $0 == m.name } }
                else { filter.modelIds.append(m.id); filter.modelNames.append(m.name) }
                filter.generationId = nil
            } label: {
                HStack { Text(m.name).foregroundStyle(.primary); Spacer(); if on { Image(systemName: "checkmark").foregroundStyle(Theme.accent) } }
            }
        }
        .navigationTitle("Модель")
        .task { if let r: Items<CarModel> = try? await API.shared.get("/v1/catalog/brands/\(brandId)/models") { models = r.items } }
    }
}

struct GenerationPicker: View {
    let modelId: Int
    @Binding var selected: Int?
    @State private var gens: [Generation] = []
    @State private var loaded = false
    var body: some View {
        List {
            if loaded && gens.isEmpty { Text("Для этой модели поколения ещё не добавлены в справочник").foregroundStyle(.secondary) }
            ForEach(gens) { g in
                Button { selected = selected == g.id ? nil : g.id } label: {
                    HStack {
                        VStack(alignment: .leading) { Text(g.name).foregroundStyle(.primary); Text("\(g.yearFrom)–\(g.yearTo.map(String.init) ?? "н.в.")").font(.caption).foregroundStyle(.secondary) }
                        Spacer(); if selected == g.id { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                    }
                }
            }
        }
        .navigationTitle("Поколение")
        .task { if let r: Items<Generation> = try? await API.shared.get("/v1/catalog/models/\(modelId)/generations") { gens = r.items }; loaded = true }
    }
}

// MARK: - Перенос чипов по строкам

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 360
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, width: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > maxW, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += sz.width + spacing; rowH = max(rowH, sz.height); width = max(width, x - spacing)
        }
        return CGSize(width: proposal.width ?? width, height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing; rowH = max(rowH, sz.height)
        }
    }
}

extension Color {
    init(hex: String) {
        let v = UInt64(hex, radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
