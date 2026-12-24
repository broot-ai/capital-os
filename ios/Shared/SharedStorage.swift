import Foundation

/// Общее хранилище приложения и расширения виджетов (App Group).
/// Идентификатор группы берётся из Info.plist (ключ CapitalAppGroup = group.$(APP_BUNDLE_ID)),
/// поэтому при смене Bundle ID в Config/Signing.xcconfig он меняется автоматически.
/// Если группа недоступна (сборка без подписи, симулятор CI), используется локальная папка приложения.
enum SharedStorage {
    static let groupID: String? = Bundle.main.object(forInfoDictionaryKey: "CapitalAppGroup") as? String

    /// Папка группы, общая для приложения и виджетов (nil — группа не подключена).
    static let groupURL: URL? = groupID.flatMap { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) }

    /// Папка данных: общая (если есть) или своя папка Application Support.
    static var dataDirectory: URL {
        let base = groupURL ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CapitalOS", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static let defaults: UserDefaults = groupID.flatMap { UserDefaults(suiteName: $0) } ?? .standard

    static var snapshotURL: URL { dataDirectory.appendingPathComponent("widget-snapshot.json") }

    static func loadSnapshot() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func saveSnapshot(_ snapshot: WidgetSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: snapshotURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}

/// Отложенное действие: виджет, Пункт управления или Siri просят приложение что-то открыть.
/// Хранится как ссылка capitalos://… — тот же формат, что у ссылок из виджетов.
enum PendingAction {
    static let notification = Notification.Name("CapitalPendingAction")
    private static let key = "pendingAction"

    static func post(_ url: URL) {
        SharedStorage.defaults.set(url.absoluteString, forKey: key)
        NotificationCenter.default.post(name: notification, object: url)
    }

    /// Забрать и очистить отложенное действие.
    static func take() -> URL? {
        guard let s = SharedStorage.defaults.string(forKey: key) else { return nil }
        SharedStorage.defaults.removeObject(forKey: key)
        return URL(string: s)
    }
}

/// Ссылки приложения (capitalos://…).
enum DeepLink {
    static let scheme = "capitalos"
    static func add(_ kind: String? = nil) -> URL { URL(string: "capitalos://add" + (kind.map { "?kind=\($0)" } ?? ""))! }
    static let scan = URL(string: "capitalos://scan")!
    static func tab(_ name: String) -> URL { URL(string: "capitalos://tab/\(name)")! }
    static func loan(_ id: String) -> URL { URL(string: "capitalos://loan/\(id)")! }
    static func repay(_ id: String) -> URL { URL(string: "capitalos://repay/\(id)")! }
    static func account(_ id: String) -> URL { URL(string: "capitalos://account/\(id)")! }
}
