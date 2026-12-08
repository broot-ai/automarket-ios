import AppIntents
import Foundation

// Siri, Команды и Spotlight: поиск автомобиля, избранное, переход к магазину.
// Интенты открывают приложение и передают глубокую ссылку — дальше работает обычная навигация.

extension Notification.Name { static let amOpenURL = Notification.Name("amOpenURL") }

private func openInApp(_ s: String) {
    guard let u = URL(string: s) else { return }
    DispatchQueue.main.async { NotificationCenter.default.post(name: .amOpenURL, object: u) }
}

struct SearchCarsIntent: AppIntent {
    static var title: LocalizedStringResource = "Найти автомобиль"
    static var description = IntentDescription("Открывает каталог Автомаркета с поиском по марке, модели или году.")
    static var openAppWhenRun = true

    @Parameter(title: "Что ищем", requestValueDialog: "Какой автомобиль найти?")
    var query: String

    func perform() async throws -> some IntentResult {
        let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        openInApp("automarket://search?q=\(q)")
        return .result()
    }
}

struct OpenFavoritesIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть избранное"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        openInApp("automarket://favorites")
        return .result()
    }
}

struct OpenStoreIntent: AppIntent {
    static var title: LocalizedStringResource = "Открыть магазин"
    static var description = IntentDescription("Открывает витрину магазина по его короткому имени из ссылки.")
    static var openAppWhenRun = true
    @Parameter(title: "Короткое имя магазина") var slug: String
    func perform() async throws -> some IntentResult {
        openInApp("automarket://store/\(slug)")
        return .result()
    }
}

struct SellCarIntent: AppIntent {
    static var title: LocalizedStringResource = "Продать автомобиль"
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult {
        openInApp("automarket://sell")
        return .result()
    }
}

struct AutomarketShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SearchCarsIntent(), phrases: ["Найди машину в \(.applicationName)", "Поиск в \(.applicationName)"],
                    shortTitle: "Найти автомобиль", systemImageName: "magnifyingglass")
        AppShortcut(intent: OpenFavoritesIntent(), phrases: ["Открой избранное в \(.applicationName)"],
                    shortTitle: "Избранное", systemImageName: "heart.fill")
        AppShortcut(intent: SellCarIntent(), phrases: ["Продать машину в \(.applicationName)"],
                    shortTitle: "Продать", systemImageName: "plus.circle.fill")
    }
}
