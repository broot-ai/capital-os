import ActivityKit
import CoreMotion
import Foundation
import Observation
import UIKit
import WidgetKit
import CapitalCore

/// Снимок для виджетов: считается ядром, пишется в общую папку, виджеты перерисовываются.
@MainActor
enum WidgetSync {
    static func makeSnapshot(book: Book, settings: AppSettings, now: Date = Date()) -> WidgetSnapshot {
        let base = settings.baseCurrency
        let toBase: (Int) -> Int = { Money.applyRate($0, base.quote.rate) }
        let today = Money.localDate(now)
        let summary = Ledger.summarize(book, asOf: today)
        let calendar = Calendar.current
        let series: [Int] = (0..<16).map { i in
            let day = calendar.date(byAdding: .day, value: -Int((30.0 * Double(15 - i) / 15).rounded()), to: now) ?? now
            return toBase(Ledger.summarize(book, asOf: Money.localDate(day)).net)
        }
        let balances = Ledger.balances(book)
        let loans = book.entries.filter { $0.kind.isLoan && !$0.due.isEmpty && Ledger.outstanding($0, in: book) > 0 }
            .sorted { $0.due < $1.due }
        let iOwe = book.entries.filter { $0.kind == .borrow }.reduce(0) { $0 + Ledger.outstandingBase($1, in: book) }
        let owed = book.entries.filter { $0.kind == .lend }.reduce(0) { $0 + Ledger.outstandingBase($1, in: book) }
        let recent = book.entries.filter { $0.kind == .income || $0.kind == .expense }
            .sorted { $0.date > $1.date }.prefix(5)
        return WidgetSnapshot(
            generatedAt: now, currency: base.currency.rawValue, english: settings.isEnglish, masked: settings.maskAmounts,
            themeID: settings.colorTheme.rawValue,
            balance: toBase(summary.cash), net: toBase(summary.net), income: toBase(summary.income), expense: toBase(summary.expense),
            netChange: (series.last ?? 0) - (series.first ?? 0), savings: summary.savings, series: series,
            iOwe: toBase(iOwe), owedToMe: toBase(owed),
            accounts: book.accounts.map {
                .init(id: $0.id, name: $0.name, space: $0.space, currency: $0.currency.rawValue, balance: balances[$0.id] ?? 0)
            },
            payments: loans.prefix(8).map { l in
                .init(id: l.id, title: Ledger.title(l), counterparty: l.counterparty ?? "", isBorrow: l.kind == .borrow,
                      remaining: Ledger.outstanding(l, in: book), total: l.original ?? l.amount,
                      currency: (Ledger.entryCurrency(l, in: book) ?? .EUR).rawValue, due: l.due)
            },
            recent: recent.map { e in
                .init(id: e.id, title: Ledger.title(e), kind: e.kind.rawValue, amount: e.original ?? e.amount,
                      currency: (Ledger.entryCurrency(e, in: book) ?? .EUR).rawValue, date: Ledger.bookedDate(e))
            })
    }

    static func update(book: Book, settings: AppSettings) {
        let snapshot = makeSnapshot(book: book, settings: settings)
        guard snapshot != SharedStorage.loadSnapshot().map({ var s = $0; s.generatedAt = snapshot.generatedAt; return s }) else { return }
        SharedStorage.saveSnapshot(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Live Activity «срок по долгу».
/// Логика: показываем ОДИН самый срочный незакрытый долг со сроком в ближайшие 3 дня
/// (или просроченный не больше 7 дней). Обновляем при каждом изменении данных:
/// частичный платёж → прогресс; полное погашение → «Погашено» и скрытие через 2 часа;
/// долг удалён или срок далеко → активность завершается; срочнее стал другой долг → переключаемся.
/// Запускать Live Activity можно только из открытого приложения — поэтому проверка при каждом входе.
@MainActor
enum LiveActivityManager {
    static let windowDays = 3
    static let overdueDays = 7

    static func candidate(in book: Book, now: Date = Date()) -> Entry? {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return book.entries
            .filter { $0.kind.isLoan && !$0.due.isEmpty && Ledger.outstanding($0, in: book) > 0 }
            .filter { loan in
                guard let due = DayFormat.parse(loan.due) else { return false }
                let days = calendar.dateComponents([.day], from: today, to: due).day ?? 99
                return days <= windowDays && days >= -overdueDays
            }
            .min { $0.due < $1.due }
    }

    static func state(for loan: Entry, in book: Book, settings: AppSettings, repaid: Bool = false) -> DebtActivityAttributes.ContentState {
        let due = DayFormat.parse(loan.due).flatMap { Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: $0) } ?? Date()
        return .init(remaining: repaid ? 0 : Ledger.outstanding(loan, in: book), total: loan.original ?? loan.amount,
                     currency: (Ledger.entryCurrency(loan, in: book) ?? .EUR).rawValue, due: due, repaid: repaid,
                     masked: settings.maskAmounts, english: settings.isEnglish, themeID: settings.colorTheme.rawValue)
    }

    static func sync(book: Book, settings: AppSettings) async {
        let activities = Activity<DebtActivityAttributes>.activities
        guard settings.liveActivities, ActivityAuthorizationInfo().areActivitiesEnabled else {
            for a in activities { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let target = candidate(in: book)
        for activity in activities {
            let loanID = activity.attributes.loanID
            if loanID == target?.id { continue }
            if let loan = book.entry(loanID), Ledger.outstanding(loan, in: book) == 0 {
                // Погашен — показываем итог и убираем через 2 часа.
                let final = state(for: loan, in: book, settings: settings, repaid: true)
                await activity.end(ActivityContent(state: final, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(7_200)))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        guard let loan = target else { return }
        let content = ActivityContent(state: state(for: loan, in: book, settings: settings),
                                      staleDate: Calendar.current.date(byAdding: .day, value: 1, to: DayFormat.parse(loan.due) ?? Date()),
                                      relevanceScore: 80)
        if let existing = activities.first(where: { $0.attributes.loanID == loan.id }) {
            await existing.update(content)
        } else {
            let attributes = DebtActivityAttributes(loanID: loan.id, title: Ledger.title(loan),
                                                    counterparty: loan.counterparty ?? "", isBorrow: loan.kind == .borrow)
            _ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
        }
    }
}

/// Наклон телефона для параллакса (плавно, 30 Гц) — только пока приложение открыто и эффект включён.
@MainActor
@Observable
final class MotionManager {
    static let shared = MotionManager()

    /// Смещение по осям в диапазоне −1…1.
    private(set) var x: Double = 0
    private(set) var y: Double = 0
    private let motion = CMMotionManager()

    func start() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let g = data?.gravity else { return }
            // Плавное приближение к новому положению, ограничение ±1.
            let tx = max(-1, min(1, g.x * 2.2))
            let ty = max(-1, min(1, (g.y + 0.55) * 2.2))
            self.x += (tx - self.x) * 0.18
            self.y += (ty - self.y) * 0.18
        }
    }

    func stop() {
        motion.stopDeviceMotionUpdates()
        x = 0
        y = 0
    }
}
