import Foundation
import Observation
import CapitalCore

/// Хранилище книги на устройстве: JSON-файл в Application Support с защитой данных iOS
/// (файл зашифрован и недоступен, пока устройство заблокировано).
/// Любое изменение проходит полную проверку ядра (Ledger.validate) до записи.
@MainActor
@Observable
final class LedgerStore {
    /// Один экземпляр на процесс: интерфейс и Siri/«Команды» работают с одной и той же книгой.
    static let shared = LedgerStore()

    private(set) var book: Book = .empty
    private(set) var version = 0
    /// Ошибка загрузки (книга повреждена). Сброс при этом остаётся доступен.
    private(set) var loadError: String?

    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            // Книга лежит в общей папке App Group (её читают Siri и виджеты). Файл старой версии переносится.
            let url = SharedStorage.dataDirectory.appendingPathComponent("book.json")
            let legacy = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("CapitalOS/book.json")
            if legacy != url, !FileManager.default.fileExists(atPath: url.path), FileManager.default.fileExists(atPath: legacy.path) {
                try? FileManager.default.copyItem(at: legacy, to: url)
            }
            self.fileURL = url
        }
        load()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            // Первый запуск — демонстрационная книга, как в веб-версии.
            book = DemoBook.make()
            version = 0
            try? persist()
            return
        }
        do {
            let saved = try JSONDecoder().decode(VersionedBook.self, from: data)
            try Ledger.validate(saved.book)
            book = saved.book
            version = saved.version
            loadError = nil
        } catch {
            book = .empty
            loadError = (error as? LedgerError)?.key ?? "Не удалось прочитать сохранённые данные"
        }
    }

    private func persist() throws {
        let data = try JSONEncoder().encode(VersionedBook(version: version, book: book))
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    private func commit(_ next: Book) throws {
        let previous = (book, version)
        book = next
        version += 1
        do { try persist() } catch {
            (book, version) = previous
            throw LedgerError("Не удалось сохранить данные")
        }
    }

    // MARK: Изменения

    func save(_ account: Account) throws { try commit(Ledger.upserting(account, in: book)) }

    /// `original` — версия операции, открытая в форме: защита от правки устаревших данных.
    func save(_ entry: Entry, replacing original: Entry? = nil) throws {
        if let original, book.entry(original.id) != original { throw LedgerError("Операция изменилась. Откройте её снова.") }
        try commit(Ledger.upserting(entry, in: book))
    }

    func delete(_ entry: Entry) throws {
        if book.entry(entry.id) != entry { throw LedgerError("Операция изменилась. Откройте её снова.") }
        try commit(Ledger.removingEntry(entry.id, from: book))
    }

    /// Полный сброс. Работает и при повреждённой книге (FIX P1-1 веб-версии).
    func reset() throws {
        loadError = nil
        try commit(.empty)
    }

    func loadDemo() throws {
        loadError = nil
        try commit(DemoBook.make())
    }

    /// Импорт файла экспорта (из веб-версии или iOS). Заменяет текущую книгу.
    func importExport(_ data: Data) throws -> CapitalExport {
        let file = try CapitalExport.decode(data)
        loadError = nil
        try commit(file.book)
        return file
    }

    func exportData(base: BaseCurrencySetting) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(CapitalExport(book: book, bookVersion: version, baseCurrency: base))
    }

    // MARK: Производные данные

    var spaces: [String] {
        var seen = Set<String>()
        return book.accounts.map(\.space).filter { seen.insert($0).inserted }
    }

    func accounts(in space: String) -> [Account] {
        space.isEmpty ? book.accounts : book.accounts.filter { $0.space == space }
    }

    /// Операции пространства, новые сверху (как в веб-версии).
    func entries(in space: String) -> [Entry] {
        let ids = Set(accounts(in: space).map(\.id))
        return book.entries
            .filter { ids.contains($0.account) || ids.contains($0.target) }
            .sorted { a, b in
                let da = Ledger.bookedDate(a), db = Ledger.bookedDate(b)
                return da != db ? da > db : a.date > b.date
            }
    }
}
