import SwiftUI
import MapKit

/// Карта: автомобили и магазины рядом, кластеры, радиус, маршрут
struct MapSearchView: View {
    @State var filter: SearchFilter
    @Environment(AppState.self) private var app
    @State private var position: MapCameraPosition = .automatic
    @State private var region: MKCoordinateRegion?
    @State private var cars: [ListingCard] = []
    @State private var stores: [StoreBrief] = []
    @State private var selected: ListingCard?
    @State private var selectedStore: StoreBrief?
    @State private var radius: Double = 0     // 0 — без радиуса (видимая область)
    @State private var showStores = true
    @State private var locator = Locator()
    @State private var loadTask: Task<Void, Never>?

    init(filter: SearchFilter) { _filter = State(initialValue: filter) }

    /// Кластеризация по сетке: чем дальше камера, тем крупнее ячейка
    private struct Cluster: Identifiable { let id: String; let coord: CLLocationCoordinate2D; let cars: [ListingCard] }
    private var clusters: [Cluster] {
        let span = region?.span.latitudeDelta ?? 1
        let cell = max(span / 10, 0.0005)
        var groups: [String: [ListingCard]] = [:]
        for c in cars { guard let co = c.coordinate else { continue }
            let key = "\(Int(floor(co.latitude / cell)))_\(Int(floor(co.longitude / cell)))"
            groups[key, default: []].append(c)
        }
        return groups.map { e in
            let k = e.key, v = e.value
            let lat = v.compactMap(\.lat).reduce(0, +) / Double(v.count), lng = v.compactMap(\.lng).reduce(0, +) / Double(v.count)
            return Cluster(id: k + "-" + (v.first?.id ?? ""), coord: .init(latitude: lat, longitude: lng), cars: v)
        }
    }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(clusters) { c in
                Annotation(c.cars.count == 1 ? Fmt.priceShort(c.cars[0].price) : "", coordinate: c.coord, anchor: .bottom) {
                    if c.cars.count == 1 {
                        Button { withAnimation(.snappy) { selected = c.cars[0]; selectedStore = nil } } label: {
                            Text(Fmt.priceShort(c.cars[0].price)).font(.caption.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(selected?.id == c.cars[0].id ? Theme.accentDeep : Theme.accent, in: .capsule)
                                .shadow(radius: 3)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { zoom(to: c.coord) } label: {
                            Text("\(c.cars.count)").font(.subheadline.weight(.heavy)).foregroundStyle(.white)
                                .frame(width: 44, height: 44).background(Theme.accentGradient, in: .circle)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2)).shadow(radius: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(c.cars.count) автомобилей, приблизить")
                    }
                }
                .annotationTitles(.hidden)
            }
            if showStores {
                ForEach(stores.filter { $0.lat != nil && $0.lng != nil }) { s in
                    Annotation(s.name, coordinate: .init(latitude: s.lat!, longitude: s.lng!)) {
                        Button { withAnimation(.snappy) { selectedStore = s; selected = nil } } label: {
                            Image(systemName: "storefront.fill").font(.caption).foregroundStyle(.white).padding(8).background(Color.indigo, in: .circle)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if radius > 0, let c = locator.last {
                MapCircle(center: c, radius: radius * 1000).foregroundStyle(Theme.accent.opacity(0.12)).stroke(Theme.accent, lineWidth: 2)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapUserLocationButton(); MapCompass(); MapScaleView() }
        .onMapCameraChange(frequency: .onEnd) { ctx in
            region = ctx.region
            scheduleLoad()
        }
        .overlay(alignment: .top) { topBar }
        .overlay(alignment: .bottom) { card }
        .navigationTitle("Карта")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if let c = await locator.coordinate() {
                position = .region(MKCoordinateRegion(center: c, latitudinalMeters: 30_000, longitudinalMeters: 30_000))
            } else {
                position = .region(MKCoordinateRegion(center: .init(latitude: 55.75, longitude: 37.62), latitudinalMeters: 60_000, longitudinalMeters: 60_000))
            }
        }
    }

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                GlassIconButton(icon: "chevron.left") { if var p = app.paths[app.tab], !p.isEmpty { p.removeLast(); app.paths[app.tab] = p } }
                Text(cars.isEmpty ? "Нет автомобилей в этой области" : "\(Fmt.plural(cars.count, "автомобиль", "автомобиля", "автомобилей")) на карте")
                    .font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 44).glassEffect(.regular, in: .capsule)
                Spacer()
                GlassIconButton(icon: showStores ? "storefront.fill" : "storefront", tint: showStores ? .indigo : nil) { showStores.toggle() }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([0.0, 5, 10, 25, 50, 100], id: \.self) { r in
                        Chip(title: r == 0 ? "Вся карта" : "\(Int(r)) км", selected: radius == r) { Task { await setRadius(r) } }
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.top, 6)
    }

    @ViewBuilder private var card: some View {
        if let c = selected {
            VStack(spacing: 10) {
                Button { app.push(.listing(c.id)) } label: { AnimatedVehicleCard(car: c, layout: .row) }.buttonStyle(.plain)
                HStack(spacing: 10) {
                    GlassButton(title: "Подробнее", icon: "info.circle", style: .prominent) { app.push(.listing(c.id)) }
                    if let co = c.coordinate { GlassButton(title: "Маршрут", icon: "arrow.triangle.turn.up.right.diamond.fill") { route(to: co, name: c.title) } }
                }
            }
            .padding(12).glassCard(26).padding(12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let s = selectedStore {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Avatar(path: s.logo, name: s.name, size: 48, isStore: true)
                    VStack(alignment: .leading) { HStack { Text(s.name).font(.headline); if s.verified == true { VerifiedMark() } }; Text(s.city ?? "").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    GlassIconButton(icon: "xmark", size: 32) { selectedStore = nil }
                }
                HStack(spacing: 10) {
                    GlassButton(title: "Витрина", icon: "storefront", style: .prominent) { app.push(.store(s.id)) }
                    if let lat = s.lat, let lng = s.lng { GlassButton(title: "Маршрут", icon: "arrow.triangle.turn.up.right.diamond.fill") { route(to: .init(latitude: lat, longitude: lng), name: s.name) } }
                }
            }
            .padding(14).glassCard(26).padding(12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func zoom(to c: CLLocationCoordinate2D) {
        let span = (region?.span.latitudeDelta ?? 1) / 3
        withAnimation { position = .region(MKCoordinateRegion(center: c, span: .init(latitudeDelta: span, longitudeDelta: span))) }
    }

    private func setRadius(_ r: Double) async {
        radius = r
        if r > 0 {
            guard let c = await locator.coordinate() else { app.flash(locator.error ?? "Не удалось определить местоположение"); radius = 0; return }
            withAnimation { position = .region(MKCoordinateRegion(center: c, latitudinalMeters: r * 2300, longitudinalMeters: r * 2300)) }
        }
        scheduleLoad()
    }

    private func scheduleLoad() {
        loadTask?.cancel()
        loadTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    private func load() async {
        var q = filter.queryItems
        if radius > 0, let c = locator.last {
            q += [URLQueryItem(name: "lat", value: "\(c.latitude)"), URLQueryItem(name: "lng", value: "\(c.longitude)"), URLQueryItem(name: "radius_km", value: "\(Int(radius))")]
        } else if let r = region {
            let b = [r.center.latitude - r.span.latitudeDelta / 2, r.center.longitude - r.span.longitudeDelta / 2, r.center.latitude + r.span.latitudeDelta / 2, r.center.longitude + r.span.longitudeDelta / 2]
            q.append(URLQueryItem(name: "bbox", value: b.map { String(format: "%.5f", $0) }.joined(separator: ",")))
        }
        if let m: MapBundle = try? await API.shared.get("/v1/listings/map", q) {
            withAnimation(.snappy) { cars = m.items; stores = m.stores }
        }
    }

    private func route(to c: CLLocationCoordinate2D, name: String) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: c))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
}
