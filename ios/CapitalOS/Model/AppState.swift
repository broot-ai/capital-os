import Foundation
import Observation
import CapitalCore

enum AppTab: Hashable { case overview, transactions, analytics, debts, profile }

/// Модальные окна уровня приложения.
enum AppSheet: Identifiable {
    case newEntry(kind: EntryKind?, loan: Entry?, obligation: Bool)
    case editEntry(Entry)
    case detail(Entry)
    case newAccount

    var id: String {
        switch self {
        case let .newEntry(kind, loan, obligation): "new-\(kind?.rawValue ?? "")-\(loan?.id ?? "")-\(obligation)"
        case let .editEntry(e): "edit-\(e.id)"
        case let .detail(e): "detail-\(e.id)"
        case .newAccount: "account"
        }
    }
}

/// Состояние навигации: вкладка, пространство, фильтры, открытые окна.
@MainActor
@Observable
final class AppState {
    var tab: AppTab = .overview
    /// Финансовое пространство ("" — все).
    var space = ""
    var accountFilter = ""
    var sheet: AppSheet?

    func addEntry(_ kind: EntryKind? = nil, loan: Entry? = nil, obligation: Bool = false, hasAccounts: Bool) {
        sheet = hasAccounts ? .newEntry(kind: kind, loan: loan, obligation: obligation) : .newAccount
    }

    func showAccount(_ id: String) {
        accountFilter = id
        tab = .transactions
    }
}
