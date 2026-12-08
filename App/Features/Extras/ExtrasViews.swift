import SwiftUI
import UserNotifications

// MARK: - Чек-лист осмотра

struct InspectionChecklistView: View {
    let listingId: String
    let title: String
    @State private var done: Set<String> = []
    private var sections: [String] { Checklist.items.map(\.section).uniqued() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(.headline).foregroundStyle(.secondary)
                    HStack {
                        Text("Проверено \(done.count) из \(Checklist.items.count)").font(.title3.bold())
                        Spacer()
                        Text("\(Int(Double(done.count) / Double(Checklist.items.count) * 100))%").font(.title3.bold()).foregroundStyle(Theme.accent).contentTransition(.numericText())
                    }
                    ProgressView(value: Double(done.count), total: Double(Checklist.items.count)).tint(Theme.accent)
                    Text("Отметки видны в Dynamic Island, если осмотр добавлен туда из чата.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(16).glassCard()
                ForEach(sections, id: \.self) { sec in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(sec).font(.headline)
                        ForEach(Checklist.items.filter { $0.section == sec }) { item in
                            let on = done.contains(item.id)
                            Button {
                                withAnimation(.snappy) { if on { done.remove(item.id) } else { done.insert(item.id) } }
                                Haptics.tap(on ? .light : .success)
                                Checklist.save(listingId, done)
                                LiveActivities.updateChecklist(listingId: listingId)
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? Theme.success : .secondary)
                                        .symbolEffect(.bounce, value: on)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(item.title).font(.subheadline.weight(.semibold)).strikethrough(on, color: .secondary).foregroundStyle(.primary)
                                        Text(item.hint).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(14).glassCard(18, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Text("Чек-лист — подсказка, а не экспертиза. Для дорогих машин лучше взять с собой специалиста.").font(.caption2).foregroundStyle(.tertiary)
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle("Чек-лист осмотра")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { done = Checklist.load(listingId) }
    }
}

// MARK: - Настройки уведомлений: внутри приложения + системные

struct NotificationSettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var system: UNAuthorizationStatus = .notDetermined
    @State private var prefs: [String: Bool] = [:]
    @State private var loading = true

    private let kinds: [(String, String, String, String)] = [
        ("message", "Сообщения", "message.fill", "Новые сообщения от покупателей и продавцов"),
        ("offer", "Предложения цены", "rublesign.circle.fill", "Покупатель предложил цену или продавец ответил"),
        ("viewing", "Осмотры", "calendar.badge.clock", "Приглашения на осмотр и напоминания"),
        ("price_drop", "Снижение цены", "arrow.down.circle.fill", "Автомобиль из избранного подешевел"),
        ("saved_search", "Новые по поискам", "sparkle.magnifyingglass", "Появились машины по сохранённым поискам"),
        ("deal", "Выгодные предложения", "tag.fill", "Машина по вашему поиску дешевле рынка на 10% и больше"),
        ("moderation", "Модерация и проверка", "checkmark.shield.fill", "Объявление опубликовано или отклонено"),
        ("store", "Магазин", "storefront.fill", "События команды магазина"),
    ]

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: statusIcon).font(.title2).foregroundStyle(statusColor)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Уведомления на iPhone").font(.subheadline.weight(.semibold))
                        Text(statusText).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if system == .notDetermined {
                    Button("Разрешить уведомления") { Task { await request() } }
                } else {
                    Button("Открыть настройки iPhone") {
                        if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
                    }
                }
            } footer: { Text("Звук, баннеры и экран блокировки настраиваются в системных настройках. Push с сервера заработает после подключения ключа Apple (нужен платный Apple Developer); напоминания об осмотре приходят уже сейчас.") }

            Section("Что присылать") {
                if loading { ProgressView() }
                ForEach(kinds, id: \.0) { k in
                    Toggle(isOn: Binding(get: { prefs[k.0] ?? true }, set: { v in prefs[k.0] = v; Task { await save(k.0, v) } })) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) { Text(k.1); Text(k.3).font(.caption).foregroundStyle(.secondary) }
                        } icon: { Image(systemName: k.2).foregroundStyle(Theme.accent) }
                    }
                    .tint(Theme.accent)
                    .disabled(!app.isSignedIn)
                }
            }
            Section("Dynamic Island") {
                HStack {
                    Label("Live Activities", systemImage: "platter.filled.top.iphone")
                    Spacer()
                    Text(LiveActivities.enabled ? "Включены" : "Выключены").foregroundStyle(.secondary)
                }
                if !LiveActivities.enabled {
                    Button("Включить в настройках iPhone") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .navigationTitle("Уведомления")
        .task {
            await refreshSystem()
            if app.isSignedIn, let p: [String: Bool] = try? await API.shared.get("/v1/me/notification-prefs") { prefs = p }
            loading = false
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in Task { await refreshSystem() } }
    }

    private var statusText: String {
        switch system {
        case .authorized, .provisional, .ephemeral: return "Разрешены"
        case .denied: return "Запрещены — включите в настройках iPhone"
        default: return "Ещё не настроены"
        }
    }
    private var statusIcon: String { system == .denied ? "bell.slash.fill" : system == .notDetermined ? "bell.badge" : "bell.fill" }
    private var statusColor: Color { system == .denied ? Theme.danger : system == .notDetermined ? Theme.warning : Theme.success }

    private func refreshSystem() async { system = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    private func request() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        UIApplication.shared.registerForRemoteNotifications()
        await refreshSystem()
    }
    private func save(_ k: String, _ v: Bool) async {
        do { prefs = try await API.shared.put2("/v1/me/notification-prefs", [k: v]) } catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Красивая шторка с подробностями

struct InfoItem: Identifiable {
    let id = UUID()
    var icon: String
    var title: String
    var value: String?
    var text: String
    var rows: [(String, String)] = []
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
}

struct InfoSheet: View {
    let item: InfoItem
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    Image(systemName: item.icon).font(.title2.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 52, height: 52).background(Theme.accentGradient, in: .rect(cornerRadius: 16))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.subheadline).foregroundStyle(.secondary)
                        if let v = item.value { Text(v).font(.title2.bold()) }
                    }
                }
                Text(item.text).font(.body)
                if !item.rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(item.rows.enumerated()), id: \.offset) { i, r in
                            InfoRow(title: r.0, value: r.1).padding(.horizontal, 14)
                            if i < item.rows.count - 1 { Divider().padding(.leading, 14) }
                        }
                    }
                    .glassCard(18)
                }
                if let t = item.actionTitle, let a = item.action {
                    GlassButton(title: t, style: .prominent) { dismiss(); a() }
                }
            }
            .padding(22)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.ultraThinMaterial)
        .presentationCornerRadius(32)
    }
}

