import SwiftUI
import PhotosUI
import AVFoundation
import AVKit
import UniformTypeIdentifiers

struct ChatsListView: View {
    let storeId: String?
    @Environment(AppState.self) private var app
    @State private var state: Loadable<[ChatPreview]> = .idle

    var body: some View {
        ScrollView {
            LoadableView(state: state, retry: { Task { await load() } }) {
                VStack(spacing: 10) { ForEach(0..<5, id: \.self) { _ in RoundedRectangle(cornerRadius: 18).fill(.quaternary).frame(height: 74).shimmer() } }.padding(20)
            } content: { list in
                if list.isEmpty {
                    EmptyStateView(icon: "bubble.left.and.bubble.right", title: "Сообщений пока нет",
                                   message: storeId == nil ? "Напишите продавцу со страницы автомобиля — переписка появится здесь." : "Когда покупатели напишут магазину, диалоги появятся здесь.")
                }
                LazyVStack(spacing: 8) {
                    ForEach(list) { c in
                        Button { app.push(.chat(c.id)) } label: { row(c) }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
        .appBackground()
        .navigationTitle(storeId == nil ? "Сообщения" : "Сообщения магазина")
        .refreshable { await load() }
        .task {
            await load()
            // простой опрос раз в 10 секунд, пока экран открыт
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                await load()
            }
        }
    }

    private func row(_ c: ChatPreview) -> some View {
        HStack(spacing: 12) {
            VehiclePhoto(path: c.cover).frame(width: 58, height: 58).clipShape(.rect(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(c.peerName ?? "Собеседник").font(.subheadline.weight(.semibold)).lineLimit(1)
                    if c.isStore == true { Image(systemName: "storefront.fill").font(.caption).foregroundStyle(Theme.accent) }
                    Spacer()
                    Text(Fmt.relative(c.lastMessageAt)).font(.caption2).foregroundStyle(.secondary)
                }
                Text(c.title).font(.caption.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                HStack {
                    Text(c.lastText ?? "").font(.subheadline).foregroundStyle((c.unread ?? 0) > 0 ? .primary : .secondary).lineLimit(1)
                    Spacer()
                    if let u = c.unread, u > 0 { Text("\(u)").font(.caption2.bold()).foregroundStyle(.white).frame(minWidth: 20, minHeight: 20).background(Theme.accent, in: .circle) }
                }
            }
        }
        .padding(12).glassCard(20, interactive: true)
    }

    private func load() async {
        do {
            var q: [URLQueryItem] = []
            if let s = storeId { q.append(URLQueryItem(name: "store_id", value: s)) }
            let r: Items<ChatPreview> = try await API.shared.get("/v1/chats", q)
            withAnimation { state = .loaded(r.items) }
            if AppSettings.launchScreen == "chat", let f = r.items.first, (app.paths[app.tab] ?? []).count == 1 { app.push(.chat(f.id)) }
            await app.refreshBadges()
        } catch { if state.value == nil { state = .failed(error.localizedDescription) } }
    }
}

struct ChatView: View {
    let chatId: String
    @Environment(AppState.self) private var app
    @State private var thread: ChatThread?
    @State private var messages: [Message] = []
    @State private var text = ""
    @State private var sending = false
    @State private var error: String?
    @State private var photo: PhotosPickerItem?
    @State private var recorder = VoiceRecorder()
    @State private var showReport = false
    @State private var showViewing = false
    @State private var video: PhotosPickerItem?
    @State private var storeTemplates: [String] = []
    @State private var playing: URL?
    @State private var uploading = false
    @FocusState private var focused: Bool

    private var quickReplies: [String] {
        if thread?.chat.mySide == "seller", !storeTemplates.isEmpty { return storeTemplates }
        return thread?.chat.mySide == "seller"
            ? ["Да, автомобиль в продаже", "Можно посмотреть сегодня", "Торг у капота", "Отправлю видео"]
            : ["Автомобиль ещё в продаже?", "Когда можно посмотреть?", "Возможен торг?", "Пришлите VIN, пожалуйста"]
    }

    var body: some View {
        VStack(spacing: 0) {
            if let l = thread?.chat.listing {
                Button { app.push(.listing(l.id)) } label: {
                    HStack(spacing: 10) {
                        VehiclePhoto(path: l.cover).frame(width: 46, height: 36).clipShape(.rect(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(l.title), \(String(l.year))").font(.caption.weight(.semibold)).lineLimit(1)
                            Text(Fmt.price(l.price)).font(.caption).foregroundStyle(Theme.accent)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(10).glassCard(16, interactive: true)
                }
                .buttonStyle(.plain).padding(.horizontal, 12).padding(.top, 6)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 6) {
                        if thread != nil && messages.isEmpty {
                            Text("Начните диалог — продавец получит уведомление").font(.footnote).foregroundStyle(.secondary).padding(.top, 40)
                        }
                        ForEach(messages) { m in bubble(m).id(m.id) }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { _, _ in if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } } }
            }
            composer
        }
        .appBackground()
        .navigationTitle(thread?.chat.mySide == "seller" ? "Покупатель" : (thread?.chat.listing?.seller.name ?? "Чат"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button { showViewing = true } label: { Label("Назначить осмотр", systemImage: "calendar.badge.plus") }
                if let l = thread?.chat.listing { Button { app.push(.checklist(l.id, "\(l.title), \(l.year)")) } label: { Label("Чек-лист осмотра", systemImage: "checklist") } }
                Divider()
                Button(role: .destructive) { showReport = true } label: { Label("Пожаловаться", systemImage: "exclamationmark.bubble") }
                Button(role: .destructive) { Task { await block() } } label: { Label("Заблокировать", systemImage: "hand.raised") }
            } label: { Image(systemName: "ellipsis.circle") }
        }
        .sheet(isPresented: $showReport) { ReportSheet(targetType: "message", targetId: chatId).presentationDetents([.medium]) }
        .sheet(isPresented: $showViewing) {
            ViewingSheet(defaultAddress: thread?.chat.listing?.city ?? "") { at, address in Task { await sendViewing(at, address) } }
                .presentationDetents([.medium, .large])
        }
        .task {
            await load(full: true)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await load(full: false)
            }
        }
        .onChange(of: photo) { _, p in Task { await sendPhoto(p) } }
        .onChange(of: video) { _, v in Task { await sendVideo(v) } }
        .fullScreenCover(item: Binding(get: { playing.map { IdentURL(url: $0) } }, set: { playing = $0?.url })) { v in
            ZStack(alignment: .topTrailing) {
                VideoPlayer(player: AVPlayer(url: v.url)).ignoresSafeArea()
                GlassIconButton(icon: "xmark") { playing = nil }.padding()
            }
        }
    }

    @ViewBuilder private func bubble(_ m: Message) -> some View {
        if m.kind == "system" {
            Text(m.body ?? "").font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 6).glassEffect(.regular, in: .capsule).padding(.vertical, 4)
        } else {
            HStack {
                if m.mine { Spacer(minLength: 50) }
                VStack(alignment: m.mine ? .trailing : .leading, spacing: 4) {
                    content(m)
                    HStack(spacing: 3) {
                        Text(Fmt.time(m.createdAt))
                        if m.mine { Image(systemName: m.read == true ? "checkmark.circle.fill" : m.delivered == true ? "checkmark.circle" : "clock") }
                    }
                    .font(.caption2).foregroundStyle(m.mine ? .white.opacity(0.7) : .secondary)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(m.mine ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.gray.opacity(0.22)), in: .rect(cornerRadius: 18))
                .foregroundStyle(m.mine ? .white : .primary)
                if !m.mine { Spacer(minLength: 50) }
            }
            .transition(.move(edge: m.mine ? .trailing : .leading).combined(with: .opacity))
        }
    }

    @ViewBuilder private func content(_ m: Message) -> some View {
        switch m.kind {
        case "image":
            RemoteImage(url: API.shared.media(m.media)) { Color.gray }.frame(width: 220, height: 160).clipShape(.rect(cornerRadius: 12))
        case "voice":
            VoicePlayerView(url: API.shared.media(m.media), tint: m.mine ? .white : Theme.accent)
        case "offer":
            VStack(alignment: .leading, spacing: 6) {
                Label("Предложение цены", systemImage: "rublesign.circle.fill").font(.caption.weight(.semibold))
                Text(Fmt.price(m.offer?.amount ?? 0)).font(.title3.bold())
                if let b = m.body, !b.isEmpty { Text(b).font(.footnote) }
                if m.offer?.status == "pending" && thread?.chat.mySide == "seller" && !m.mine, let ref = m.refId {
                    HStack {
                        Button("Принять") { Task { await answer(ref, "accepted") } }.buttonStyle(.glassProminent).tint(Theme.success)
                        Button("Отклонить") { Task { await answer(ref, "declined") } }.buttonStyle(.glass)
                    }
                    .controlSize(.small)
                } else if let s = m.offer?.status {
                    Text(["pending": "Ждёт ответа", "accepted": "Принято ✓", "declined": "Отклонено", "withdrawn": "Отозвано", "expired": "Неактуально"][s] ?? s).font(.caption.weight(.semibold))
                }
            }
        case "viewing":
            viewingCard(m)
        case "video":
            Button { playing = API.shared.media(m.media) } label: {
                ZStack {
                    LinearGradient(colors: [Color(white: 0.25), Color(white: 0.08)], startPoint: .top, endPoint: .bottom)
                    VStack(spacing: 6) {
                        Image(systemName: "play.circle.fill").font(.system(size: 44)).foregroundStyle(.white)
                        Text("Видеообзор").font(.caption.weight(.semibold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 220, height: 140).clipShape(.rect(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Смотреть видеообзор")
        case "listing":
            Button { if let id = m.refId { app.push(.listing(id)) } } label: { Label("Открыть автомобиль", systemImage: "car.fill").font(.subheadline.weight(.semibold)) }
                .buttonStyle(.plain)
        default:
            Text(m.body ?? "").font(.body).textSelection(.enabled)
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            if let error { Text(error).font(.caption).foregroundStyle(Theme.danger) }
            if thread?.chat.blocked == true {
                Text("Вы заблокировали собеседника").font(.footnote).foregroundStyle(.secondary).padding(.bottom, 8)
            } else {
                if messages.count < 3 || (!storeTemplates.isEmpty && thread?.chat.mySide == "seller") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) { ForEach(quickReplies, id: \.self) { q in Chip(title: q) { text = q; Task { await send() } } } }.padding(.horizontal, 12)
                    }
                }
                GlassEffectContainer(spacing: 8) {
                    HStack(alignment: .bottom, spacing: 8) {
                        Menu {
                            PhotosPicker(selection: $photo, matching: .images) { Label("Фото", systemImage: "photo") }
                            PhotosPicker(selection: $video, matching: .videos) { Label("Видеообзор машины", systemImage: "video") }
                            Button { showViewing = true } label: { Label("Назначить осмотр", systemImage: "calendar.badge.plus") }
                        } label: {
                            Group { if uploading { ProgressView() } else { Image(systemName: "plus").font(.title3.weight(.semibold)) } }.frame(width: 40, height: 40)
                        }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("Вложения")
                        if recorder.isRecording {
                            HStack {
                                Circle().fill(Theme.danger).frame(width: 10, height: 10)
                                Text("Запись \(Int(recorder.elapsed)) с").font(.subheadline.monospacedDigit())
                                Spacer()
                                Button("Отмена") { recorder.cancel() }.font(.subheadline)
                            }
                            .padding(.horizontal, 14).frame(height: 40).glassEffect(.regular, in: .capsule)
                        } else {
                            TextField("Сообщение", text: $text, axis: .vertical).lineLimit(1...5).focused($focused)
                                .padding(.horizontal, 14).padding(.vertical, 10).glassEffect(.regular, in: .rect(cornerRadius: 20))
                        }
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Button { Task { await toggleVoice() } } label: {
                                Image(systemName: recorder.isRecording ? "arrow.up" : "mic.fill").font(.title3.weight(.semibold)).foregroundStyle(recorder.isRecording ? .white : .primary).frame(width: 40, height: 40)
                                    .background(recorder.isRecording ? Theme.accent : .clear, in: .circle)
                            }
                            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(recorder.isRecording ? "Отправить голосовое" : "Записать голосовое")
                        } else {
                            Button { Task { await send() } } label: {
                                Image(systemName: "arrow.up").font(.title3.weight(.bold)).foregroundStyle(.white).frame(width: 40, height: 40).background(Theme.accent, in: .circle)
                            }
                            .buttonStyle(.plain).disabled(sending).accessibilityLabel("Отправить")
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: действия

    private func load(full: Bool) async {
        do {
            let t: ChatThread = try await API.shared.get("/v1/chats/\(chatId)/messages")
            if thread == nil, t.chat.mySide == "seller", let sid = t.chat.storeId {
                struct S: Decodable { let templates: [String] }
                if let s: S = try? await API.shared.get("/v1/stores/\(sid)/chat-settings") { storeTemplates = s.templates }
            }
            thread = t
            LiveActivities.syncOffers(chatId: chatId, messages: t.items)
            if t.items.map(\.id) != messages.map(\.id) || t.items.map(\.read) != messages.map(\.read) || t.items.map(\.offer) != messages.map(\.offer) {
                withAnimation(.snappy) { messages = t.items }
            }
            error = nil
        } catch { if full { self.error = error.localizedDescription } }
    }
    private func send() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sending = true; text = ""
        defer { sending = false }
        do {
            let _: IDResponse = try await API.shared.post("/v1/chats/\(chatId)/messages", ["kind": "text", "body": body])
            Haptics.tap(.light)
            await load(full: false)
        } catch { text = body; self.error = error.localizedDescription }
    }
    private func sendPhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self), let p = DraftPhoto.make(from: data), let jpeg = try? Data(contentsOf: p.url) else { return }
        do {
            let up = try await API.shared.upload(jpeg, contentType: "image/jpeg")
            let _: IDResponse = try await API.shared.post("/v1/chats/\(chatId)/messages", ["kind": "image", "media": up.key])
            photo = nil
            await load(full: false)
        } catch { self.error = error.localizedDescription }
    }
    private func sendVideo(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        uploading = true; defer { uploading = false; video = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { error = "Не удалось прочитать видео"; return }
        guard data.count < 190_000_000 else { error = "Видео больше 190 МБ — снимите короче (до 2–3 минут)"; return }
        let isMP4 = item.supportedContentTypes.contains { $0.conforms(to: .mpeg4Movie) }
        do {
            let up = try await API.shared.upload(data, contentType: isMP4 ? "video/mp4" : "video/quicktime")
            let _: IDResponse = try await API.shared.post("/v1/chats/\(chatId)/messages", ["kind": "video", "media": up.key])
            Haptics.tap(.success)
            await load(full: false)
        } catch { self.error = error.localizedDescription }
    }

    private func toggleVoice() async {
        if recorder.isRecording {
            guard let url = recorder.stop(), let data = try? Data(contentsOf: url) else { return }
            do {
                let up = try await API.shared.upload(data, contentType: "audio/m4a")
                let _: IDResponse = try await API.shared.post("/v1/chats/\(chatId)/messages", ["kind": "voice", "media": up.key])
                await load(full: false)
            } catch { self.error = error.localizedDescription }
        } else {
            if await recorder.start() == false { error = "Нет доступа к микрофону. Разрешите его в Настройках." }
        }
    }
    private func answer(_ offerId: String, _ a: String) async {
        do { let _: OK = try await API.shared.post("/v1/offers/\(offerId)/answer", ["answer": a]); Haptics.tap(.success); await load(full: false) }
        catch { self.error = error.localizedDescription }
    }
    private struct ViewingData: Decodable { let at: Int; let address: String; let lat: Double?; let lng: Double? }
    private func viewingData(_ m: Message) -> ViewingData? { m.body.flatMap { $0.data(using: .utf8) }.flatMap { try? JSONDecoder().decode(ViewingData.self, from: $0) } }

    @ViewBuilder private func viewingCard(_ m: Message) -> some View {
        if let v = viewingData(m) {
            let date = Date(timeIntervalSince1970: TimeInterval(v.at))
            VStack(alignment: .leading, spacing: 8) {
                Label("Осмотр автомобиля", systemImage: "calendar.badge.clock").font(.caption.weight(.semibold))
                Text(date.formatted(.dateTime.day().month(.wide).hour().minute().locale(Locale(identifier: "ru_RU")))).font(.title3.bold())
                Text(v.address).font(.footnote)
                if date > .now.addingTimeInterval(-3 * 3600), let l = thread?.chat.listing {
                    Button {
                        let ok = LiveActivities.startViewing(listingId: l.id, chatId: chatId, title: "\(l.title), \(l.year)", price: l.price, address: v.address,
                                                             peer: thread?.chat.mySide == "buyer" ? l.seller.name : "Покупатель", at: date, lat: v.lat ?? l.lat, lng: v.lng ?? l.lng)
                        Haptics.tap(ok ? .success : .warning)
                        app.flash(ok ? "Осмотр в Dynamic Island и на экране блокировки" : "Включите Live Activities в настройках iPhone")
                    } label: { Label(LiveActivities.hasViewing(chatId: chatId) ? "Обновить в Dynamic Island" : "В Dynamic Island", systemImage: "platter.filled.top.iphone") }
                        .buttonStyle(.glass).controlSize(.small)
                }
            }
        } else { Text("Приглашение на осмотр") }
    }

    private func sendViewing(_ at: Date, _ address: String) async {
        do {
            let _: IDResponse = try await API.shared.post("/v1/chats/\(chatId)/viewing", ["at": Int(at.timeIntervalSince1970), "address": address, "lat": thread?.chat.listing?.lat as Any, "lng": thread?.chat.listing?.lng as Any])
            if let l = thread?.chat.listing {
                LiveActivities.startViewing(listingId: l.id, chatId: chatId, title: "\(l.title), \(l.year)", price: l.price, address: address,
                                            peer: thread?.chat.mySide == "buyer" ? l.seller.name : "Покупатель", at: at, lat: l.lat, lng: l.lng)
            }
            Haptics.tap(.success)
            await load(full: false)
        } catch { self.error = error.localizedDescription }
    }

    private func block() async {
        do { let _: OK = try await API.shared.post("/v1/chats/\(chatId)/block"); app.flash("Собеседник заблокирован"); await load(full: false) }
        catch { app.flash(error.localizedDescription) }
    }
}

// MARK: - Голосовые сообщения

@Observable
final class VoiceRecorder {
    var isRecording = false
    var elapsed: TimeInterval = 0
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var url: URL { FileManager.default.temporaryDirectory.appendingPathComponent("voice.m4a") }

    @MainActor
    func start() async -> Bool {
        let granted = await AVAudioApplication.requestRecordPermission()
        guard granted else { return false }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try AVAudioSession.sharedInstance().setActive(true)
            let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
            recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder?.record(forDuration: 120)
            isRecording = true; elapsed = 0
            Haptics.tap(.medium)
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.elapsed = self?.recorder?.currentTime ?? 0 }
            return true
        } catch { return false }
    }
    func stop() -> URL? {
        recorder?.stop(); timer?.invalidate(); isRecording = false
        return elapsed >= 1 ? url : nil
    }
    func cancel() { recorder?.stop(); recorder?.deleteRecording(); timer?.invalidate(); isRecording = false }
}

struct VoicePlayerView: View {
    var url: URL?
    var tint: Color
    @State private var player: AVPlayer?
    @State private var playing = false
    var body: some View {
        Button {
            guard let url else { return }
            if player == nil { player = AVPlayer(url: url) }
            if playing { player?.pause() } else { player?.seek(to: .zero); player?.play() }
            playing.toggle()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: playing ? "pause.circle.fill" : "play.circle.fill").font(.title2)
                HStack(spacing: 2) { ForEach(0..<18, id: \.self) { i in Capsule().frame(width: 3, height: CGFloat([6, 12, 18, 10, 14, 8, 16][i % 7])) } }
                Text("Голосовое").font(.caption)
            }
            .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playing ? "Пауза" : "Воспроизвести голосовое сообщение")
    }
}

/// Шторка «Назначить осмотр»
struct ViewingSheet: View {
    var defaultAddress: String
    var onSend: (Date, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Calendar.current.date(bySettingHour: 18, minute: 0, second: 0, of: .now.addingTimeInterval(86400)) ?? .now
    @State private var address = ""
    var body: some View {
        NavigationStack {
            Form {
                Section { DatePicker("Когда", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute]).environment(\.locale, Locale(identifier: "ru_RU")) }
                Section("Где") { TextField("Адрес или место встречи", text: $address) }
                Section {
                    Label("Таймер до встречи появится в Dynamic Island и на экране блокировки", systemImage: "platter.filled.top.iphone")
                    Label("За час до осмотра придёт напоминание", systemImage: "bell")
                    Label("Чек-лист осмотра будет под рукой", systemImage: "checklist")
                }
                .font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle("Назначить осмотр").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Отправить") { onSend(date, address); dismiss() }.disabled(address.trimmingCharacters(in: .whitespaces).count < 3)
                }
            }
            .onAppear { if address.isEmpty { address = defaultAddress } }
        }
    }
}

struct IdentURL: Identifiable { let url: URL; var id: String { url.absoluteString } }
