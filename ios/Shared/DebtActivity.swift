import ActivityKit
import Foundation

/// Live Activity «срок по долгу». Логика запуска — в приложении (LiveActivityManager),
/// отображение — в расширении (DebtLiveActivityWidget) и в этих общих типах.
struct DebtActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Остаток в валюте займа (минимальные единицы).
        var remaining: Int
        var total: Int
        var currency: String
        /// Срок (конец дня срока).
        var due: Date
        var repaid: Bool
        var masked: Bool
        var english: Bool
        var themeID: String

        var progress: Double { total > 0 ? min(1, max(0, Double(total - remaining) / Double(total))) : 0 }
        var overdue: Bool { !repaid && due < Date() }
    }

    var loanID: String
    var title: String
    var counterparty: String
    /// true — я должен; false — мне должны.
    var isBorrow: Bool
}
