import Foundation

struct APIError: LocalizedError, Equatable {
    let message: String
    let status: Int
    let code: String?
    var errorDescription: String? { message }
    var isOffline: Bool { status == 0 }
    var isUnauthorized: Bool { status == 401 }
}

extension Notification.Name {
    static let amUnauthorized = Notification.Name("amUnauthorized")
    static let amFavoritesChanged = Notification.Name("amFavoritesChanged")
    static let amListingsChanged = Notification.Name("amListingsChanged")
}

/// Сетевой клиент. Сервер — единственный источник истины; здесь только транспорт, повтор при обрыве и разбор ошибок.
final class API: @unchecked Sendable {
    static let shared = API()

    var token: String? {
        get { Keychain.get("token") }
        set { Keychain.set("token", newValue) }
    }

    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    var baseURL: URL? { AppSettings.serverURL }

    func url(_ path: String, _ query: [URLQueryItem] = []) throws -> URL {
        guard let base = baseURL else { throw APIError(message: "Сервер не подключён. Укажите адрес в настройках.", status: -1, code: "no_server") }
        var c = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        return c.url!
    }

    func media(_ s: String?) -> URL? {
        guard let s, !s.isEmpty else { return nil }
        if s.hasPrefix("http") { return URL(string: s) }
        guard let base = baseURL else { return nil }
        return URL(string: s.hasPrefix("/") ? s : "/media/" + s, relativeTo: base)?.absoluteURL
    }

    // MARK: запросы

    func get<T: Decodable>(_ path: String, _ query: [URLQueryItem] = [], type: T.Type = T.self) async throws -> T {
        try await send(path, method: "GET", query: query, body: Optional<[String: Any]>.none, idem: false)
    }
    func post<T: Decodable>(_ path: String, _ body: [String: Any] = [:], idem: Bool = true, type: T.Type = T.self) async throws -> T {
        try await send(path, method: "POST", query: [], body: body, idem: idem)
    }
    func patch<T: Decodable>(_ path: String, _ body: [String: Any], type: T.Type = T.self) async throws -> T {
        try await send(path, method: "PATCH", query: [], body: body, idem: true)
    }
    func put<T: Decodable>(_ path: String, type: T.Type = T.self) async throws -> T {
        try await send(path, method: "PUT", query: [], body: Optional<[String: Any]>.none, idem: false)
    }
    func delete<T: Decodable>(_ path: String, type: T.Type = T.self) async throws -> T {
        try await send(path, method: "DELETE", query: [], body: Optional<[String: Any]>.none, idem: false)
    }

    /// Загрузка фото/видео/голоса в хранилище сервера (R2)
    func upload(_ data: Data, contentType: String) async throws -> MediaUpload {
        var req = URLRequest(url: try url("/v1/media"))
        req.httpMethod = "POST"
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 120
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (resp, status) = try await perform(req, retry: false, data: data)
        return try decode(resp, status: status, path: "/v1/media")
    }

    private func send<T: Decodable>(_ path: String, method: String, query: [URLQueryItem], body: [String: Any]?, idem: Bool) async throws -> T {
        var req = URLRequest(url: try url(path, query))
        req.httpMethod = method
        req.setValue(AppSettings.deviceLabel, forHTTPHeaderField: "X-Device")
        if let token { req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: JSONBody.clean(body))
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        // одинаковый ключ при повторе — сервер не выполнит действие дважды
        if idem && method != "GET" { req.setValue(UUID().uuidString, forHTTPHeaderField: "X-Idem") }
        let (data, status) = try await perform(req, retry: method == "GET" || idem, data: nil)
        return try decode(data, status: status, path: path)
    }

    private func perform(_ req: URLRequest, retry: Bool, data: Data?) async throws -> (Data, Int) {
        var attempt = 0
        while true {
            do {
                let (d, r): (Data, URLResponse)
                if let data { (d, r) = try await session.upload(for: req, from: data) }
                else { (d, r) = try await session.data(for: req) }
                return (d, (r as? HTTPURLResponse)?.statusCode ?? 0)
            } catch {
                if (error as? URLError)?.code == .cancelled { throw CancellationError() }
                attempt += 1
                if retry && attempt <= 2 {
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 600_000_000)
                    continue
                }
                throw APIError(message: "Нет связи с сервером. Проверьте интернет.", status: 0, code: "offline")
            }
        }
    }

    private struct ErrorBody: Decodable { let error: String?; let code: String? }

    private func decode<T: Decodable>(_ data: Data, status: Int, path: String) throws -> T {
        if status >= 400 || status == 0 {
            let e = try? decoder.decode(ErrorBody.self, from: data)
            if status == 401 {
                DispatchQueue.main.async { NotificationCenter.default.post(name: .amUnauthorized, object: nil) }
            }
            throw APIError(message: e?.error ?? "Ошибка сервера (\(status))", status: status, code: e?.code)
        }
        do { return try decoder.decode(T.self, from: data) }
        catch {
            #if DEBUG
            print("Decode \(path):", error)
            #endif
            throw APIError(message: "Сервер прислал неожиданный ответ. Обновите приложение.", status: 500, code: "decode")
        }
    }
}

extension URLQueryItem {
    init(_ name: String, _ value: Any?) {
        let v: String?
        switch value {
        case nil: v = nil
        case let s as String: v = s
        case let i as Int: v = String(i)
        case let d as Double: v = String(d)
        case let b as Bool: v = b ? "1" : "0"
        default: v = "\(value!)"
        }
        self.init(name: name, value: v)
    }
}

/// Убирает из тела запроса пустые Optional (JSONSerialization падает на них)
enum JSONBody {
    static func clean(_ d: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in d { if let u = unwrap(v) { out[k] = u } }
        return out
    }
    static func unwrap(_ v: Any) -> Any? {
        let m = Mirror(reflecting: v)
        if m.displayStyle == .optional {
            guard let c = m.children.first else { return nil }
            return unwrap(c.value)
        }
        if v is NSNull { return nil }
        if let dict = v as? [String: Any] { return clean(dict) }
        if let arr = v as? [Any] { return arr.compactMap { unwrap($0) } }
        return v
    }
}
