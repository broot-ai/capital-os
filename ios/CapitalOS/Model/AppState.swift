import Foundation
import Observation
import CapitalCore

/// Разделы приложения. Набор и порядок кнопок нижнего меню настраивается в профиле.
enum AppTab: String, CaseIterable, Identifiable, Hashable {
    case overview, transactions, accounts, analytics, debts, profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Обзор"
        case .transactions: "Операции"
        case .accounts: "Счета"
        case .analytics: "Аналитика"
        case .debts: "Долги"
        case .profile: "Профиль"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .transactions: "arrow.left.arrow.right"
        case .accounts: "wallet.bifold"
        case .analytics: "chart.bar.xaxis"
        case .debts: "hand.raised.fingers.spread"
        case .profile: "person.crop.circle"
        }
    }

    static let defaultTabs: [AppTab] = [.overview, .transactions, .analytics, .debts, .profile]
    static let maxTabs = 5

    /// Без повторов, не больше 5, «Профиль» всегда есть (в нём настройки).
    static func normalized(_ tabs: [AppTab]) -> [AppTab] {
        var seen = Set<AppTab>()
        var result = tabs.filter { seen.insert($0).inserted }
        if !result.contains(.profile) { result.append(.profile) }
        while result.count > maxTabs, let i = result.lastIndex(where: { $0 != .profile }) { result.remove(at: i) }
        return result
    }
}

/// Модальные окна уровня приложения.
enum AppSheet: Identifiable {
    case newEntry(kind: EntryKind?, loan: Entry?, obligation: Bool)
    case editEntry(Entry)
    case detail(Entry)
    case newAccount
    case scanner

    var id: String {
        switch self {
        case let .newEntry(kind, loan, obligation): "new-\(kind?.rawValue ?? "")-\(loan?.id ?? "")-\(obligation)"
        case let .editEntry(e): "edit-\(e.id)"
        case let .detail(e): "detail-\(e.id)"
        case .newAccount: "account"
        case .scanner: "scanner"
        }
    }
}

/// Состояние навигации: вкладка, пространство, фильтры, открытые окна.
@MainActor
@Observable
final class AppState {
    static let shared = AppState()

    var tab: AppTab = .overview
    /// Финансовое пространство ("" — все).
    var space = ""
    var accountFilter = ""
    var sheet: AppSheet?
    /// Служебный экран для снимков в CI (только DEBUG): "widgets", "tabs", "themes".
    var debugScreen: String?

    func addEntry(_ kind: EntryKind? = nil, loan: Entry? = nil, obligation: Bool = false, hasAccounts: Bool) {
        sheet = hasAccounts ? .newEntry(kind: kind, loan: loan, obligation: obligation) : .newAccount
    }

    func showAccount(_ id: String) {
        accountFilter = id
        tab = .transactions
    }

    /// Обработка ссылок capitalos://… (виджеты, Live Activity, Пункт управления, Siri).
    func open(_ url: URL, store: LedgerStore) {
        guard url.scheme == DeepLink.scheme else { return }
        let parts = url.pathComponents.filter { $0 != "/" }
        let hasAccounts = !store.book.accounts.isEmpty
        switch url.host {
        case "add":
            let kind = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "kind" }?.value
            addEntry(kind.flatMap(EntryKind.init(rawValue:)), hasAccounts: hasAccounts)
        case "scan":
            sheet = .scanner
        case "tab":
            if let tab = parts.first.flatMap(AppTab.init(rawValue:)) { sheet = nil; self.tab = tab }
        case "loan":
            if let id = parts.first, let loan = store.book.entry(id) { sheet = .detail(loan) } else { tab = .debts }
        case "repay":
            if let id = parts.first, let loan = store.book.entry(id) { addEntry(.repay, loan: loan, hasAccounts: hasAccounts) }
        case "account":
            if let id = parts.first { sheet = nil; showAccount(id) }
        default: break
        }
    }
}
