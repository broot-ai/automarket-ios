import SwiftUI
import PhotosUI

/// Данные формы магазина (создание и редактирование)
struct StoreForm: Equatable {
    var name = ""
    var kind = "reseller"
    var description = ""
    var city = ""
    var address = ""
    var lat: Double?
    var lng: Double?
    var phone = ""
    var email = ""
    var website = ""
    var logo: String?
    var cover: String?
    var extraInfo = ""
    var telegram = ""
    var vk = ""
    var instagram = ""
    var weekdays = "09:00–20:00"
    var weekend = "10:00–18:00"

    init() {}
    init(_ s: Store) {
        name = s.name; kind = s.kind; description = s.description ?? ""; city = s.city; address = s.address ?? ""
        lat = s.lat; lng = s.lng; phone = s.phone ?? ""; email = s.email ?? ""; website = s.website ?? ""
        logo = s.logo; cover = s.cover; extraInfo = s.extraInfo ?? ""
        telegram = s.socials?["Telegram"] ?? ""; vk = s.socials?["VK"] ?? ""; instagram = s.socials?["Instagram"] ?? ""
        weekdays = s.schedule?["Пн–Пт"] ?? ""; weekend = s.schedule?["Сб–Вс"] ?? ""
    }

    var payload: [String: Any] {
        var socials: [String: String] = [:]
        if !telegram.isEmpty { socials["Telegram"] = telegram }
        if !vk.isEmpty { socials["VK"] = vk }
        if !instagram.isEmpty { socials["Instagram"] = instagram }
        var schedule: [String: String] = [:]
        if !weekdays.isEmpty { schedule["Пн–Пт"] = weekdays }
        if !weekend.isEmpty { schedule["Сб–Вс"] = weekend }
        return ["name": name, "kind": kind, "description": description, "city": city, "address": address.isEmpty ? nil : address as Any,
                "lat": lat as Any, "lng": lng as Any, "phone": phone, "email": email.isEmpty ? nil : email as Any,
                "website": website.isEmpty ? nil : website as Any, "logo": localKey(logo) as Any, "cover": localKey(cover) as Any,
                "extra_info": extraInfo, "socials": socials, "schedule": schedule]
    }
    /// Сервер хранит ключ файла, а отдаёт полный адрес — отправляем обратно ключ
    private func localKey(_ s: String?) -> String? {
        guard let s else { return nil }
        if let r = s.range(of: "/media/") { return String(s[r.upperBound...]) }
        return s
    }

    func problem(_ step: Int) -> String? {
        switch step {
        case 0: return name.trimmingCharacters(in: .whitespaces).count < 2 ? "Введите название магазина" : nil
        case 2:
            if city.trimmingCharacters(in: .whitespaces).isEmpty { return "Укажите город" }
            if phone.filter(\.isNumber).count < 10 { return "Укажите контактный телефон" }
            return nil
        default: return nil
        }
    }
}

/// Мастер создания магазина
struct CreateStoreView: View {
    @Environment(AppState.self) private var app
    @State private var f = StoreForm()
    @State private var step = 0
    @State private var error: String?
    @State private var saving = false
    private let titles = ["Название и тип", "Оформление", "Контакты и адрес", "График и соцсети"]

    var body: some View {
        Group {
            if !app.isSignedIn { SignInPrompt(title: "Создание магазина", message: "Войдите, чтобы создать магазин.") }
            else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 6) {
                            ForEach(0..<titles.count, id: \.self) { i in Capsule().fill(i <= step ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.secondary.opacity(0.25))).frame(height: 5) }
                        }
                        Text(titles[step]).font(.largeTitle.bold())
                        StoreFormStep(f: $f, step: step)
                        if let error { Label(error, systemImage: "exclamationmark.circle.fill").font(.footnote).foregroundStyle(Theme.danger) }
                    }
                    .padding(20).padding(.bottom, 100)
                    .animation(.snappy, value: step)
                }
                .safeAreaInset(edge: .bottom) {
                    HStack(spacing: 10) {
                        if step > 0 { Button { step -= 1 } label: { Image(systemName: "chevron.left").frame(width: 30).padding(.vertical, 6) }.buttonStyle(.glass).controlSize(.large) }
                        GlassButton(title: step == titles.count - 1 ? "Создать магазин" : "Далее", icon: step == titles.count - 1 ? "checkmark" : "chevron.right", style: .prominent, isLoading: saving) {
                            if let p = f.problem(step) { error = p; Haptics.tap(.warning); return }
                            error = nil
                            if step < titles.count - 1 { step += 1 } else { Task { await create() } }
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 8)
                }
            }
        }
        .appBackground()
        .navigationTitle("Новый магазин")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func create() async {
        saving = true; defer { saving = false }
        do {
            let s: Store = try await API.shared.post("/v1/stores", f.payload)
            Haptics.celebrate()
            try? await app.refreshMe()
            app.selectStore(s.id)
            app.flash("Магазин «\(s.name)» создан!")
            var p = app.paths[app.tab] ?? []
            if !p.isEmpty { p.removeLast() }
            p.append(.dashboard(s.id))
            app.paths[app.tab] = p
        } catch { self.error = error.localizedDescription; Haptics.tap(.error) }
    }
}

