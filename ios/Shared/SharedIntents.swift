import AppIntents
import Foundation
import WidgetKit

// Намерения, которые нужны И приложению, И расширению виджетов (Пункт управления, настройка виджета).
// Если намерение открывает приложение, его файл обязан входить в обе цели — иначе приложение не откроется.

/// Счёт как сущность для Siri, «Команд» и настройки виджета. Данные — из общего снимка.
struct AccountEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Счёт"
    static var defaultQuery = AccountEntityQuery()

    var id: String
    var name: String
    var currency: String
    var space: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(space) · \(currency)")
    }
}

struct AccountEntityQuery: EntityStringQuery {
    private func all() -> [AccountEntity] {
        (SharedStorage.loadSnapshot()?.accounts ?? []).map {
            AccountEntity(id: $0.id, name: $0.name, currency: $0.currency, space: $0.space)
        }
    }

    func entities(for identifiers: [String]) async throws -> [AccountEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [AccountEntity] {
        all().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [AccountEntity] { all() }
}

/// Настройка виджета «Счёт»: какой счёт показывать.
struct SelectAccountIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Выбор счёта"
    static var description = IntentDescription("Какой счёт показывать в виджете.")

    @Parameter(title: "Счёт")
    var account: AccountEntity?

    init() {}
    init(account: AccountEntity?) { self.account = account }
}

/// Открыть приложение сразу на форме новой операции (кнопка Пункта управления, виджеты, Siri).
struct OpenAddEntryIntent: AppIntent {
    static var title: LocalizedStringResource = "Новая операция"
    static var description = IntentDescription("Открывает CAPITAL OS на форме новой операции.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingAction.post(DeepLink.add())
        return .result()
    }
}

/// Открыть ИИ-сканер операций.
struct OpenScannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Сканировать операции"
    static var description = IntentDescription("Открывает сканер, который распознаёт операции с экрана или фото.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingAction.post(DeepLink.scan)
        return .result()
    }
}
