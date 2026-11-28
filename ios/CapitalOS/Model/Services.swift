import Foundation
import LocalAuthentication
import UserNotifications
import CapitalCore

/// Курсы ЕЦБ через Frankfurter (тот же источник и та же проверка ответа, что в веб-версии).
enum RateService {
    struct Response: Decodable { let base: String; let quote: String; let rate: Double; let date: String }

    static func fetch(from: Currency, to: Currency, asOf: String = Money.localDate()) async throws -> RateQuote {
        if from == to { return RateQuote(rate: Money.rateOne, date: asOf, source: "1:1") }
        let url = URL(string: "https://api.frankfurter.dev/v2/rate/\(from.rawValue)/\(to.rawValue)?date=\(asOf)")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw LedgerError("Курс недоступен") }
        let body = try JSONDecoder().decode(Response.self, from: data)
        let rate = Int((body.rate * 1_000_000).rounded())
        guard body.base == from.rawValue, body.quote == to.rawValue, rate > 0, rate <= Money.maxAmount,
              body.date.count == 10, body.date <= asOf else { throw LedgerError("Курс недоступен") }
        let quote = RateQuote(rate: rate, date: body.date, source: "Frankfurter")
        UserDefaults.standard.set(try? JSONEncoder().encode(quote), forKey: cacheKey(from, to))
        return quote
    }

    static func cached(from: Currency, to: Currency) -> RateQuote? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(from, to)) else { return nil }
        return try? JSONDecoder().decode(RateQuote.self, from: data)
    }

    private static func cacheKey(_ from: Currency, _ to: Currency) -> String { "rate.\(from.rawValue).\(to.rawValue)" }
}

/// Face ID / Touch ID / код-пароль устройства.
enum Biometrics {
    enum Kind { case faceID, touchID, opticID, passcode, none }

    static var kind: Kind {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return .none }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .passcode
        }
    }

    static var symbol: String {
        switch kind {
        case .faceID: "faceid"
        case .touchID: "touchid"
        case .opticID: "opticid"
        default: "lock.fill"
        }
    }

    static func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedCancelTitle = nil
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

/// Локальные напоминания о сроках долгов (без сервера, без внешних сервисов).
enum DebtReminders {
    private static let prefix = "debt-"

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    @MainActor
    static func reschedule(book: Book, settings: AppSettings) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        guard settings.debtReminders else { return }

        let calendar = Calendar.current
        let now = Date()
        for loan in book.entries where loan.kind.isLoan && !loan.due.isEmpty && Ledger.outstanding(loan, in: book) > 0 {
            guard let due = AppSettings.dayParser.date(from: loan.due),
                  let day = calendar.date(byAdding: .day, value: -settings.reminderDaysBefore, to: due),
                  let fire = calendar.date(bySettingHour: settings.reminderHour, minute: 0, second: 0, of: day),
                  fire > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = settings.tr(loan.kind == .borrow ? "Срок платежа" : "Срок возврата долга")
            let left = settings.maskAmounts ? "" : " · " + settings.money(Ledger.outstanding(loan, in: book), Ledger.entryCurrency(loan, in: book))
            content.body = Ledger.title(loan) + left + " · " + settings.date(loan.due, .long)
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: prefix + loan.id, content: content, trigger: trigger))
        }
    }
}