/// Шаги формы (общие для создания и редактирования)
struct StoreFormStep: View {
    @Binding var f: StoreForm
    var step: Int
    @State private var logoItem: PhotosPickerItem?
    @State private var coverItem: PhotosPickerItem?
    @State private var uploading: String?
    @State private var locator = Locator()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch step {
            case 0:
                field("Название магазина", $f.name)
                Text("Тип продавца").font(.headline).padding(.top, 4)
                ForEach(Dict.storeKinds, id: \.0) { k in
                    Button { f.kind = k.0; Haptics.tap(.select) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: k.2).foregroundStyle(Theme.accent).frame(width: 28)
                            Text(k.1).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: f.kind == k.0 ? "checkmark.circle.fill" : "circle").foregroundStyle(f.kind == k.0 ? Theme.accent : .secondary)
                        }
                        .padding(14)
                        .glassEffect(f.kind == k.0 ? .regular.tint(Theme.accent.opacity(0.2)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
                if f.kind == "dealer" || f.kind == "showroom" {
                    Text("Статус «Проверенный» для салона и дилера выдаётся после проверки документов — подайте заявку в кабинете после создания.").font(.caption).foregroundStyle(.secondary)
                }
            case 1:
                ZStack(alignment: .bottomLeading) {
                    RemoteImage(url: API.shared.media(f.cover)) { ZStack { Theme.accentGradient.opacity(0.6); Text("Обложка").foregroundStyle(.white) } }
                        .frame(height: 150).frame(maxWidth: .infinity).clipShape(.rect(cornerRadius: 20))
                    Avatar(path: f.logo, name: f.name.isEmpty ? "М" : f.name, size: 70, isStore: true)
                        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white, lineWidth: 3)).offset(x: 16, y: 30)
                }
                .padding(.bottom, 30)
                HStack(spacing: 10) {
                    PhotosPicker(selection: $logoItem, matching: .images) { Label("Логотип", systemImage: "app.badge").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.glass).controlSize(.large)
                    PhotosPicker(selection: $coverItem, matching: .images) { Label("Обложка", systemImage: "photo").frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .buttonStyle(.glass).controlSize(.large)
                }
                if let uploading { ProgressView(uploading) }
                Text("Описание").font(.headline)
                TextEditor(text: $f.description).frame(minHeight: 120).scrollContentBackground(.hidden).padding(10).glassCard(16)
            case 2:
                field("Город", $f.city)
                field("Адрес площадки (если есть)", $f.address)
                GlassButton(title: f.lat == nil ? "Отметить площадку по геолокации" : "Точка на карте сохранена", icon: f.lat == nil ? "location" : "checkmark", isLoading: locator.busy) {
                    Task { if let r = await locator.locate() { f.lat = r.coordinate.latitude; f.lng = r.coordinate.longitude; if f.city.isEmpty { f.city = r.city ?? "" } } }
                }
                field("Телефон", $f.phone, keyboard: .phonePad)
                field("Email", $f.email, keyboard: .emailAddress)
                field("Сайт", $f.website, keyboard: .URL)
            default:
                Text("График работы").font(.headline)
                HStack { Text("Пн–Пт").frame(width: 60, alignment: .leading); TextField("09:00–20:00", text: $f.weekdays) }.padding(14).glassCard(14)
                HStack { Text("Сб–Вс").frame(width: 60, alignment: .leading); TextField("10:00–18:00 или выходной", text: $f.weekend) }.padding(14).glassCard(14)
                Text("Соцсети").font(.headline).padding(.top, 4)
                field("Telegram", $f.telegram)
                field("VK", $f.vk)
                field("Instagram", $f.instagram)
                Text("Дополнительно").font(.headline).padding(.top, 4)
                TextField("Trade-in, кредит, гарантия, выездная проверка…", text: $f.extraInfo, axis: .vertical).lineLimit(2...5).padding(14).glassCard(14)
            }
        }
        .onChange(of: logoItem) { _, i in Task { await upload(i) { f.logo = $0 } } }
        .onChange(of: coverItem) { _, i in Task { await upload(i) { f.cover = $0 } } }
    }

    private func field(_ p: String, _ b: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        TextField(p, text: b).keyboardType(keyboard).textInputAutocapitalization(keyboard == .default ? .sentences : .never).padding(16).glassCard(16)
    }

    private func upload(_ item: PhotosPickerItem?, _ set: @escaping (String) -> Void) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let p = DraftPhoto.make(from: data), let jpeg = try? Data(contentsOf: p.url) else { return }
        uploading = "Загружаем…"
        defer { uploading = nil }
        do { let r = try await API.shared.upload(jpeg, contentType: "image/jpeg"); set(r.key) }
        catch { uploading = nil }
    }
}

/// Редактирование информации о магазине (кабинет → настройки)
struct StoreEditView: View {
    let storeId: String
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var f = StoreForm()
    @State private var loaded = false
    @State private var saving = false
    @State private var section = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Раздел", selection: $section) {
                    Text("Основное").tag(0); Text("Вид").tag(1); Text("Контакты").tag(2); Text("Ещё").tag(3)
                }
                .pickerStyle(.segmented)
                if loaded { StoreFormStep(f: $f, step: section) } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
            }
            .padding(20)
        }
        .appBackground()
        .navigationTitle("Информация о магазине")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { Task { await save() } } label: { if saving { ProgressView() } else { Text("Сохранить") } }.disabled(!loaded || saving)
            }
        }
        .task {
            if let s: Store = try? await API.shared.get("/v1/stores/\(storeId)") { f = StoreForm(s); loaded = true }
        }
    }
    private func save() async {
        for i in 0..<3 { if let p = f.problem(i) { app.flash(p); return } }
        saving = true; defer { saving = false }
        do {
            let _: Store = try await API.shared.patch("/v1/stores/\(storeId)", f.payload)
            try? await app.refreshMe()
            Haptics.tap(.success); app.flash("Сохранено"); dismiss()
        } catch { app.flash(error.localizedDescription) }
    }
}
