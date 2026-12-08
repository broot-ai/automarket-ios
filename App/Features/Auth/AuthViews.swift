import SwiftUI

/// Первый запуск: адрес сервера ещё не указан
struct ConnectServerView: View {
    @Environment(AppState.self) private var app
    @State private var address = ""
    @State private var checking = false
    @State private var error: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 22) {
                    Image(systemName: "server.rack").font(.system(size: 54)).foregroundStyle(Theme.accent.gradient).padding(.top, 60)
                    Text("Подключите сервер").font(.largeTitle.bold())
                    Text("Все объявления, магазины и сообщения хранятся на сервере Автомаркета. Укажите его адрес — он появится после деплоя (инструкция в README репозитория).")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("https://automarket.имя.workers.dev", text: $address)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .padding(16).glassCard(18)
                        if let error { Text(error).font(.footnote).foregroundStyle(Theme.danger) }
                    }
                    GlassButton(title: "Подключить", icon: "link", style: .prominent, isLoading: checking) { Task { await connect() } }
                        .disabled(address.count < 8)
                }
                .padding(24)
            }
        }
    }

    private func connect() async {
        var s = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !s.hasPrefix("http") { s = "https://" + s }
        guard let u = URL(string: s) else { error = "Некорректный адрес"; return }
        checking = true; error = nil
        defer { checking = false }
        do {
            let (d, r) = try await URLSession.shared.data(from: u.appendingPathComponent("health"))
            struct H: Decodable { let name: String? }
            guard (r as? HTTPURLResponse)?.statusCode == 200, (try? JSONDecoder().decode(H.self, from: d))?.name == "automarket" else {
                error = "По этому адресу нет сервера Автомаркета"; return
            }
            AppSettings.serverURL = u
            Haptics.tap(.success)
            await app.start()
        } catch { self.error = "Сервер не отвечает: \(error.localizedDescription)" }
    }
}

/// Вход через подтверждение в Telegram-боте (без паролей и SMS)
struct LoginView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var stage: Stage = .idle
    @State private var pollTask: Task<Void, Never>?

    enum Stage: Equatable { case idle, starting, waiting(String), failed(String) }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                VStack(spacing: 22) {
                    Spacer()
                    ZStack {
                        Circle().fill(Theme.accent.opacity(0.15)).frame(width: 130, height: 130)
                        Image(systemName: "person.badge.key.fill").font(.system(size: 52)).foregroundStyle(Theme.accent.gradient)
                    }
                    Text("Вход в Автомаркет").font(.largeTitle.bold())
                    Text("Нажмите кнопку — откроется наш бот в Telegram. Подтвердите вход одним нажатием и вернитесь сюда. Пароль и SMS не нужны.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                    switch stage {
                    case .waiting:
                        VStack(spacing: 12) {
                            ProgressView()
                            Text("Ждём подтверждения в Telegram…").font(.subheadline.weight(.medium))
                            Button("Открыть бота ещё раз") { if case .waiting(let u) = stage, let url = URL(string: u) { openURL(url) } }
                                .font(.footnote)
                        }
                        .padding().glassCard()
                    case .failed(let m):
                        Text(m).font(.footnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center)
                    default: EmptyView()
                    }
                    Spacer()
                    GlassButton(title: "Войти через Telegram", icon: "paperplane.fill", style: .prominent, isLoading: stage == .starting) {
                        Task { await start() }
                    }
                    Text("Продолжая, вы соглашаетесь с правилами площадки и обработкой персональных данных.")
                        .font(.caption2).foregroundStyle(.tertiary).multilineTextAlignment(.center)
                }
                .padding(24)
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Закрыть", systemImage: "xmark") { dismiss() } } }
        }
        .onDisappear { pollTask?.cancel() }
    }

    private func start() async {
        stage = .starting
        do {
            let s: AuthStart = try await API.shared.post("/v1/auth/start", idem: false)
            stage = .waiting(s.botUrl)
            if let u = URL(string: s.botUrl) { openURL(u) }
            pollTask?.cancel()
            pollTask = Task { await poll(s.code) }
        } catch { stage = .failed(error.localizedDescription) }
    }

    private func poll(_ code: String) async {
        for _ in 0..<240 {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if Task.isCancelled { return }
            guard let r: AuthPoll = try? await API.shared.get("/v1/auth/poll", [URLQueryItem(name: "code", value: code)]) else { continue }
            if r.status == "ok", let t = r.token, let u = r.user {
                await app.signedIn(token: t, user: u)
                dismiss()
                return
            }
            if r.status == "expired" || r.status == "used" { stage = .failed("Время ожидания вышло. Попробуйте ещё раз."); return }
        }
    }
}

/// Заглушка для разделов, где нужен вход
struct SignInPrompt: View {
    var title: String
    var message: String
    var icon = "person.crop.circle.badge.questionmark"
    @Environment(AppState.self) private var app
    var body: some View {
        EmptyStateView(icon: icon, title: title, message: message, actionTitle: "Войти") { app.showLogin = true }
    }
}