/// Пояснения к характеристикам — показываются в шторке по нажатию
enum SpecExplain {
    static func text(_ key: String, _ value: String?) -> String {
        switch (key, value) {
        case ("transmission", "cvt"): return "Вариатор — бесступенчатая коробка: разгон плавный, без толчков. Чувствителен к резкой езде и требует замены масла по регламенту. На осмотре проверьте, нет ли гула и рывков при старте."
        case ("transmission", "robot"): return "Робот — механическая коробка с автоматическим управлением. Экономичный, но на старте бывают подёргивания. Узнайте, менялось ли сцепление и мехатроник."
        case ("transmission", "automatic"): return "Классический автомат (гидротрансформатор). Самый ресурсный и комфортный вариант. Переключения должны быть мягкими, без ударов при включении D и R."
        case ("transmission", "manual"): return "Механика — простая и надёжная. Проверьте, где «схватывает» сцепление: если в самом верху педали — его скоро менять."
        case ("drive", "awd"): return "Полный привод — лучше на снегу и бездорожье, но расход выше и дороже обслуживание (раздатка, муфта, редукторы)."
        case ("drive", "fwd"): return "Передний привод — самый распространённый: экономичный и предсказуемый зимой."
        case ("drive", "rwd"): return "Задний привод — интереснее в управлении, но на скользкой дороге требует опыта."
        case ("engine", "electric"): return "Электромобиль: главное — состояние батареи (SOH). Попросите показать остаточную ёмкость и историю зарядок."
        case ("engine", "hybrid"): return "Гибрид: двигатель + электромотор. Экономичен в городе. Уточните состояние высоковольтной батареи."
        case ("engine", "diesel"): return "Дизель: тяговитый и экономичный, но чувствителен к качеству топлива и зимнему запуску."
        case ("power", _): return "Мощность влияет на динамику и на транспортный налог — в большинстве регионов ставка растёт ступенями после 100, 150 и 200 л.с."
        case ("acceleration", _): return "Разгон 0–100 км/ч по данным продавца или производителя."
        case ("fuel", _): return "Расход в смешанном цикле со слов продавца. Реальный зависит от стиля езды и сезона."
        default: return "Данные указаны продавцом. Сверьте их с документами при осмотре."
        }
    }
}

extension API {
    /// PUT с телом (для настроек)
    func put2<T: Decodable>(_ path: String, _ body: [String: Any]) async throws -> T {
        var req = URLRequest(url: try url(path))
        req.httpMethod = "PUT"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: JSONBody.clean(body))
        let (d, r) = try await URLSession.shared.data(for: req)
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw APIError(message: "Не удалось сохранить", status: (r as? HTTPURLResponse)?.statusCode ?? 0, code: nil) }
        return try decoder.decode(T.self, from: d)
    }
}
